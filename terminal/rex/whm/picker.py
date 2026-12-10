"""Run a resizable Rex picker and hand only selected row numbers back to Lua."""

import argparse
import curses
import json
import os
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
from pathlib import Path

from ui import PALETTES, clean, run
from picker_ui import Picker, prompt

PREFIX = "whm-rex-picker-"


def theme(request):
    appearance = request.get("appearance") or os.environ.get("WHM_APPEARANCE") or "auto"
    appearance = appearance.lower()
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


def stage():
    request = json.load(sys.stdin)
    request["token"] = secrets.token_hex(24)
    request["colors"] = theme(request)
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


def preview(request, directory, index):
    item = request["items"][index]
    if isinstance(item, str):
        return clean(item)
    body = item.get("preview", "")
    if item.get("preview_dir") and directory is not None:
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
    if item.get("preview_block") and directory is not None:
        try:
            body += "\n" + pane_preview(request, item["preview_block"]).strip("\n")
        except (OSError, RuntimeError, subprocess.SubprocessError, ValueError, KeyError):
            body += "\nPreview unavailable for this pane."
    return clean(body).strip("\n") or "No preview available"


def choose(screen, request, preview_item):
    picker = Picker(request, preview_item)
    indices = sorted(picker.marked) if request.get("resume_prompt") else []
    while True:
        if not indices:
            indices, key = picker.run(screen)
        else:
            key = ""
        if not indices or not request.get("prompt") or key:
            return indices, None, key
        text, back = prompt(screen, request["prompt"], len(indices))
        if not back:
            return (indices if text is not None else []), text, ""
        picker.marked = set(indices)
        indices = []


def shell_pick(argv):
    parser = argparse.ArgumentParser(description="Select items from stdin using WHM UI")
    parser.add_argument("--title", default="Select")
    parser.add_argument("--placeholder", default="Filter")
    parser.add_argument("--query", default="")
    parser.add_argument("--multi", action="store_true")
    parser.add_argument("--json", action="store_true", help="Read a JSON array of items; output original IDs")
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args(argv)
    if sys.stdin.isatty():
        parser.error("provide items on stdin")
    try:
        items = json.load(sys.stdin) if args.json else sys.stdin.read().splitlines()
    except (ValueError, UnicodeError) as error:
        parser.error(str(error))
    if not isinstance(items, list) or any(not isinstance(item, str) and (
        not isinstance(item, dict) or not isinstance(item.get("id"), str)
        or any(item.get(key) is not None and not isinstance(item[key], str)
               for key in ("title", "subtitle", "detail", "preview", "preview_dir", "preview_block", "icon"))
    ) for item in items):
        parser.error("items must be strings or objects with a string id")
    if not items:
        return 1
    request = {"title": args.title, "placeholder": args.placeholder, "value": args.query,
               "items": items, "multiple": args.multi, "layout": "browser",
               "preview": "visible" if args.preview else "hidden"}
    try:
        indices, _, _ = run(lambda screen: choose(screen, request,
            lambda index: preview(request, None, index)), theme(request))
    except KeyboardInterrupt:
        return 130
    except (OSError, RuntimeError, curses.error) as error:
        print(error, file=sys.stderr)
        return 1
    if not indices:
        return 130
    for index in indices:
        item = items[index]
        print(item if isinstance(item, str) else item["id"])
    return 0


def select(directory):
    request = load(directory)
    try:
        picked, text, key = run(lambda screen: choose(screen, request,
            lambda index: preview(request, directory, index)), request["colors"])
    except KeyboardInterrupt:
        picked, text, key = [], None, ""
    finally:
        discard(directory)
    indices = ",".join(str(index + 1) for index in picked)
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
    elif operation == "pick":
        sys.exit(shell_pick(sys.argv[2:]))
    elif operation == "show":
        directory = Path(sys.argv[2])
        signal.signal(signal.SIGHUP, interrupted)
        signal.signal(signal.SIGTERM, interrupted)
        try:
            select(directory)
        except (OSError, RuntimeError, curses.error) as error:
            print(f"\n{error}\n")
            try:
                input("Press Enter to close ")
            except (EOFError, KeyboardInterrupt):
                pass
        finally:
            discard(directory)
