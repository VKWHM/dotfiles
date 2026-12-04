"""Run a resizable Rex picker and hand only selected row numbers back to Lua."""

import json
import os
import re
import secrets
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
from pathlib import Path

PREFIX = "whm-rex-picker-"
CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]")


def clean(text):
    return CONTROL.sub("", text or "")


def stage():
    request = json.load(sys.stdin)
    fzf = shutil.which(request.get("fzf") or "fzf")
    if not fzf:
        sys.exit("fzf is unavailable")
    request["fzf"] = fzf
    request["token"] = secrets.token_hex(24)
    for item in request["items"]:
        if isinstance(item, dict) and "preview" in item:
            item["preview"] = item["preview"][:16000]
    directory = Path(tempfile.mkdtemp(prefix=PREFIX))
    try:
        (directory / "request.json").write_text(json.dumps(request), encoding="utf-8")
    except OSError:
        discard(directory)
        raise
    print(json.dumps({"path": str(directory), "token": request["token"]}))


def discard(directory):
    if directory.name.startswith(PREFIX) and directory.parent.resolve() == Path(tempfile.gettempdir()).resolve():
        shutil.rmtree(directory, ignore_errors=True)


def rex_cli():
    bin_dir = os.environ.get("REX_BIN_DIR")
    if bin_dir:
        bundled = Path(bin_dir) / "rex"
        if bundled.is_file():
            return str(bundled)
    return shutil.which("rex")


def rex_command(request):
    executable = rex_cli()
    if not executable:
        raise RuntimeError("Rex CLI is unavailable in this pane")
    command = [executable, "--autostart=false"]
    if request.get("server"):
        command += ["-S", request["server"]]
    return command


def load(directory):
    return json.loads((directory / "request.json").read_text(encoding="utf-8"))


def fields(item):
    if isinstance(item, str):
        return [item]
    return [item.get("title") or item["id"], item.get("subtitle"), item.get("detail")]


def pane_preview(request, block):
    def call(method, args):
        result = subprocess.run(
            rex_command(request) + ["--timeout", "2s", "block", "call", "-b", block, method, json.dumps(args)],
            capture_output=True, timeout=3, check=True,
        )
        return json.loads(result.stdout)

    captured = call("format", {"format": "text", "trim": True, "unwrap": True, "max_bytes": 16000})
    if "id" not in captured:
        return captured["content"]
    tail = call("blob_read", {
        "id": captured["id"], "offset": max(0, captured["total"] - 16000), "max_bytes": 96000,
    })
    return tail["data"]


def preview(directory, index):
    request = load(directory)
    item = request["items"][index - 1]
    if isinstance(item, str):
        print(clean(item))
        return
    print("\n".join(clean(value) for value in fields(item) if value))
    body = item.get("preview", "")
    if item.get("preview_dir"):
        try:
            result = subprocess.run(
                ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", item["preview_dir"],
                 "status", "--short", "--branch"],
                capture_output=True, timeout=2,
            )
            if result.returncode == 0:
                body += "\n" + result.stdout[:16000].decode("utf-8", errors="replace")
        except (OSError, subprocess.TimeoutExpired):
            pass
    if item.get("preview_block"):
        try:
            body += "\n" + pane_preview(request, item["preview_block"]).strip("\n")
        except (OSError, RuntimeError, subprocess.SubprocessError, ValueError, KeyError):
            body += "\nPreview unavailable for this pane."
    if body.strip():
        print("\n" + clean(body).strip("\n"))


def fzf_options(executable, prompt, default):
    options = [
        executable, "--layout=reverse", "--border=rounded",
        "--prompt=" + clean(prompt.get("placeholder") or default) + " › ",
        "--border-label= " + clean(prompt["title"]) + " ",
    ]
    if prompt.get("value"):
        options.append("--query=" + prompt["value"])
    return options


def run_fzf(options, rows=""):
    env = {key: value for key, value in os.environ.items() if key not in ("FZF_DEFAULT_OPTS", "FZF_DEFAULT_OPTS_FILE")}
    env["SHELL"] = "/bin/sh"
    result = subprocess.run(options, input=rows.encode(), stdout=subprocess.PIPE, env=env)
    if result.returncode in (1, 130):
        return None
    if result.returncode:
        raise RuntimeError(f"fzf exited with code {result.returncode}")
    return result.stdout.decode()


def fzf_input(executable, prompt):
    options = fzf_options(executable, prompt, "Type text")
    confirm = clean(prompt.get("confirm") or "Confirm").lower()
    output = run_fzf(options + [
        "--no-info", "--bind=enter:print-query", f"--header=Enter {confirm}  ·  Esc close",
    ])
    return output.removesuffix("\n") if output is not None else None


def fzf_choice(directory, request):
    preview_command = shlex.join([sys.executable, str(Path(__file__).resolve()), "preview", str(directory)]) + " {1}"
    options = fzf_options(request["fzf"], request, "Filter") + [
        "--delimiter=\t", "--with-nth=2..", "--info=inline-right",
        "--preview=" + preview_command, "--preview-label= Preview ",
        "--preview-window=right,52%,wrap,<42(down,45%,wrap)",
        "--bind=ctrl-/:toggle-preview,ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up",
    ]
    header = "Enter select  ·  Esc close  ·  Ctrl-/ preview"
    if request.get("multiple"):
        options.append("--multi")
        header = "Tab mark  ·  Enter confirm  ·  Esc close  ·  Ctrl-/ preview"
        starts = [
            f"pos({index})+toggle" for index, item in enumerate(request["items"], start=1)
            if isinstance(item, dict) and item.get("selected")
        ]
        if starts:
            options.append("--bind=load:" + "+".join([*starts, "first"]))
    options.append("--header=" + header)

    rows = []
    for index, item in enumerate(request["items"], start=1):
        label = "  ·  ".join(" ".join(clean(value).split()) for value in fields(item) if value)
        rows.append(f"{index}\t{label}")
    output = run_fzf(options, "\n".join(rows))
    return ",".join(line.split("\t", 1)[0] for line in (output or "").splitlines())


def select(directory):
    request = load(directory)
    text = None
    try:
        indices = fzf_choice(directory, request)
        if indices and request.get("prompt"):
            text = fzf_input(request["fzf"], request["prompt"])
            if text is None:
                indices = ""
    finally:
        discard(directory)
    command = rex_command(request)
    if request.get("client"):
        command += ["-C", request["client"]]
    command += ["do", "-s", request["session"], "-b", request["block"], "whm_picker_complete", "--args", "-"]
    arguments = {"token": request["token"], "indices": indices}
    if text is not None:
        arguments["text"] = text
    result = subprocess.run(command, input=json.dumps(arguments), capture_output=True, text=True)
    if result.returncode and indices:
        raise RuntimeError(result.stderr.strip() or "Rex could not apply the selection")


def interrupted(signum, frame):
    raise SystemExit(128 + signum)


if __name__ == "__main__":
    operation = sys.argv[1]
    if operation == "stage":
        stage()
    elif operation == "discard":
        discard(Path(sys.stdin.read()))
    elif operation == "preview":
        preview(Path(sys.argv[2]), int(sys.argv[3]))
    elif operation == "show":
        directory = Path(sys.argv[2])
        signal.signal(signal.SIGHUP, interrupted)
        signal.signal(signal.SIGTERM, interrupted)
        try:
            select(directory)
        except (OSError, RuntimeError) as error:
            print(f"\n{error}\n")
            try:
                input("Press Enter to close ")
            except (EOFError, KeyboardInterrupt):
                pass
        finally:
            discard(directory)
