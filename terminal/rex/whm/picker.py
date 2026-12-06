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
ICONS = {
    "terminal": "", "branch": "", "folder": "", "server": "",
    "package": "󰆦", "document": "󰂺", "code": "󰃬", "database": "",
}
PALETTES = {
    "latte": dict(base="#eff1f5", mantle="#e6e9ef", surface0="#ccd0da", surface1="#bcc0cc",
                  text="#4c4f69", subtext0="#6c6f85", mauve="#8839ef", red="#d20f39"),
    "mocha": dict(base="#1e1e2e", mantle="#181825", surface0="#313244", surface1="#45475a",
                  text="#cdd6f4", subtext0="#a6adc8", mauve="#cba6f7", red="#f38ba8"),
}


def clean(text):
    return CONTROL.sub("", text or "")


def theme(request):
    appearance = request.get("appearance") or "auto"
    if appearance == "auto":
        command = (["/usr/bin/defaults", "read", "-g", "AppleInterfaceStyle"] if sys.platform == "darwin"
                   else ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"])
        try:
            output = subprocess.run(command, capture_output=True, text=True, timeout=1).stdout.lower()
            appearance = ("dark" if "dark" in output else "light") if sys.platform == "darwin" else (
                "light" if "light" in output else "dark"
            )
        except (OSError, subprocess.TimeoutExpired):
            appearance = os.environ.get("WHM_APPEARANCE", "dark").lower()
    palettes = request.get("palettes") or PALETTES
    return palettes["latte" if appearance.startswith("light") else "mocha"]


def paint(text, color):
    channels = ";".join(str(int(color[i:i + 2], 16)) for i in (1, 3, 5))
    return f"\x1b[38;2;{channels}m{text}\x1b[39m"


def fzf_environment():
    env = os.environ.copy()
    env.pop("FZF_DEFAULT_OPTS", None)
    env.pop("FZF_DEFAULT_OPTS_FILE", None)
    env["SHELL"] = "/bin/sh"
    return env


def stage():
    request = json.load(sys.stdin)
    fzf = shutil.which(request.get("fzf") or "fzf")
    if not fzf:
        sys.exit("fzf is unavailable")
    request["fzf"] = fzf
    request["token"] = secrets.token_hex(24)
    request["colors"] = theme(request)
    help_text = subprocess.run(
        [fzf, "--help"], env=fzf_environment(), capture_output=True, timeout=2, check=True,
    ).stdout
    request["footer"] = b"--footer=" in help_text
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
    body = item.get("preview", "")
    if item.get("preview_dir"):
        cached = directory / f"git-{index}"
        try:
            if cached.is_file():
                body = cached.read_text()
            else:
                git = ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", item["preview_dir"]]
                status = subprocess.run(git + ["status", "--short", "--branch"], capture_output=True, timeout=2)
                log = subprocess.run(git + ["log", "-6", "--oneline", "--no-color"], capture_output=True, timeout=2)
                if status.returncode == 0:
                    body = "Working tree\n" + status.stdout[:12000].decode("utf-8", errors="replace")
                    if log.returncode == 0:
                        body += "\nRecent commits\n" + log.stdout[:4000].decode("utf-8", errors="replace")
                    cached.write_text(body)
        except (OSError, subprocess.TimeoutExpired):
            pass
    if item.get("preview_block"):
        try:
            body += "\n" + pane_preview(request, item["preview_block"]).strip("\n")
        except (OSError, RuntimeError, subprocess.SubprocessError, ValueError, KeyError):
            body += "\nPreview unavailable for this pane."
    if body.strip():
        for line in clean(body).strip("\n").split("\n"):
            if line.startswith("› "):
                line = paint(line, request["colors"]["mauve"])
            print(line)
    else:
        print("No preview available")


def fzf_options(request, prompt, default):
    colors = request["colors"]
    roles = {
        "bg": "base", "fg": "text", "bg+": "surface0", "fg+": "text", "gutter": "base",
        "border": "surface1", "separator": "surface1", "label": "text", "header": "subtext0",
        "input-bg": "mantle", "input-border": "surface1",
        "preview-bg": "mantle", "preview-border": "surface1", "info": "subtext0",
        "pointer": "mauve", "prompt": "mauve", "marker": "mauve", "hl": "mauve", "hl+": "mauve",
    }
    if request["footer"]:
        roles.update(footer="subtext0", **{"footer-border": "surface1"})
    options = [
        request["fzf"], "--layout=reverse", "--border=rounded", "--padding=0,1",
        "--color=" + ",".join(f"{role}:{colors[key]}" for role, key in roles.items()),
        "--prompt=⌕  ", "--ghost=" + clean(prompt.get("placeholder") or default),
        "--input-border=bottom", "--separator=",
        "--border-label= " + clean(prompt["title"]) + " ",
    ]
    if prompt.get("value"):
        options.append("--query=" + prompt["value"])
    return options


def run_fzf(options, rows=""):
    result = subprocess.run(options, input=rows.encode(), stdout=subprocess.PIPE, env=fzf_environment())
    if result.returncode == 130 or (result.returncode == 1 and not result.stdout):
        return None
    if result.returncode not in (0, 1):
        raise RuntimeError(f"fzf exited with code {result.returncode}")
    return result.stdout.decode()


def footer(request, text):
    if request["footer"]:
        return ["--footer=" + text, "--footer-border=top"]
    return ["--header=" + text]


def fzf_input(request, prompt, selected):
    options = fzf_options(request, prompt, "Type text")
    confirm = clean(prompt.get("confirm") or "Confirm").lower()
    context = clean(prompt.get("context"))
    if prompt.get("count_panes"):
        count = selected.count(",") + 1
        context += f" · {count} {'pane' if count == 1 else 'panes'}"
    output = run_fzf(options + [
        "--no-info", "--print-query", "--expect=enter,esc", "--bind=ctrl-c:abort",
    ] + footer(request, "    ".join(filter(None, [
        context, f"↵ {confirm.title()}", "Esc Back" if prompt.get("back") else "Esc Close",
    ]))))
    if output is None:
        return None, False
    value, _, key = output.partition("\n")
    if key.strip() == "enter":
        return value, False
    return None, key.strip() == "esc" and bool(prompt.get("back"))


def fzf_choice(directory, request):
    options = fzf_options(request, request, "Filter") + [
        "--ansi", "--delimiter=\t", "--with-nth=3..", "--info=inline-right",
        "--pointer=❯", "--marker=✓", "--highlight-line", "--ellipsis=…", "--scrollbar=│",
        "--bind=enter:transform([ {2} = enabled ] && echo accept || echo bell)",
        "--bind=ctrl-j:down,ctrl-k:up,ctrl-n:down,ctrl-p:up,ctrl-c:abort",
    ]
    primary = clean(request.get("primary") or ("Confirm" if request.get("multiple") else "Select"))
    keys = [f"↵ {primary}", "Esc Back" if request.get("back") else "Esc Close"]
    expect = []
    if request.get("back"):
        expect.append("esc")
    if request.get("alternative"):
        expect.append("ctrl-o")
        keys.insert(1, "Ctrl-O " + clean(request["alternative"]))
    if request.get("secondary"):
        expect.append("alt-enter")
        keys.insert(1, "Alt-↵ " + clean(request["secondary"]))
    if expect:
        options.append("--expect=" + ",".join(expect))
    if request.get("menu"):
        options.append("--no-input")
        for index, item in enumerate(request["items"], start=1):
            key = item.get("key") if isinstance(item, dict) else None
            if key and re.fullmatch("[a-z]", key) and not item.get("disabled"):
                options.append(f"--bind={key}:pos({index})+accept")
    elif request.get("preview", "hidden" if request.get("layout") == "compact" else "visible") != "hidden":
        preview_command = shlex.join([sys.executable, str(Path(__file__).resolve()), "preview", str(directory)]) + " {1}"
        options += [
            "--preview=" + preview_command, "--preview-label= Preview ",
            "--preview-window=right,52%,border-left,wrap,<42(down,45%,border-top,wrap)",
            "--bind=ctrl-r:toggle-preview,ctrl-/:toggle-preview,ctrl-t:toggle-preview-wrap",
            "--bind=ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up",
            "--bind=ctrl-e:preview-down,ctrl-y:preview-up,ctrl-f:preview-page-down,ctrl-b:preview-page-up",
        ]
        keys.append("Ctrl-/ Preview")
    starts = []
    if request.get("multiple"):
        options.append("--multi")
        options.append("--bind=ctrl-a:toggle-all,tab:toggle+down,shift-tab:toggle+up")
        keys = ["Tab Mark", "Ctrl-A All"] + keys
        starts = [
            f"pos({index})+toggle" for index, item in enumerate(request["items"], start=1)
            if isinstance(item, dict) and item.get("selected")
        ]
    if request.get("cursor"):
        for index, item in enumerate(request["items"], start=1):
            if isinstance(item, dict) and item["id"] == request["cursor"] and not item.get("disabled"):
                starts.append(f"pos({index})")
                break
    elif starts:
        starts.append("first")
    if starts:
        options.append("--bind=load:" + "+".join(starts))
    context = " ".join(clean(request.get("context")).split())
    room = max(8, (request.get("columns") or 64) - len("    ".join(keys)) - 10)
    if len(context) > room:
        context = context[:room - 1] + "…"
    options += footer(request, "    ".join(([context] if context else []) + keys))

    rows = []
    colors = request["colors"]
    for index, item in enumerate(request["items"], start=1):
        item = {"id": item} if isinstance(item, str) else item
        title, subtitle, detail = (" ".join(clean(value).split()) for value in fields(item))
        disabled = item.get("disabled")
        icon = ICONS.get(item.get("icon"))
        label = (paint(icon, colors["subtext0"]) + "  " if icon else "") + title
        if request.get("menu") and item.get("key"):
            label = paint(item["key"], colors["mauve"]) + "  " + label
        if disabled:
            label = paint((icon + "  " if icon else "") + title, colors["subtext0"])
        if detail or subtitle:
            width = request.get("columns") or 64
            if request.get("layout") == "compact":
                label += " " * max(3, min(width - 9, 78) - len(title) - len(detail or subtitle) - (3 if icon else 0))
            else:
                label += "   "
            label += paint(detail or subtitle, colors["red" if disabled else "subtext0"])
        rows.append(f"{index}\t{'disabled' if disabled else 'enabled'}\t{label}")
    output = (run_fzf(options, "\n".join(rows)) or "").splitlines()
    key = output.pop(0) if expect and output else ""
    selected = [line.split("\t", 2) for line in output]
    return ",".join(row[0] for row in selected if row[1] == "enabled"), key


def select(directory):
    request = load(directory)
    text = None
    key = ""
    indices = ""
    if request.get("resume_prompt"):
        indices = ",".join(
            str(index) for index, item in enumerate(request["items"], start=1)
            if isinstance(item, dict) and item.get("selected")
        )
    try:
        while True:
            if not indices:
                indices, key = fzf_choice(directory, request)
            if not indices or not request.get("prompt") or key:
                break
            text, go_back = fzf_input(request, request["prompt"], indices)
            if not go_back:
                if text is None:
                    indices = ""
                break
            marked = set(indices.split(","))
            for index, item in enumerate(request["items"], start=1):
                if isinstance(item, dict):
                    item["selected"] = str(index) in marked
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
    if key:
        arguments["key"] = key
    result = subprocess.run(command, input=json.dumps(arguments), capture_output=True, text=True, start_new_session=True)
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
