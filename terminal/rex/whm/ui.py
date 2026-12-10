"""Small, private terminal UI primitives for WHM Shell programs."""

import curses
import os
import re
import unicodedata
from contextlib import contextmanager

PALETTES = {
    "latte": dict(base="#eff1f5", mantle="#e6e9ef", surface0="#ccd0da", surface1="#bcc0cc",
                  text="#4c4f69", subtext0="#6c6f85", mauve="#8839ef", red="#d20f39"),
    "mocha": dict(base="#1e1e2e", mantle="#181825", surface0="#313244", surface1="#45475a",
                  text="#cdd6f4", subtext0="#a6adc8", mauve="#cba6f7", red="#f38ba8"),
}


ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)")


def clean(text):
    text = ANSI.sub("", text or "")
    return "".join(c for c in text if c in ("\n", "\t") or not unicodedata.category(c).startswith("C"))


def width(text):
    return sum(0 if unicodedata.combining(c) else 2 if unicodedata.east_asian_width(c) in "WF" else 1
               for c in text)


def clip(text, limit):
    result = []
    for c in text:
        size = width(c)
        if size > limit:
            break
        result.append(c)
        limit -= size
    return "".join(result)


def wrap(text, limit):
    limit = max(1, limit)
    lines = []
    for line in clean(text).expandtabs(4).split("\n"):
        part, used = [], 0
        for char in line:
            size = width(char)
            if part and used + size > limit:
                lines.append("".join(part))
                part, used = [], 0
            part.append(char)
            used += size
        lines.append("".join(part))
    return lines


def terminal_color(color):
    rgb = tuple(int(color[i:i + 2], 16) for i in (1, 3, 5))
    levels = [0, 95, 135, 175, 215, 255]
    cube = [(16 + 36*r + 6*g + b, (levels[r], levels[g], levels[b]))
            for r in range(6) for g in range(6) for b in range(6)]
    gray = [(232+i, (8+10*i,)*3) for i in range(24)]
    return min(cube + gray, key=lambda entry: sum((a-b)**2 for a, b in zip(rgb, entry[1])))[0]


class Screen:
    def __init__(self, window, colors):
        self.window = window
        self.styles = {}
        roles = {
            "normal": ("text", "base"), "muted": ("subtext0", "base"),
            "accent": ("mauve", "base"), "selected": ("text", "surface0"),
            "selected_match": ("mauve", "surface0"), "panel": ("text", "mantle"),
            "panel_accent": ("mauve", "mantle"), "error": ("red", "base"),
            "disabled": ("subtext0", "base"),
        }
        if curses.has_colors() and curses.COLORS >= 256 and curses.COLOR_PAIRS > len(roles):
            for index, (role, (fg, bg)) in enumerate(roles.items(), 1):
                curses.init_pair(index, terminal_color(colors[fg]), terminal_color(colors[bg]))
                self.styles[role] = curses.color_pair(index)
        else:
            self.styles = {"selected": curses.A_REVERSE, "selected_match": curses.A_REVERSE | curses.A_BOLD,
                           "accent": curses.A_BOLD, "muted": curses.A_DIM, "disabled": curses.A_DIM,
                           "panel_accent": curses.A_BOLD, "error": curses.A_BOLD}
        window.bkgd(" ", self.styles.get("normal", 0))
        window.keypad(True)
        curses.raw()
        curses.nonl()
        window.timeout(80)
        curses.set_escdelay(25)
        try:
            curses.curs_set(0)
        except curses.error:
            pass

    @property
    def size(self):
        return self.window.getmaxyx()

    def text(self, y, x, text, role="normal", limit=None, fill=False):
        h, w = self.size
        if not (0 <= y < h and 0 <= x < w):
            return
        limit = min(w-x, limit if limit is not None else w-x)
        if y == h-1:
            limit = min(limit, w-x-1)
        if limit <= 0:
            return
        text = clip(clean(text).replace("\n", " ").replace("\t", " "), limit)
        if fill:
            text += " " * (limit-width(text))
        try:
            self.window.addstr(y, x, text, self.styles.get(role, 0))
        except curses.error:
            pass

    def line(self, y, x=0, limit=None):
        self.text(y, x, "─" * (limit or self.size[1]), "muted", limit)

    def read(self):
        try:
            return self.window.get_wch()
        except curses.error:
            return None


class TextInput:
    def __init__(self, value=""):
        self.value = value
        self.cursor = len(value)

    def edit(self, key):
        before = self.value
        if key in (curses.KEY_BACKSPACE, "\x7f", "\b"):
            if self.cursor:
                self.value = self.value[:self.cursor-1] + self.value[self.cursor:]
                self.cursor -= 1
        elif key == curses.KEY_DC:
            self.value = self.value[:self.cursor] + self.value[self.cursor+1:]
        elif key == curses.KEY_LEFT:
            self.cursor = max(0, self.cursor-1)
        elif key == curses.KEY_RIGHT:
            self.cursor = min(len(self.value), self.cursor+1)
        elif key == curses.KEY_HOME:
            self.cursor = 0
        elif key == curses.KEY_END:
            self.cursor = len(self.value)
        elif key == "\x17":
            prefix = self.value[:self.cursor].rstrip()
            start = len(prefix)
            while start and not prefix[start-1].isspace():
                start -= 1
            self.value = self.value[:start] + self.value[self.cursor:]
            self.cursor = start
        elif isinstance(key, str) and key.isprintable():
            self.value = self.value[:self.cursor] + key + self.value[self.cursor:]
            self.cursor += len(key)
        return before != self.value

    def draw(self, screen, y, x, limit, placeholder):
        if not self.value:
            screen.text(y, x, placeholder, "muted", limit)
            return
        start = 0
        while width(self.value[start:self.cursor]) >= limit and start < self.cursor:
            start += 1
        visible = clip(self.value[start:], limit)
        screen.text(y, x, visible, limit=limit)
        pos = width(self.value[start:self.cursor])
        character = self.value[self.cursor:self.cursor+1] or " "
        if pos < limit:
            screen.text(y, x+pos, character, "selected", limit-pos)


@contextmanager
def terminal_io():
    """Keep curses on the controlling TTY, not a shell pipeline's stdout."""
    tty = os.open("/dev/tty", os.O_RDWR)
    saved = [os.dup(fd) for fd in (0, 1)]
    try:
        for fd in (0, 1):
            os.dup2(tty, fd)
        yield
    finally:
        for fd, original in enumerate(saved):
            os.dup2(original, fd)
            os.close(original)
        os.close(tty)


def run(view, colors):
    with terminal_io():
        return curses.wrapper(lambda window: view(Screen(window, colors)))
