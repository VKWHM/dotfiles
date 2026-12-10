"""Personal picker: original item identity, search, actions and previews."""

import curses
from concurrent.futures import ThreadPoolExecutor

from ui import TextInput, clean, clip, width, wrap

ICONS = {
    "terminal": "", "branch": "", "folder": "", "server": "",
    "package": "󰆦", "document": "󰂺", "code": "󰃬", "database": "",
}


def fields(item):
    if isinstance(item, str):
        return [item, "", ""]
    return [item.get("title") or item["id"], item.get("subtitle") or "", item.get("detail") or ""]


def field_text(value):
    return " ".join(clean(value).split())


def match(query, text):
    """Prefer contiguous, word-boundary and early matches; return original offsets."""
    if not query:
        return 0, []
    needle = query.lower()
    lowered = text.lower()
    offsets = None
    if len(lowered) != len(text):
        offsets = [i for i, c in enumerate(text) for _ in c.lower()]
    positions = []
    start = 0
    contiguous = lowered.find(needle)
    if contiguous >= 0:
        positions = list(range(contiguous, contiguous + len(needle)))
    else:
        for char in needle:
            index = lowered.find(char, start)
            if index < 0:
                return None
            positions.append(index)
            start = index + 1
    if offsets:
        positions = list(dict.fromkeys(offsets[p] for p in positions))
    score = 0
    for i, pos in enumerate(positions):
        score += 8
        if pos == 0 or not text[pos-1].isalnum():
            score += 7
        if i and pos == positions[i-1] + 1:
            score += 12
    score -= positions[0] + (positions[-1] - positions[0] + 1 - len(positions))
    return score, positions


def prepare(items):
    return [tuple(field_text(value) for value in fields(item)) for item in items]


def rank(query, items, prepared=None, candidates=None):
    results = []
    tokens = query.split()
    if prepared is None:
        prepared = prepare(items)
    for index in range(len(items)) if candidates is None else candidates:
        title, subtitle, detail = prepared[index]
        if not tokens:
            results.append((index, [], 0))
            continue
        score, positions = 0, set()
        for token in tokens:
            title_match = match(token, title)
            if title_match:
                score += title_match[0] + 40
                positions.update(title_match[1])
                continue
            combined = match(token, " ".join((title, subtitle, detail)))
            if not combined:
                break
            score += combined[0]
            positions.update(p for p in combined[1] if p < len(title))
        else:
            results.append((index, sorted(positions), score))
    return sorted(results, key=lambda row: -row[2])


def enabled(item):
    return isinstance(item, str) or not item.get("disabled")


class Picker:
    def __init__(self, request, preview):
        self.request = request
        self.items = request["items"]
        self.input = TextInput(request.get("value") or "")
        self.cursor = 0
        self.offset = 0
        self.marked = {i for i, item in enumerate(self.items)
                       if isinstance(item, dict) and item.get("selected") and enabled(item)}
        self.prepared = prepare(self.items)
        self.query = self.input.value
        self.results = rank(self.query, self.items, self.prepared)
        self.show_preview = not request.get("menu") and request.get(
            "preview", "hidden" if request.get("layout") == "compact" else "visible") != "hidden"
        self.can_preview = not request.get("menu") and (
            self.show_preview or any(isinstance(i, dict) and any(
                i.get(k) for k in ("preview", "preview_dir", "preview_block")) for i in self.items))
        self.preview = preview
        self.preview_cache = {}
        self.future = None
        self.preview_index = None
        self.scroll = 0
        self.wrap = True
        for pos, (index, _, _) in enumerate(self.results):
            item = self.items[index]
            if (item if isinstance(item, str) else item["id"]) == request.get("cursor") and enabled(item):
                self.cursor = pos
                break
        else:
            self.move(0)

    def current(self):
        return self.results[self.cursor][0] if self.results else None

    def move(self, direction):
        if not self.results:
            self.cursor = 0
            return
        pos = max(0, min(self.cursor + direction, len(self.results)-1))
        if direction == 0:
            while pos < len(self.results)-1 and not enabled(self.items[self.results[pos][0]]):
                pos += 1
        else:
            while 0 <= pos < len(self.results) and not enabled(self.items[self.results[pos][0]]):
                pos += 1 if direction > 0 else -1
            if not 0 <= pos < len(self.results):
                return
        self.cursor = pos

    def refilter(self):
        current = self.input.value
        candidates = sorted(row[0] for row in self.results) if current.startswith(self.query) else None
        self.results = rank(current, self.items, self.prepared, candidates)
        self.query = current
        self.cursor = self.offset = 0
        self.move(0)

    def indices(self):
        if self.request.get("multiple") and self.marked:
            return sorted(self.marked)
        current = self.current()
        return [current] if current is not None and enabled(self.items[current]) else []

    def select(self, key):
        if key == "\x1b":
            return [], "esc" if self.request.get("back") else ""
        if key == "\x03":
            return [], ""
        if key in ("\r", curses.KEY_ENTER):
            indices = self.indices()
            if indices:
                return indices, ""
        if key == "\x0f" and self.request.get("alternative") and self.indices():
            return self.indices(), "ctrl-o"
        if self.request.get("menu"):
            for index, item in enumerate(self.items):
                if isinstance(item, dict) and enabled(item) and item.get("key") == key:
                    return [index], ""
        return None

    def get_preview(self, pool):
        index = self.current()
        if index != self.preview_index:
            self.preview_index, self.scroll = index, 0
        if self.future and self.future[1].done():
            previous, future = self.future
            try:
                self.preview_cache[previous] = future.result()
            except Exception:
                self.preview_cache[previous] = "Preview unavailable"
            self.future = None
        if index is None:
            return ""
        if index not in self.preview_cache and self.future is None:
            self.future = (index, pool.submit(self.preview, index))
        return self.preview_cache.get(index, "Loading preview…")

    def draw(self, screen, pool):
        h, w = screen.size
        screen.window.erase()
        if h < 7 or w < 18:
            screen.text(0, 0, "Resize pane", "accent")
            screen.window.refresh()
            return 1
        count = f"{len(self.results)}/{len(self.items)}"
        screen.text(0, 2, self.request["title"], "accent", w-width(count)-5)
        screen.text(0, max(2, w-width(count)-2), count, "muted")
        if not self.request.get("menu"):
            screen.text(1, 2, "⌕", "accent")
            self.input.draw(screen, 1, 5, w-7, self.request.get("placeholder") or "Filter")
        else:
            screen.text(1, 2, "Choose an action", "muted")
        screen.line(2)
        hints = ["↵ "+(self.request.get("primary") or "Select"),
                 "Esc "+("Back" if self.request.get("back") else "Close")]
        if self.request.get("multiple"):
            hints += [f"Tab Mark ({len(self.marked)})", "Ctrl-A All"]
        if self.request.get("alternative"):
            hints.append("Ctrl-O "+self.request["alternative"])
        if self.request.get("secondary"):
            hints.append("Alt-↵ "+self.request["secondary"])
        if self.can_preview:
            hints.append("Ctrl-/ Preview")
        if self.request.get("context"):
            hints.append(self.request["context"])
        footer_lines = wrap(" · ".join(hints), w-3)[:2 if h >= 10 else 1]
        footer_start = h-len(footer_lines)
        bottom = footer_start-1
        side = self.show_preview and w >= 72
        left = w//2 if side else w
        end = bottom if not self.show_preview or side else max(4, bottom//2)
        capacity = max(1, end-3)
        self.offset = max(0, min(self.offset, self.cursor))
        if self.cursor >= self.offset + capacity:
            self.offset = self.cursor - capacity + 1
        if not self.results:
            screen.text(3, 2, "No matches", "muted", left-4)
        for row, (index, positions, _) in enumerate(self.results[self.offset:self.offset+capacity], 3):
            item = self.items[index]
            title, subtitle, detail = self.prepared[index]
            selected = row-3+self.offset == self.cursor
            role = "selected" if selected else "normal" if enabled(item) else "disabled"
            screen.text(row, 0, "", role, left-1, fill=True)
            marker = "✓" if index in self.marked else "❯" if selected else " "
            screen.text(row, 1, marker, role, 2)
            prefix = ""
            if isinstance(item, dict):
                if self.request.get("menu") and item.get("key"):
                    prefix += item["key"]+"  "
                if item.get("icon") in ICONS:
                    prefix += ICONS[item["icon"]]+" "
            screen.text(row, 3, prefix, role)
            start = 3+width(prefix)
            details = detail or subtitle
            detail_width = min(width(details), max(0, left//3)) if left >= 32 else 0
            available = max(0, left-start-detail_width-(3 if detail_width else 1))
            shown = clip(title, available)
            x = start
            for p, char in enumerate(shown):
                screen.text(row, x, char, "selected_match" if selected and p in positions else
                            "accent" if p in positions and enabled(item) else role, left-x-1)
                x += width(char)
            if detail_width:
                screen.text(row, left-detail_width-1, details, role if selected else "muted", detail_width)
        if self.show_preview:
            if side:
                py, px, ph, pw = 3, left+1, bottom-3, w-left-2
                for y in range(3, bottom):
                    screen.text(y, left, "│", "muted")
            else:
                screen.line(end)
                py, px, ph, pw = end+1, 1, bottom-end-1, w-2
            if ph > 0 and pw > 0:
                body = self.get_preview(pool)
                screen.text(py, px, "Preview", "panel_accent", pw, fill=True)
                lines = wrap(body, pw) if self.wrap else clean(body).expandtabs(4).splitlines()
                self.scroll = min(self.scroll, max(0, len(lines)-max(0, ph-1)))
                for y in range(ph-1):
                    line = lines[self.scroll+y] if self.scroll+y < len(lines) else ""
                    screen.text(py+1+y, px, line, "panel", pw, fill=True)
        screen.line(bottom)
        for i, line in enumerate(footer_lines):
            screen.text(footer_start+i, 1, line, "muted", w-2)
        screen.window.refresh()
        return max(1, (bottom-3 if side else bottom-end-2)//2)

    def run(self, screen):
        pool = ThreadPoolExecutor(max_workers=1)
        try:
            half = self.draw(screen, pool)
            while True:
                key = screen.read()
                if key is None:
                    if self.show_preview and self.future and self.future[1].done():
                        half = self.draw(screen, pool)
                    continue
                if key == "\x1b" and self.request.get("secondary") and screen.size[0] >= 7 and screen.size[1] >= 18:
                    screen.window.timeout(30)
                    following = screen.read()
                    screen.window.timeout(80)
                    if following in ("\r", curses.KEY_ENTER) and self.indices():
                        return self.indices(), "alt-enter"
                    if following is not None:
                        curses.unget_wch(following) if isinstance(following, str) else curses.ungetch(following)
                if (screen.size[0] < 7 or screen.size[1] < 18) and key not in ("\x1b", "\x03"):
                    half = self.draw(screen, pool)
                    continue
                selection = self.select(key)
                if selection is not None:
                    return selection
                if key in (curses.KEY_DOWN, "\x0a", "\x0e"):
                    self.move(1)
                elif key in (curses.KEY_UP, "\x0b", "\x10"):
                    self.move(-1)
                elif key in (curses.KEY_NPAGE, curses.KEY_PPAGE):
                    for _ in range(half*2):
                        self.move(1 if key == curses.KEY_NPAGE else -1)
                elif self.request.get("multiple") and key in ("\t", curses.KEY_BTAB):
                    index = self.current()
                    if index is not None and enabled(self.items[index]):
                        self.marked.symmetric_difference_update({index})
                        self.move(1 if key == "\t" else -1)
                elif self.request.get("multiple") and key == "\x01":
                    visible = {i for i, _, _ in self.results if enabled(self.items[i])}
                    if visible <= self.marked:
                        self.marked -= visible
                    else:
                        self.marked |= visible
                elif self.can_preview and key in ("\x12", "\x1f"):
                    self.show_preview = not self.show_preview
                elif self.show_preview and key == "\x14":
                    self.wrap = not self.wrap
                elif self.show_preview and key in ("\x05", "\x19", "\x04", "\x15", "\x06", "\x02"):
                    self.scroll = max(0, self.scroll + {
                        "\x05": 1, "\x19": -1, "\x04": half, "\x15": -half,
                        "\x06": 2*half, "\x02": -2*half}[key])
                elif not self.request.get("menu") and self.input.edit(key):
                    self.refilter()
                half = self.draw(screen, pool)
        finally:
            pool.shutdown(wait=False, cancel_futures=True)


def prompt(screen, options, count):
    value = TextInput(options.get("value") or "")
    while True:
        h, w = screen.size
        screen.window.erase()
        screen.text(0, 2, options["title"], "accent")
        screen.text(1, 2, options.get("context") or "", "muted")
        if options.get("count_panes"):
            screen.text(2, 2, f"{count} selected", "muted")
        screen.line(3)
        value.draw(screen, 4, 2, max(1, w-4), options.get("placeholder") or "Type text")
        screen.text(h-1, 1, "↵ "+(options.get("confirm") or "Confirm")+" · Esc "+
                    ("Back" if options.get("back") else "Close"), "muted")
        screen.window.refresh()
        key = screen.read()
        if key in ("\r", "\n", curses.KEY_ENTER):
            return value.value, False
        if key == "\x03" or key == "\x1b":
            return None, key == "\x1b" and bool(options.get("back"))
        value.edit(key)
