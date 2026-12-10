use std::{
    cmp::Reverse,
    collections::{BTreeSet, HashMap},
    sync::Arc,
};

use anyhow::{Context, Result};
use crossterm::event::{Event, EventStream, KeyCode, KeyEvent, KeyEventKind, KeyModifiers};
use futures_util::StreamExt;
use nucleo_matcher::{
    Config, Matcher, Utf32Str,
    pattern::{CaseMatching, Normalization, Pattern},
};
use ratatui::{
    Frame,
    layout::{Constraint, Layout, Rect},
    style::Style,
    text::{Line, Span},
    widgets::{Block, BorderType, List, ListItem, Paragraph, Wrap},
};
use tokio::{sync::mpsc, task::JoinHandle};
use unicode_width::UnicodeWidthStr;

use crate::{
    model::{Action, Item, Prompt, Request, Selection},
    preview,
    ui::{Surface, TextInput, Theme, clean, clip, inline},
};

#[derive(Debug, Clone)]
struct Row {
    index: usize,
    score: u32,
    highlights: Vec<u32>,
}

#[derive(Debug)]
struct Fields {
    title: String,
    metadata: String,
    search: String,
}

impl Fields {
    fn new(item: &Item) -> Self {
        let title = inline(item.title());
        let subtitle = item
            .data()
            .and_then(|d| d.subtitle.as_deref())
            .map(inline)
            .unwrap_or_default();
        let detail = item
            .data()
            .and_then(|d| d.detail.as_deref())
            .map(inline)
            .unwrap_or_default();
        let search = format!("{title} {subtitle} {detail}");
        Self {
            title,
            metadata: if detail.is_empty() { subtitle } else { detail },
            search,
        }
    }
}

fn rank(fields: &[Fields], query: &str) -> Vec<Row> {
    if query.trim().is_empty() {
        return (0..fields.len())
            .map(|index| Row {
                index,
                score: 0,
                highlights: vec![],
            })
            .collect();
    }
    let pattern = Pattern::parse(query, CaseMatching::Ignore, Normalization::Smart);
    let mut matcher = Matcher::new(Config::DEFAULT);
    let mut buffer = Vec::new();
    let mut indices = Vec::new();
    let mut rows = Vec::new();
    for (index, field) in fields.iter().enumerate() {
        indices.clear();
        let score = pattern.indices(
            Utf32Str::new(&field.title, &mut buffer),
            &mut matcher,
            &mut indices,
        );
        let score = match score {
            Some(score) => score.saturating_add(100),
            None => {
                indices.clear();
                match pattern.indices(
                    Utf32Str::new(&field.search, &mut buffer),
                    &mut matcher,
                    &mut indices,
                ) {
                    Some(score) => {
                        indices.retain(|i| (*i as usize) < field.title.chars().count());
                        score
                    }
                    None => continue,
                }
            }
        };
        indices.sort_unstable();
        indices.dedup();
        rows.push(Row {
            index,
            score,
            highlights: indices.clone(),
        });
    }
    rows.sort_by_key(|row| Reverse(row.score));
    rows
}

struct PromptState {
    options: Prompt,
    input: TextInput,
    selected: Vec<usize>,
}

struct State {
    request: Arc<Request>,
    fields: Vec<Fields>,
    input: TextInput,
    rows: Vec<Row>,
    cursor: usize,
    offset: usize,
    marked: BTreeSet<usize>,
    can_preview: bool,
    show_preview: bool,
    preview_wrap: bool,
    scroll: u16,
    prompt: Option<PromptState>,
}

impl State {
    fn new(request: Arc<Request>) -> Self {
        let fields: Vec<_> = request.items.iter().map(Fields::new).collect();
        let input = TextInput::new(request.value.as_deref().unwrap_or_default());
        let rows = rank(&fields, &input.value());
        let marked = request
            .items
            .iter()
            .enumerate()
            .filter_map(|(i, item)| {
                (request.multiple && item.enabled() && item.data().is_some_and(|d| d.selected))
                    .then_some(i)
            })
            .collect::<BTreeSet<_>>();
        let can_preview = !request.menu
            && (request.preview.as_deref() != Some("hidden")
                && request.layout.as_deref() != Some("compact")
                || request.preview.as_deref() == Some("visible")
                || request.items.iter().any(|item| {
                    item.data().is_some_and(|d| {
                        d.preview.is_some() || d.preview_dir.is_some() || d.preview_block.is_some()
                    })
                }));
        let show_preview = can_preview
            && request.preview.as_deref().unwrap_or(
                if request.layout.as_deref() == Some("compact") {
                    "hidden"
                } else {
                    "visible"
                },
            ) != "hidden";
        let cursor = rows
            .iter()
            .position(|row| {
                request.items[row.index].enabled()
                    && request
                        .cursor
                        .as_deref()
                        .is_some_and(|id| id == request.items[row.index].id())
            })
            .or_else(|| {
                rows.iter()
                    .position(|row| request.items[row.index].enabled())
            })
            .unwrap_or(0);
        let prompt = if request.resume_prompt && !marked.is_empty() {
            request.prompt.clone().map(|options| PromptState {
                input: TextInput::new(options.value.as_deref().unwrap_or_default()),
                options,
                selected: marked.iter().copied().collect(),
            })
        } else {
            None
        };
        Self {
            request,
            fields,
            input,
            rows,
            cursor,
            offset: 0,
            marked,
            can_preview,
            show_preview,
            preview_wrap: true,
            scroll: 0,
            prompt,
        }
    }

    fn current(&self) -> Option<usize> {
        self.rows.get(self.cursor).map(|row| row.index)
    }

    fn enabled(&self, index: usize) -> bool {
        self.request.items[index].enabled()
    }

    fn selected(&self) -> Vec<usize> {
        if self.request.multiple && !self.marked.is_empty() {
            return self.marked.iter().copied().collect();
        }
        self.current()
            .filter(|i| self.enabled(*i))
            .into_iter()
            .collect()
    }

    fn move_cursor(&mut self, amount: i32) {
        for _ in 0..amount.unsigned_abs() {
            let next = if amount > 0 {
                ((self.cursor + 1)..self.rows.len()).find(|&pos| self.enabled(self.rows[pos].index))
            } else {
                (0..self.cursor)
                    .rev()
                    .find(|&pos| self.enabled(self.rows[pos].index))
            };
            match next {
                Some(pos) => self.cursor = pos,
                None => break,
            }
        }
    }

    fn refilter(&mut self) {
        self.rows = rank(&self.fields, &self.input.value());
        self.cursor = self
            .rows
            .iter()
            .position(|row| self.enabled(row.index))
            .unwrap_or(0);
        self.offset = 0;
        self.scroll = 0;
    }

    fn choose(&mut self, action: Action, indices: Vec<usize>) -> Option<Selection> {
        if indices.is_empty() {
            return None;
        }
        if action == Action::Accept
            && let Some(options) = self.request.prompt.clone()
        {
            self.prompt = Some(PromptState {
                input: TextInput::new(options.value.as_deref().unwrap_or_default()),
                options,
                selected: indices,
            });
            return None;
        }
        Some(Selection {
            indices,
            text: None,
            action,
        })
    }

    fn key(&mut self, key: KeyEvent, page: u16) -> Option<Selection> {
        let ctrl = key.modifiers.contains(KeyModifiers::CONTROL);
        let alt = key.modifiers.contains(KeyModifiers::ALT);
        if key.code == KeyCode::Char('c') && ctrl {
            return Some(Selection::cancel(false));
        }

        if let Some(prompt) = &mut self.prompt {
            match key.code {
                KeyCode::Esc if prompt.options.back => {
                    self.marked = prompt.selected.iter().copied().collect();
                    self.prompt = None;
                }
                KeyCode::Esc => return Some(Selection::cancel(false)),
                KeyCode::Enter => {
                    return Some(Selection {
                        indices: prompt.selected.clone(),
                        text: Some(prompt.input.value()),
                        action: Action::Accept,
                    });
                }
                _ => {
                    prompt.input.edit(key);
                }
            }
            return None;
        }

        let action = match key.code {
            KeyCode::Esc => return Some(Selection::cancel(self.request.back)),
            KeyCode::Enter if alt && self.request.secondary.is_some() => Some(Action::Secondary),
            KeyCode::Enter if !alt => Some(Action::Accept),
            KeyCode::Char('o') if ctrl && self.request.alternative.is_some() => {
                Some(Action::Alternative)
            }
            _ => None,
        };
        if let Some(action) = action {
            return self.choose(action, self.selected());
        }

        if self.request.menu
            && !ctrl
            && !alt
            && let KeyCode::Char(ch) = key.code
            && let Some(index) = self.request.items.iter().position(|item| {
                item.enabled()
                    && item
                        .data()
                        .and_then(|d| d.key.as_deref())
                        .is_some_and(|k| k == ch.to_string())
            })
        {
            return self.choose(Action::Accept, vec![index]);
        }

        match key.code {
            KeyCode::Down => self.move_cursor(1),
            KeyCode::Up => self.move_cursor(-1),
            KeyCode::Char('j' | 'n') if ctrl => self.move_cursor(1),
            KeyCode::Char('k' | 'p') if ctrl => self.move_cursor(-1),
            KeyCode::PageDown => self.move_cursor(page as i32),
            KeyCode::PageUp => self.move_cursor(-(page as i32)),
            KeyCode::Tab | KeyCode::BackTab if self.request.multiple => {
                if let Some(index) = self.current().filter(|i| self.enabled(*i)) {
                    if !self.marked.remove(&index) {
                        self.marked.insert(index);
                    }
                    self.move_cursor(if key.code == KeyCode::BackTab { -1 } else { 1 });
                }
            }
            KeyCode::Char('a') if ctrl && self.request.multiple => {
                let visible: BTreeSet<_> = self
                    .rows
                    .iter()
                    .map(|row| row.index)
                    .filter(|i| self.enabled(*i))
                    .collect();
                if visible.is_subset(&self.marked) {
                    self.marked.retain(|i| !visible.contains(i));
                } else {
                    self.marked.extend(visible);
                }
            }
            KeyCode::Char('r' | '/' | '_') if ctrl && self.can_preview => {
                self.show_preview = !self.show_preview
            }
            KeyCode::Char('t') if ctrl && self.show_preview => {
                self.preview_wrap = !self.preview_wrap
            }
            KeyCode::Char('e' | 'y' | 'd' | 'u' | 'f' | 'b') if ctrl && self.show_preview => {
                let amount = match key.code {
                    KeyCode::Char('e') => 1,
                    KeyCode::Char('y') => -1,
                    KeyCode::Char('d') => i32::from(page / 2).max(1),
                    KeyCode::Char('u') => -i32::from(page / 2).max(1),
                    KeyCode::Char('f') => i32::from(page),
                    _ => -i32::from(page),
                };
                self.scroll =
                    (i32::from(self.scroll) + amount).clamp(0, i32::from(u16::MAX)) as u16;
            }
            _ if !self.request.menu && self.input.edit(key) => {
                self.refilter();
            }
            _ => {}
        }
        None
    }

    fn paste(&mut self, text: &str) {
        if let Some(prompt) = &mut self.prompt {
            prompt.input.paste(text);
        } else if !self.request.menu && self.input.paste(text) {
            self.refilter();
        }
    }
}

fn icon(name: Option<&str>) -> &'static str {
    match name {
        Some("terminal") => " ",
        Some("branch") => " ",
        Some("folder") => " ",
        Some("server") => " ",
        Some("package") => "󰆦 ",
        Some("document") => "󰂺 ",
        Some("code") => "󰃬 ",
        Some("database") => " ",
        _ => "",
    }
}

fn item_line(state: &State, row: &Row, selected: bool, width: u16, theme: Theme) -> Line<'static> {
    let item = &state.request.items[row.index];
    let field = &state.fields[row.index];
    let bg = if selected { theme.surface } else { theme.base };
    let normal = Style::default()
        .fg(if item.enabled() {
            theme.text
        } else {
            theme.muted
        })
        .bg(bg);
    let accent = normal.fg(if item.enabled() {
        theme.accent
    } else {
        theme.muted
    });
    let marker = if state.marked.contains(&row.index) {
        "✓ "
    } else if selected {
        "❯ "
    } else {
        "  "
    };
    let mut prefix = marker.to_owned();
    if let Some(data) = item.data() {
        if state.request.menu
            && let Some(key) = &data.key
        {
            prefix.push_str(&format!("{key}  "));
        }
        prefix.push_str(icon(data.icon.as_deref()));
    }
    let meta_width = if width >= 32 {
        field.metadata.width().min(width as usize / 3)
    } else {
        0
    };
    let available =
        (width as usize).saturating_sub(prefix.width() + meta_width + usize::from(meta_width > 0));
    let title = clip(&field.title, available);
    let mut spans = vec![Span::styled(prefix, accent)];
    let mut previous = None;
    let mut segment = String::new();
    for (i, ch) in title.chars().enumerate() {
        let matched = row.highlights.binary_search(&(i as u32)).is_ok();
        if previous.is_some_and(|old| old != matched) {
            spans.push(Span::styled(
                std::mem::take(&mut segment),
                if previous == Some(true) {
                    accent
                } else {
                    normal
                },
            ));
        }
        previous = Some(matched);
        segment.push(ch);
    }
    spans.push(Span::styled(
        segment,
        if previous == Some(true) {
            accent
        } else {
            normal
        },
    ));
    if meta_width > 0 {
        spans.push(Span::styled(
            " ".repeat(available.saturating_sub(title.width()) + 1),
            normal,
        ));
        spans.push(Span::styled(
            clip(&field.metadata, meta_width),
            normal.fg(theme.muted),
        ));
    }
    Line::from(spans).style(normal)
}

fn hints(state: &State) -> String {
    let r = &state.request;
    let mut hints = vec![
        format!("↵ {}", r.primary.as_deref().unwrap_or("Select")),
        format!("Esc {}", if r.back { "Back" } else { "Close" }),
    ];
    if r.multiple {
        hints.extend([
            format!("Tab Mark ({})", state.marked.len()),
            "Ctrl-A All".into(),
        ]);
    }
    if let Some(action) = &r.alternative {
        hints.push(format!("Ctrl-O {action}"));
    }
    if let Some(action) = &r.secondary {
        hints.push(format!("Alt-↵ {action}"));
    }
    if state.can_preview {
        hints.push("Ctrl-/ Preview".into());
    }
    if let Some(context) = &r.context {
        hints.push(inline(context));
    }
    hints.join(" · ")
}

fn draw_prompt(frame: &mut Frame, area: Rect, prompt: &PromptState, theme: Theme) {
    let rows = Layout::vertical([
        Constraint::Length(1),
        Constraint::Length(1),
        Constraint::Length(1),
        Constraint::Min(0),
        Constraint::Length(1),
    ])
    .split(area);
    frame.render_widget(
        Paragraph::new(inline(&prompt.options.title)).style(theme.accent()),
        rows[0],
    );
    let mut context = inline(prompt.options.context.as_deref().unwrap_or_default());
    if prompt.options.count_panes {
        context.push_str(&format!(" · {} selected", prompt.selected.len()));
    }
    frame.render_widget(Paragraph::new(context).style(theme.muted()), rows[1]);
    frame.render_widget(
        Paragraph::new(
            prompt
                .input
                .line(&prompt.options.placeholder, rows[2].width, theme),
        ),
        rows[2],
    );
    frame.render_widget(
        Paragraph::new(format!(
            "↵ {} · Esc {}",
            prompt.options.confirm.as_deref().unwrap_or("Confirm"),
            if prompt.options.back { "Back" } else { "Close" }
        ))
        .style(theme.muted()),
        rows[4],
    );
}

fn draw(frame: &mut Frame, state: &mut State, theme: Theme, preview: &str) -> u16 {
    let area = frame.area();
    let border = Block::bordered()
        .border_type(BorderType::Rounded)
        .style(theme.style())
        .border_style(theme.muted());
    let inner = border.inner(area);
    frame.render_widget(border, area);
    if area.width < 18 || area.height < 7 {
        frame.render_widget(Paragraph::new("Resize pane").style(theme.accent()), inner);
        return 1;
    }
    if let Some(prompt) = &state.prompt {
        draw_prompt(frame, inner, prompt, theme);
        return 1;
    }
    let footer = hints(state);
    let footer_height = if footer.width() > inner.width as usize && area.height >= 10 {
        2
    } else {
        1
    };
    let sections = Layout::vertical([
        Constraint::Length(1),
        Constraint::Length(1),
        Constraint::Min(1),
        Constraint::Length(footer_height),
    ])
    .split(inner);
    let count = format!("{}/{}", state.rows.len(), state.request.items.len());
    let header = Layout::horizontal([Constraint::Min(0), Constraint::Length(count.width() as u16)])
        .split(sections[0]);
    frame.render_widget(
        Paragraph::new(inline(&state.request.title)).style(theme.accent()),
        header[0],
    );
    frame.render_widget(Paragraph::new(count).style(theme.muted()), header[1]);
    if state.request.menu {
        frame.render_widget(
            Paragraph::new("Choose an action").style(theme.muted()),
            sections[1],
        );
    } else {
        let input =
            Layout::horizontal([Constraint::Length(3), Constraint::Min(0)]).split(sections[1]);
        frame.render_widget(Paragraph::new("⌕ ").style(theme.accent()), input[0]);
        frame.render_widget(
            Paragraph::new(state.input.line(
                state.request.placeholder.as_deref().unwrap_or("Filter"),
                input[1].width,
                theme,
            )),
            input[1],
        );
    }
    let body = sections[2];
    let (list, preview_area) = if state.show_preview && body.height >= 4 {
        let areas = if body.width >= 70 {
            Layout::horizontal([Constraint::Percentage(48), Constraint::Percentage(52)]).split(body)
        } else {
            Layout::vertical([Constraint::Percentage(55), Constraint::Percentage(45)]).split(body)
        };
        (areas[0], Some(areas[1]))
    } else {
        (body, None)
    };
    let capacity = usize::from(list.height.max(1));
    state.offset = state.offset.min(state.cursor);
    if state.cursor >= state.offset + capacity {
        state.offset = state.cursor + 1 - capacity;
    }
    let items: Vec<_> = state
        .rows
        .iter()
        .skip(state.offset)
        .take(capacity)
        .enumerate()
        .map(|(i, row)| {
            ListItem::new(item_line(
                state,
                row,
                i + state.offset == state.cursor,
                list.width,
                theme,
            ))
            .style(theme.style().bg(if i + state.offset == state.cursor {
                theme.surface
            } else {
                theme.base
            }))
        })
        .collect();
    if items.is_empty() {
        frame.render_widget(Paragraph::new("No matches").style(theme.muted()), list);
    } else {
        frame.render_widget(List::new(items).style(theme.style()), list);
    }
    if let Some(preview_area) = preview_area {
        let block = Block::bordered()
            .title(" Preview ")
            .border_style(theme.muted())
            .style(theme.style().bg(theme.mantle));
        let preview_inner = block.inner(preview_area);
        let width = usize::from(preview_inner.width.max(1));
        let text = clean(preview);
        let lines: usize = text
            .lines()
            .map(|line| {
                if state.preview_wrap {
                    line.width().max(1).div_ceil(width)
                } else {
                    1
                }
            })
            .sum();
        state.scroll = state.scroll.min(
            lines
                .saturating_sub(preview_inner.height as usize)
                .min(u16::MAX as usize) as u16,
        );
        let mut paragraph = Paragraph::new(text)
            .block(block)
            .style(theme.style().bg(theme.mantle))
            .scroll((state.scroll, 0));
        if state.preview_wrap {
            paragraph = paragraph.wrap(Wrap { trim: false });
        }
        frame.render_widget(paragraph, preview_area);
    }
    frame.render_widget(
        Paragraph::new(footer)
            .style(theme.muted())
            .wrap(Wrap { trim: true }),
        sections[3],
    );
    preview_area
        .map_or(list.height, |area| area.height.saturating_sub(2))
        .max(1)
}

struct PreviewJob {
    index: usize,
    task: JoinHandle<()>,
}

impl Drop for PreviewJob {
    fn drop(&mut self) {
        self.task.abort();
    }
}

pub async fn run(request: Request, dynamic_previews: bool) -> Result<Selection> {
    let theme = Theme::for_request(&request);
    let request = Arc::new(request);
    let mut state = State::new(Arc::clone(&request));
    let mut surface = Surface::open().context("Open controlling terminal")?;
    let mut events = EventStream::new();
    let (tx, mut rx) = mpsc::unbounded_channel();
    let mut cache = HashMap::<usize, String>::new();
    let mut job: Option<PreviewJob> = None;
    let mut current = None;
    loop {
        if current != state.current() {
            current = state.current();
            state.scroll = 0;
        }
        let wanted = current
            .filter(|i| state.show_preview && state.prompt.is_none() && !cache.contains_key(i));
        if job.as_ref().map(|j| j.index) != wanted {
            job = wanted.map(|index| {
                let request = Arc::clone(&request);
                let tx = tx.clone();
                PreviewJob {
                    index,
                    task: tokio::spawn(async move {
                        let text = preview::load(&request, index, dynamic_previews).await;
                        let _ = tx.send((index, text));
                    }),
                }
            });
        }
        let body = current
            .and_then(|i| cache.get(&i))
            .map(String::as_str)
            .unwrap_or("Loading preview…");
        let mut page = 1;
        surface.terminal().draw(|frame| {
            page = draw(frame, &mut state, theme, body);
        })?;
        tokio::select! {
            event = events.next() => match event {
                Some(Ok(Event::Key(key))) if key.kind != KeyEventKind::Release => {
                    let size = surface.terminal().size()?;
                    if size.width < 18 || size.height < 7 {
                        if key.code == KeyCode::Esc || key.code == KeyCode::Char('c') && key.modifiers.contains(KeyModifiers::CONTROL) {
                            return Ok(Selection::cancel(false));
                        }
                    } else if let Some(selection) = state.key(key, page) { return Ok(selection); }
                }
                Some(Ok(Event::Paste(text))) => state.paste(&text),
                Some(Ok(_)) => {}
                Some(Err(error)) => return Err(error.into()),
                None => return Ok(Selection::cancel(false)),
            },
            Some((index, text)) = rx.recv() => {
                cache.insert(index, text);
                if job.as_ref().is_some_and(|j| j.index == index) { job = None; }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn request(value: serde_json::Value) -> Arc<Request> {
        Arc::new(serde_json::from_value(value).unwrap())
    }
    fn key(code: KeyCode) -> KeyEvent {
        KeyEvent::new(code, KeyModifiers::NONE)
    }

    #[test]
    fn matching_uses_real_item_identity_and_metadata() {
        let state = State::new(request(
            serde_json::json!({"items":["other",{"id":"stable","title":"Birbase","subtitle":"payments"}],"value":"bir pay"}),
        ));
        assert_eq!(state.selected(), vec![1]);
    }

    #[test]
    fn disabled_items_and_multi_selection() {
        let mut state = State::new(request(
            serde_json::json!({"items":[{"id":"bad","disabled":true},"first","second"],"multiple":true}),
        ));
        assert_eq!(state.current(), Some(1));
        state.key(key(KeyCode::Tab), 5);
        state.key(key(KeyCode::Tab), 5);
        assert_eq!(
            state.key(key(KeyCode::Enter), 5).unwrap().indices,
            vec![1, 2]
        );
    }

    #[test]
    fn prompt_back_preserves_selected_indices() {
        let mut state = State::new(request(
            serde_json::json!({"items":["one","two"],"multiple":true,"prompt":{"title":"Query","back":true}}),
        ));
        state.key(key(KeyCode::Tab), 5);
        assert!(state.key(key(KeyCode::Enter), 5).is_none());
        assert!(state.prompt.is_some());
        state.key(key(KeyCode::Esc), 5);
        state.key(key(KeyCode::Tab), 5);
        state.key(key(KeyCode::Enter), 5);
        state.paste("search here");
        let result = state.key(key(KeyCode::Enter), 5).unwrap();
        assert_eq!(result.indices, vec![0, 1]);
        assert_eq!(result.text.as_deref(), Some("search here"));
    }

    #[test]
    fn alternate_actions_and_back() {
        let mut state = State::new(request(
            serde_json::json!({"items":["one"],"alternative":"Actions","secondary":"Edit","back":true}),
        ));
        assert_eq!(
            state
                .key(KeyEvent::new(KeyCode::Char('o'), KeyModifiers::CONTROL), 5)
                .unwrap()
                .action,
            Action::Alternative
        );
        assert_eq!(
            state
                .key(KeyEvent::new(KeyCode::Enter, KeyModifiers::ALT), 5)
                .unwrap()
                .action,
            Action::Secondary
        );
        assert_eq!(
            state.key(key(KeyCode::Esc), 5).unwrap().action,
            Action::Back
        );
    }
}
