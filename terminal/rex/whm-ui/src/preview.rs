use std::{
    path::PathBuf,
    process::{ExitStatus, Stdio},
    time::Duration,
};

use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use tokio::{process::Command, time::timeout};

use crate::{
    model::{Item, Request},
    ui::clean,
};

pub fn rex_command(request: &Request) -> Result<Command> {
    let bundled = std::env::var_os("REX_BIN_DIR")
        .map(PathBuf::from)
        .map(|path| path.join("rex"))
        .filter(|path| path.is_file());
    let mut command = Command::new(bundled.unwrap_or_else(|| PathBuf::from("rex")));
    command.arg("--autostart=false");
    if let Some(server) = &request.server {
        command.args(["-S", server]);
    }
    Ok(command)
}

async fn output(command: &mut Command, seconds: u64) -> Result<(ExitStatus, String)> {
    let result = timeout(
        Duration::from_secs(seconds),
        command.stdin(Stdio::null()).kill_on_drop(true).output(),
    )
    .await
    .context("Preview timed out")??;
    Ok((
        result.status,
        String::from_utf8_lossy(&result.stdout).into_owned(),
    ))
}

async fn git_preview(directory: &str) -> Result<String> {
    let git = || {
        let mut command = Command::new("git");
        command.args([
            "--no-optional-locks",
            "-c",
            "core.fsmonitor=false",
            "-C",
            directory,
        ]);
        command
    };
    let mut status = git();
    status.args(["status", "--short", "--branch"]);
    let mut log = git();
    log.args(["log", "-6", "--oneline", "--no-color"]);
    let (status, log) = tokio::join!(output(&mut status, 2), output(&mut log, 2));
    let (success, body) = status?;
    if !success.success() {
        bail!("Git status unavailable");
    }
    let mut body = format!(
        "Working tree\n{}",
        body.chars().take(12000).collect::<String>()
    );
    if let Ok((success, log)) = log
        && success.success()
    {
        body.push_str("\nRecent commits\n");
        body.extend(log.chars().take(4000));
    }
    Ok(body)
}

async fn block_call(request: &Request, block: &str, method: &str, args: Value) -> Result<Value> {
    let mut command = rex_command(request)?;
    command.args([
        "--timeout",
        "2s",
        "block",
        "call",
        "-b",
        block,
        method,
        &args.to_string(),
    ]);
    let (success, content) = output(&mut command, 3).await?;
    if !success.success() {
        bail!("Rex preview unavailable");
    }
    Ok(serde_json::from_str(&content)?)
}

async fn pane_preview(request: &Request, block: &str) -> Result<String> {
    let captured = block_call(
        request,
        block,
        "format",
        json!({"format":"text","trim":true,"unwrap":true,"max_bytes":16000}),
    )
    .await?;
    if let Some(id) = captured.get("id") {
        let total = captured.get("total").and_then(Value::as_u64).unwrap_or(0);
        let tail = block_call(
            request,
            block,
            "blob_read",
            json!({"id":id,"offset":total.saturating_sub(16000),"max_bytes":96000}),
        )
        .await?;
        Ok(tail
            .get("data")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned())
    } else {
        Ok(captured
            .get("content")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_owned())
    }
}

pub async fn load(request: &Request, index: usize, dynamic: bool) -> String {
    let item = &request.items[index];
    let body = match item {
        Item::Text(value) => value.clone(),
        Item::Structured(data) => {
            let mut body = data.preview.clone().unwrap_or_default();
            if dynamic {
                if let Some(directory) = &data.preview_dir
                    && let Ok(git) = git_preview(directory).await
                {
                    body = git;
                }
                if let Some(block) = &data.preview_block {
                    body.push('\n');
                    body.push_str(
                        &pane_preview(request, block)
                            .await
                            .unwrap_or_else(|_| "Preview unavailable for this pane.".into()),
                    );
                }
            }
            body
        }
    };
    let body = clean(&body).chars().take(16000).collect::<String>();
    if body.trim().is_empty() {
        "No preview available".into()
    } else {
        body
    }
}
