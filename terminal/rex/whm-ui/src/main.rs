use std::{
    env, fs,
    io::{self, BufRead, IsTerminal, Write},
    path::{Path, PathBuf},
    process::{ExitCode, Stdio},
};

use anyhow::{Context, Result, bail, ensure};
use clap::Parser;
use serde::{Deserialize, Serialize};
use serde_json::json;
use tokio::{
    io::AsyncWriteExt,
    signal::unix::{SignalKind, signal},
    time::{Duration, timeout},
};
use uuid::Uuid;

use whm_ui::{
    model::{Action, Item, Request, Selection},
    picker, preview,
};

const PREFIX: &str = "whm-rex-picker-";

#[derive(Parser)]
#[command(name = "whm-pick", about = "WHM Shell's personal fuzzy picker")]
struct Args {
    #[arg(long, default_value = "Select")]
    title: String,
    #[arg(long, default_value = "Filter")]
    placeholder: String,
    #[arg(long, default_value = "")]
    query: String,
    #[arg(long)]
    multi: bool,
    /// Read a JSON array of strings or item objects; print their original IDs.
    #[arg(long)]
    json: bool,
    #[arg(long)]
    preview: bool,
}

#[derive(Serialize, Deserialize)]
struct Staged {
    token: String,
    request: Request,
}

fn valid_stage(path: &Path) -> bool {
    // Only operate on our own immediate, non-symlink temp directories.
    path.file_name()
        .and_then(|s| s.to_str())
        .is_some_and(|s| s.starts_with(PREFIX))
        && path.parent().and_then(|p| p.canonicalize().ok()) == env::temp_dir().canonicalize().ok()
        && fs::symlink_metadata(path).is_ok_and(|m| m.file_type().is_dir())
}

fn discard(path: &Path) -> Result<()> {
    if !path.exists() {
        return Ok(());
    }
    ensure!(valid_stage(path), "Invalid picker staging directory");
    fs::remove_dir_all(path)?;
    Ok(())
}

struct Cleanup(PathBuf);
impl Drop for Cleanup {
    fn drop(&mut self) {
        let _ = discard(&self.0);
    }
}

fn stage() -> Result<()> {
    let request: Request =
        serde_json::from_reader(io::stdin().lock()).context("Invalid picker request")?;
    ensure!(!request.items.is_empty(), "No items");
    ensure!(
        request.session.is_some() && request.block.is_some(),
        "Missing originating Rex pane"
    );
    let token = Uuid::new_v4().simple().to_string();
    let directory = tempfile::Builder::new().prefix(PREFIX).tempdir()?;
    let staged = Staged {
        request,
        token: token.clone(),
    };
    let file = fs::File::create(directory.path().join("request.json"))?;
    serde_json::to_writer(file, &staged)?;
    let path = directory.keep();
    let result = (|| -> Result<()> {
        serde_json::to_writer(io::stdout().lock(), &json!({"path": path, "token": token}))?;
        println!();
        Ok(())
    })();
    if result.is_err() {
        let _ = discard(&path);
    }
    result
}

async fn interactive(request: Request, dynamic: bool) -> Result<Selection> {
    let mut hup = signal(SignalKind::hangup())?;
    let mut term = signal(SignalKind::terminate())?;
    let mut interrupt = signal(SignalKind::interrupt())?;
    tokio::select! {
        result = picker::run(request, dynamic) => result,
        _ = hup.recv() => Ok(Selection::cancel(false)),
        _ = term.recv() => Ok(Selection::cancel(false)),
        _ = interrupt.recv() => Ok(Selection::cancel(false)),
    }
}

async fn complete(staged: &Staged, selection: Selection) -> Result<()> {
    let request = &staged.request;
    let mut command = preview::rex_command(request)?;
    if let Some(client) = &request.client {
        command.args(["-C", client]);
    }
    let session = request.session.as_deref().context("Missing session")?;
    let block = request.block.as_deref().context("Missing block")?;
    command.args([
        "do",
        "-s",
        session,
        "-b",
        block,
        "whm_picker_complete",
        "--args",
        "-",
    ]);
    // Closing the temporary layer must not terminate the callback process with its PTY.
    command
        .process_group(0)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    let indices = selection
        .indices
        .iter()
        .map(|index| (index + 1).to_string())
        .collect::<Vec<_>>()
        .join(",");
    let mut arguments = json!({"token": staged.token, "indices": indices});
    if let Some(text) = &selection.text {
        arguments["text"] = json!(text);
    }
    if let Some(key) = selection.action.key() {
        arguments["key"] = json!(key);
    }
    let result = async {
        let mut child = command.spawn().context("Start Rex callback")?;
        let mut stdin = child.stdin.take().context("Open Rex callback input")?;
        stdin.write_all(&serde_json::to_vec(&arguments)?).await?;
        drop(stdin);
        child
            .wait_with_output()
            .await
            .context("Wait for Rex callback")
    }
    .await;
    if selection.action == Action::Cancel {
        return Ok(());
    }
    let output = result?;
    ensure!(
        output.status.success(),
        "Rex callback failed: {}",
        String::from_utf8_lossy(&output.stderr).trim()
    );
    Ok(())
}

async fn show(path: PathBuf) -> Result<()> {
    ensure!(valid_stage(&path), "Invalid picker staging directory");
    let cleanup = Cleanup(path.clone());
    let staged: Staged = serde_json::from_reader(fs::File::open(path.join("request.json"))?)?;
    let selection = interactive(staged.request.clone(), true).await;
    drop(cleanup);
    match selection {
        Ok(selection) => complete(&staged, selection).await,
        Err(error) => {
            let _ = timeout(
                Duration::from_secs(3),
                complete(&staged, Selection::cancel(false)),
            )
            .await;
            Err(error)
        }
    }
}

async fn shell_pick(mut arguments: Vec<String>) -> Result<ExitCode> {
    if arguments.get(1).is_some_and(|v| v == "pick") {
        arguments.remove(1);
    }
    let args = Args::parse_from(arguments);
    ensure!(!io::stdin().is_terminal(), "Provide items on stdin");
    let items: Vec<Item> = if args.json {
        serde_json::from_reader(io::stdin().lock()).context("Invalid JSON items")?
    } else {
        io::stdin()
            .lock()
            .lines()
            .map(|line| line.map(Item::Text))
            .collect::<io::Result<_>>()?
    };
    if items.is_empty() {
        return Ok(ExitCode::FAILURE);
    }
    let request = Request {
        title: args.title,
        placeholder: Some(args.placeholder),
        value: Some(args.query),
        items,
        multiple: args.multi,
        layout: Some("browser".into()),
        preview: Some(if args.preview { "visible" } else { "hidden" }.into()),
        ..Default::default()
    };
    let selection = interactive(request.clone(), false).await?;
    if selection.indices.is_empty() {
        return Ok(ExitCode::from(130));
    }
    let mut out = io::stdout().lock();
    for index in selection.indices {
        writeln!(out, "{}", request.items[index].id())?;
    }
    Ok(ExitCode::SUCCESS)
}

async fn run() -> Result<ExitCode> {
    let args: Vec<String> = env::args().collect();
    match args.get(1).map(String::as_str) {
        Some("stage") if args.len() == 2 => stage()?,
        Some("discard") if args.len() == 2 => {
            let path = io::read_to_string(io::stdin())?;
            discard(Path::new(&path))?;
        }
        Some("show") if args.len() == 3 => show(PathBuf::from(&args[2])).await?,
        Some("stage" | "discard" | "show") => bail!("Invalid internal picker command"),
        _ => return shell_pick(args).await,
    }
    Ok(ExitCode::SUCCESS)
}

#[tokio::main]
async fn main() -> ExitCode {
    match run().await {
        Ok(code) => code,
        Err(error) => {
            eprintln!("whm-pick: {error:#}");
            ExitCode::FAILURE
        }
    }
}
