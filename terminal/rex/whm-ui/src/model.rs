use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(untagged)]
pub enum Item {
    Text(String),
    Structured(ItemData),
}

#[derive(Clone, Debug, Deserialize, Serialize)]
pub struct ItemData {
    pub id: String,
    pub title: Option<String>,
    pub subtitle: Option<String>,
    pub detail: Option<String>,
    pub icon: Option<String>,
    pub preview: Option<String>,
    pub preview_dir: Option<String>,
    pub preview_block: Option<String>,
    pub key: Option<String>,
    #[serde(default)]
    pub disabled: bool,
    #[serde(default)]
    pub selected: bool,
}

impl Item {
    pub fn id(&self) -> &str {
        match self {
            Self::Text(value) => value,
            Self::Structured(data) => &data.id,
        }
    }

    pub fn title(&self) -> &str {
        self.data()
            .and_then(|d| d.title.as_deref())
            .unwrap_or(self.id())
    }

    pub fn data(&self) -> Option<&ItemData> {
        match self {
            Self::Structured(data) => Some(data),
            Self::Text(_) => None,
        }
    }

    pub fn enabled(&self) -> bool {
        !self.data().is_some_and(|d| d.disabled)
    }
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(default)]
pub struct Prompt {
    pub title: String,
    pub placeholder: String,
    pub value: Option<String>,
    pub confirm: Option<String>,
    pub context: Option<String>,
    pub back: bool,
    pub count_panes: bool,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(default)]
pub struct Request {
    pub title: String,
    pub placeholder: Option<String>,
    pub value: Option<String>,
    pub items: Vec<Item>,
    pub multiple: bool,
    pub prompt: Option<Prompt>,
    pub resume_prompt: bool,
    pub layout: Option<String>,
    pub preview: Option<String>,
    pub context: Option<String>,
    pub primary: Option<String>,
    pub alternative: Option<String>,
    pub secondary: Option<String>,
    pub menu: bool,
    pub back: bool,
    pub cursor: Option<String>,
    pub appearance: Option<String>,
    pub palettes: Option<BTreeMap<String, BTreeMap<String, String>>>,
    pub session: Option<String>,
    pub block: Option<String>,
    pub client: Option<String>,
    pub server: Option<String>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum Action {
    Accept,
    Alternative,
    Secondary,
    Back,
    Cancel,
}

impl Action {
    pub fn key(self) -> Option<&'static str> {
        match self {
            Self::Alternative => Some("ctrl-o"),
            Self::Secondary => Some("alt-enter"),
            Self::Back => Some("esc"),
            Self::Accept | Self::Cancel => None,
        }
    }
}

#[derive(Debug, Eq, PartialEq)]
pub struct Selection {
    pub indices: Vec<usize>,
    pub text: Option<String>,
    pub action: Action,
}

impl Selection {
    pub fn cancel(back: bool) -> Self {
        Self {
            indices: vec![],
            text: None,
            action: if back { Action::Back } else { Action::Cancel },
        }
    }
}
