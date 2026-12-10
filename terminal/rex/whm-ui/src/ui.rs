use std::{
    fs::{File, OpenOptions},
    io,
    process::Command,
};

use crossterm::{
    cursor::{Hide, Show},
    event::{DisableBracketedPaste, EnableBracketedPaste, KeyCode, KeyEvent, KeyModifiers},
    execute,
    terminal::{self, EnterAlternateScreen, LeaveAlternateScreen},
};
use ratatui::{
    Terminal,
    backend::CrosstermBackend,
    style::{Color, Modifier, Style},
    text::{Line, Span},
};
use unicode_width::{UnicodeWidthChar, UnicodeWidthStr};

use crate::model::Request;

pub struct Surface {
    terminal: Terminal<CrosstermBackend<File>>,
}

impl Surface {
    pub fn open() -> io::Result<Self> {
        let mut tty = OpenOptions::new().read(true).write(true).open("/dev/tty")?;
        let backend = tty.try_clone()?;
        terminal::enable_raw_mode()?;
        if let Err(error) = execute!(tty, EnterAlternateScreen, EnableBracketedPaste, Hide) {
            let _ = execute!(tty, DisableBracketedPaste, LeaveAlternateScreen, Show);
            let _ = terminal::disable_raw_mode();
            return Err(error);
        }
        match Terminal::new(CrosstermBackend::new(backend)) {
            Ok(terminal) => Ok(Self { terminal }),
            Err(error) => {
                let _ = execute!(tty, DisableBracketedPaste, LeaveAlternateScreen, Show);
                let _ = terminal::disable_raw_mode();
                Err(error)
            }
        }
    }

    pub fn terminal(&mut self) -> &mut Terminal<CrosstermBackend<File>> {
        &mut self.terminal
    }
}

impl Drop for Surface {
    fn drop(&mut self) {
        let _ = execute!(
            self.terminal.backend_mut(),
            DisableBracketedPaste,
            LeaveAlternateScreen,
            Show
        );
        let _ = terminal::disable_raw_mode();
    }
}

#[derive(Clone, Copy)]
pub struct Theme {
    pub base: Color,
    pub mantle: Color,
    pub surface: Color,
    pub text: Color,
    pub muted: Color,
    pub accent: Color,
    pub danger: Color,
}

impl Theme {
    pub fn for_request(request: &Request) -> Self {
        let appearance = request
            .appearance
            .clone()
            .or_else(|| std::env::var("WHM_APPEARANCE").ok())
            .unwrap_or_else(|| "auto".into());
        let light = if appearance.eq_ignore_ascii_case("auto") {
            if cfg!(target_os = "macos") {
                Command::new("/usr/bin/defaults")
                    .args(["read", "-g", "AppleInterfaceStyle"])
                    .output()
                    .map(|r| {
                        !r.status.success()
                            || !String::from_utf8_lossy(&r.stdout).starts_with("Dark")
                    })
                    .unwrap_or(false)
            } else {
                Command::new("gsettings")
                    .args(["get", "org.gnome.desktop.interface", "color-scheme"])
                    .output()
                    .map(|r| String::from_utf8_lossy(&r.stdout).contains("light"))
                    .unwrap_or(false)
            }
        } else {
            appearance.to_lowercase().starts_with("light")
        };
        let roles = if light {
            [
                "#eff1f5", "#e6e9ef", "#ccd0da", "#4c4f69", "#6c6f85", "#8839ef", "#d20f39",
            ]
        } else {
            [
                "#1e1e2e", "#181825", "#313244", "#cdd6f4", "#a6adc8", "#cba6f7", "#f38ba8",
            ]
        };
        let palette = request
            .palettes
            .as_ref()
            .and_then(|p| p.get(if light { "latte" } else { "mocha" }));
        let color = |key: &str, fallback: &str| {
            palette
                .and_then(|p| p.get(key))
                .and_then(|v| parse_color(v))
                .unwrap_or_else(|| parse_color(fallback).expect("valid built-in palette"))
        };
        Self {
            base: color("base", roles[0]),
            mantle: color("mantle", roles[1]),
            surface: color("surface0", roles[2]),
            text: color("text", roles[3]),
            muted: color("subtext0", roles[4]),
            accent: color("mauve", roles[5]),
            danger: color("red", roles[6]),
        }
    }

    pub fn style(self) -> Style {
        Style::default().fg(self.text).bg(self.base)
    }

    pub fn muted(self) -> Style {
        self.style().fg(self.muted)
    }

    pub fn accent(self) -> Style {
        self.style().fg(self.accent).add_modifier(Modifier::BOLD)
    }
}

fn parse_color(text: &str) -> Option<Color> {
    let rgb = u32::from_str_radix(text.strip_prefix('#')?, 16).ok()?;
    (text.len() == 7).then_some(Color::Rgb((rgb >> 16) as u8, (rgb >> 8) as u8, rgb as u8))
}

// Strip terminal controls, including CSI and OSC, before drawing untrusted output.
pub fn clean(text: &str) -> String {
    let mut chars = text.chars().peekable();
    let mut result = String::new();
    while let Some(ch) = chars.next() {
        if ch == '\x1b' {
            match chars.next() {
                Some('[') => {
                    for c in chars.by_ref() {
                        if ('@'..='~').contains(&c) {
                            break;
                        }
                    }
                }
                Some(']') => {
                    while let Some(c) = chars.next() {
                        if c == '\x07' || (c == '\x1b' && chars.next_if_eq(&'\\').is_some()) {
                            break;
                        }
                    }
                }
                _ => {}
            }
        } else if !ch.is_control() || ch == '\n' || ch == '\t' {
            result.push(ch);
        }
    }
    result
}

pub fn inline(text: &str) -> String {
    clean(text).split_whitespace().collect::<Vec<_>>().join(" ")
}

pub fn clip(text: &str, width: usize) -> String {
    let mut used = 0;
    text.chars()
        .take_while(|c| {
            used += c.width().unwrap_or(0);
            used <= width
        })
        .collect()
}

#[derive(Clone, Default, Debug)]
pub struct TextInput {
    chars: Vec<char>,
    cursor: usize,
}

impl TextInput {
    pub fn new(value: &str) -> Self {
        let chars: Vec<_> = clean(value)
            .chars()
            .map(|c| if c == '\n' || c == '\t' { ' ' } else { c })
            .collect();
        let cursor = chars.len();
        Self { chars, cursor }
    }

    pub fn value(&self) -> String {
        self.chars.iter().collect()
    }

    pub fn paste(&mut self, value: &str) -> bool {
        let chars: Vec<_> = clean(value)
            .chars()
            .map(|c| if c == '\n' || c == '\t' { ' ' } else { c })
            .collect();
        if chars.is_empty() {
            return false;
        }
        let len = chars.len();
        self.chars.splice(self.cursor..self.cursor, chars);
        self.cursor += len;
        true
    }

    pub fn edit(&mut self, key: KeyEvent) -> bool {
        match (key.code, key.modifiers) {
            (KeyCode::Char('w'), KeyModifiers::CONTROL) => {
                let end = self.cursor;
                while self.cursor > 0 && self.chars[self.cursor - 1].is_whitespace() {
                    self.cursor -= 1;
                }
                while self.cursor > 0 && !self.chars[self.cursor - 1].is_whitespace() {
                    self.cursor -= 1;
                }
                self.chars.drain(self.cursor..end);
                end != self.cursor
            }
            (KeyCode::Backspace, _) if self.cursor > 0 => {
                self.cursor -= 1;
                self.chars.remove(self.cursor);
                true
            }
            (KeyCode::Delete, _) if self.cursor < self.chars.len() => {
                self.chars.remove(self.cursor);
                true
            }
            (KeyCode::Left, _) => {
                self.cursor = self.cursor.saturating_sub(1);
                false
            }
            (KeyCode::Right, _) => {
                self.cursor = (self.cursor + 1).min(self.chars.len());
                false
            }
            (KeyCode::Home, _) => {
                self.cursor = 0;
                false
            }
            (KeyCode::End, _) => {
                self.cursor = self.chars.len();
                false
            }
            (KeyCode::Char(ch), mods)
                if !mods.intersects(
                    KeyModifiers::CONTROL | KeyModifiers::ALT | KeyModifiers::SUPER,
                ) && !ch.is_control() =>
            {
                self.chars.insert(self.cursor, ch);
                self.cursor += 1;
                true
            }
            _ => false,
        }
    }

    pub fn line(&self, placeholder: &str, width: u16, theme: Theme) -> Line<'static> {
        let available = width.saturating_sub(1) as usize;
        if self.chars.is_empty() {
            return Line::from(vec![
                Span::styled(" ", theme.style().bg(theme.surface)),
                Span::styled(clip(placeholder, available), theme.muted()),
            ]);
        }
        let mut start = 0;
        let mut prefix: String = self.chars[..self.cursor].iter().collect();
        while prefix.width() > available && start < self.cursor {
            start += 1;
            prefix = self.chars[start..self.cursor].iter().collect();
        }
        let current = self.chars.get(self.cursor).copied().unwrap_or(' ');
        let rest: String = self.chars.iter().skip(self.cursor + 1).collect();
        let remaining =
            (width as usize).saturating_sub(prefix.width() + current.width().unwrap_or(1));
        Line::from(vec![
            Span::styled(prefix, theme.style()),
            Span::styled(current.to_string(), theme.style().bg(theme.surface)),
            Span::styled(clip(&rest, remaining), theme.style()),
        ])
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn clips_wide_text_and_removes_controls() {
        assert_eq!(clip("中文x", 4), "中文");
        assert_eq!(clean("\x1b[31mabc\x1b[0m\x00\x1b]52;secret\x07"), "abc");
    }
    #[test]
    fn text_editing() {
        let mut input = TextInput::new("hello world");
        assert!(input.edit(KeyEvent::new(KeyCode::Char('w'), KeyModifiers::CONTROL)));
        assert_eq!(input.value(), "hello ");
        assert!(input.paste("a\nb"));
        assert_eq!(input.value(), "hello a b");
    }
}
