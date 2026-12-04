"""Extract completed Zsh command regions from a Rex HTML capture."""

import html
import json
import os
import re
import shutil
import sys
import tempfile
from html.parser import HTMLParser
from pathlib import Path


MARKER = re.compile(
    r"https://whm\.invalid/rex-history/(part|start|end)/([0-9_]{1,80})"
    r"(?:/([0-9]{1,2}))?(?:/([0-9a-f]{1,1024}))?"
)
HTML_START = '<div style="font-family: monospace; white-space: pre;">'
ANSI_COLORS = (
    "000000", "cd0000", "00cd00", "cdcd00", "0000ee", "cd00cd", "00cdcd", "e5e5e5",
    "7f7f7f", "ff0000", "00ff00", "ffff00", "5c5cff", "ff00ff", "00ffff", "ffffff",
)
MAX_PARTS = 32
PART_HEX_LENGTH = 1024


def palette_fallback(match):
    index = int(match[1])
    if index < 16:
        color = ANSI_COLORS[index]
    elif index < 232:
        level = (0, 95, 135, 175, 215, 255)
        red, remainder = divmod(index - 16, 36)
        green, blue = divmod(remainder, 6)
        color = f"{level[red]:02x}{level[green]:02x}{level[blue]:02x}"
    elif index < 256:
        color = f"{8 + 10 * (index - 232):02x}" * 3
    else:
        return match[0]
    return f"var(--vt-palette-{index},#{color})"


class CommandCapture(HTMLParser):
    def __init__(self):
        super().__init__()
        self.records = []
        self.styles = []
        self.marker = None
        self.marker_had_newline = False
        self.current = None
        self.parts_id = None
        self.parts = {}

    def handle_starttag(self, tag, attributes):
        attrs = dict(attributes)
        if tag == "a":
            match = MARKER.fullmatch(attrs.get("href") or "")
            if match:
                kind, command_id, number, chunk = match.groups()
                self.marker = (kind, command_id, int(number) if number else 0, chunk)
                if kind in ("part", "start"):
                    self.current = None
                elif self.current and self.current["id"] == command_id:
                    record = self.current
                    self.records.append({
                        "command": record["command"],
                        "output": "".join(record["text"]),
                        "html": HTML_START + "".join(record["html"])
                        + "".join(f"</{tag}>" for tag, _ in reversed(self.styles)) + "</div>",
                    })
                    self.current = None
        elif tag in ("span", "div"):
            style = re.sub(r"var\(--vt-palette-([0-9]{1,3})\)", palette_fallback, attrs.get("style") or "")
            opening = f'<{tag} style="{html.escape(style, quote=True)}">'
            self.styles.append((tag, opening))
            if self.current and self.marker is None:
                self.current["html"].append(opening)
        elif tag == "br":
            self.handle_data("\n")

    def handle_endtag(self, tag):
        if self.styles and self.styles[-1][0] == tag:
            self.styles.pop()
            if self.current and self.marker is None:
                self.current["html"].append(f"</{tag}>")
        elif tag == "a" and self.marker is not None:
            kind, command_id, number, chunk = self.marker
            self.marker = None
            if kind == "part" and chunk and 1 <= number <= MAX_PARTS:
                if self.parts_id != command_id:
                    self.parts_id = command_id
                    self.parts.clear()
                self.parts[number] = chunk
            elif kind == "start":
                command = None
                if self.parts_id == command_id and 1 <= number <= MAX_PARTS:
                    try:
                        parts = [self.parts[index] for index in range(1, number + 1)]
                        if all(len(part) == PART_HEX_LENGTH for part in parts[:-1]):
                            command = bytes.fromhex("".join(parts)).decode("utf-8")
                    except (KeyError, ValueError):
                        pass
                self.parts.clear()
                self.current = {
                    "id": command_id,
                    "command": command,
                    "text": [],
                    "html": [opening for _, opening in self.styles],
                    "skip_newline": not self.marker_had_newline,
                }
            self.marker_had_newline = False

    def handle_data(self, data):
        if self.marker is not None:
            self.marker_had_newline |= "\n" in data
        elif self.current:
            if self.current["skip_newline"]:
                data = data.removeprefix("\n")
                self.current["skip_newline"] = False
            self.current["text"].append(data)
            self.current["html"].append(html.escape(data, quote=False))


def parse(search=False):
    capture = CommandCapture()
    capture.feed(sys.stdin.buffer.read().decode("utf-8", errors="replace"))
    capture.close()
    if search:
        outputs = [record["output"] for record in capture.records]
        if capture.current:
            outputs.append("".join(capture.current["text"]))
        json.dump({"output": "\n".join(outputs)} if outputs else {}, sys.stdout, ensure_ascii=False)
    else:
        json.dump(capture.records, sys.stdout, ensure_ascii=False)


def export(path):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temporary:
        temporary_path = Path(temporary.name)
        try:
            shutil.copyfileobj(sys.stdin.buffer, temporary)
            temporary.flush()
            os.link(temporary_path, path)
        finally:
            temporary_path.unlink()


if __name__ == "__main__":
    if len(sys.argv) == 1:
        parse()
    elif sys.argv[1] == "--search":
        parse(search=True)
    elif len(sys.argv) == 3 and sys.argv[1] == "--export":
        try:
            export(Path(sys.argv[2]))
        except OSError as error:
            sys.exit(error.strerror)
