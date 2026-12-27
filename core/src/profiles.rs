//! Perfis: cada um guarda a página padrão, os widgets e as URLs de cada tela (Profiles.swift). Idioma, energia e
//! monitoramento valem para todos.

use crate::lock_screen::LockScreenSettings;
use crate::settings::{PageSettings, clean_text, read, texts};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;

const SYMBOLS: [&str; 8] = ["star", "briefcase", "house", "moon", "book", "gamecontroller", "airplane", "heart"];
const COLORS: [&str; 8] = ["blue", "green", "orange", "red", "purple", "pink", "teal", "gray"];

/// O que um perfil faz enquanto houver um evento "ocupado" na agenda.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum MeetingAction {
    #[default]
    None,
    /// Sem eventos raros nem raios, vento brando.
    Calm,
    /// Troca para outro perfil e volta quando a reunião acaba.
    SwitchProfile,
    Pause,
}

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MeetingSettings {
    pub action: MeetingAction,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub target_profile: Option<String>,
    /// Nomes dos calendários que contam; vazio = todos.
    pub calendars: Vec<String>,
}

impl MeetingSettings {
    pub fn from_value(value: &Value) -> Self {
        Self {
            action: read(value, "action").unwrap_or_default(),
            target_profile: read(value, "targetProfile"),
            calendars: read(value, "calendars").unwrap_or_default(),
        }
    }
}

/// O que uma tela mostra num perfil.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum ContentKind {
    /// O papel de parede do perfil.
    Wallpaper,
    /// Fotos e vídeos só desta tela.
    Media,
    Site,
    /// O DeskWeb não aparece: fica o papel de parede do sistema.
    None,
}

/// A escolha da pessoa para uma tela. Os arquivos ficam guardados ao trocar de tipo.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct ScreenContent {
    pub kind: ContentKind,
    pub media: Vec<String>,
}

pub type Contents = BTreeMap<String, ScreenContent>;

/// Um tipo que esta versão não conhece mostra o papel de parede, sem levar as outras telas.
pub(crate) fn contents(value: &Value) -> Contents {
    let entries = value.as_object().into_iter().flatten();
    let content = |v: &Value| ScreenContent {
        kind: read(v, "kind").unwrap_or(ContentKind::Wallpaper),
        media: read(v, "media").unwrap_or_default(),
    };
    entries.map(|(id, v)| (id.clone(), content(v))).collect()
}

/// URL que a tela mostra: a própria, senão a padrão. Nada com papel de parede, fotos ou "nada".
pub(crate) fn shown_url<'a>(
    contents: &Contents,
    urls: &'a BTreeMap<String, String>,
    default: Option<&'a String>,
    screen: &str,
) -> Option<&'a str> {
    let site = contents.get(screen).is_none_or(|c| c.kind == ContentKind::Site);
    urls.get(screen).or(default).filter(|_| site).map(String::as_str)
}

#[derive(Clone, Debug, PartialEq)]
pub struct Profile {
    pub id: String,
    pub name: String,
    pub symbol: String,
    pub color: String,
    pub default_url: Option<String>,
    /// URL própria, pelo id da tela.
    pub urls: BTreeMap<String, String>,
    /// O que cada tela mostra. Sem escolha: a URL dela, senão a padrão, senão o papel de parede.
    pub contents: Contents,
    pub page: PageSettings,
    pub lock_screen: LockScreenSettings,
    /// Widgets de cada tela, pelo id dela.
    pub widgets: Map<String, Value>,
    pub meeting: MeetingSettings,
}

impl Profile {
    /// Existe sempre e não pode ser apagado.
    pub const DEFAULT_ID: &str = "default";

    /// Em branco: página padrão, sem widgets e sem URLs.
    pub fn blank(id: &str, name: &str) -> Self {
        Self::from_value(&json!({ "id": id, "name": name, "color": "gray" })).expect("tem id")
    }

    pub fn is_default(&self) -> bool {
        self.id == Self::DEFAULT_ID
    }

    /// Só o id é obrigatório; o que faltar ou não valer fica com o padrão.
    pub fn from_value(value: &Value) -> Option<Self> {
        Some(Self {
            id: clean_text(value["id"].as_str())?,
            name: read(value, "name").unwrap_or_default(),
            symbol: known(&value["symbol"], &SYMBOLS).unwrap_or(SYMBOLS[0]).to_owned(),
            color: known(&value["color"], &COLORS).unwrap_or(COLORS[0]).to_owned(),
            default_url: clean_text(value["defaultURL"].as_str()),
            urls: texts(&value["urls"]),
            contents: contents(&value["contents"]),
            page: PageSettings::from_value(&value["page"]),
            lock_screen: LockScreenSettings::from_value(&value["page"]["lockScreen"]),
            widgets: read(value, "widgets").unwrap_or_default(),
            meeting: MeetingSettings::from_value(&value["meeting"]),
        })
    }

    pub fn to_value(&self) -> serde_json::Result<Value> {
        let mut page = serde_json::to_value(&self.page)?;
        page["lockScreen"] = serde_json::to_value(&self.lock_screen)?;
        let mut value = json!({
            "id": self.id, "name": self.name, "symbol": self.symbol, "color": self.color, "urls": self.urls,
            "contents": self.contents, "page": page, "widgets": self.widgets, "meeting": self.meeting,
        });
        if let Some(url) = &self.default_url {
            value["defaultURL"] = url.as_str().into();
        }
        Ok(value)
    }

    /// Muda o nome, o ícone ou a cor; o que não valer é ignorado.
    pub fn restyle(&mut self, name: Option<&str>, symbol: Option<&str>, color: Option<&str>) {
        let keep = |field: &mut String, new: Option<&str>, options: &[&str]| {
            if let Some(new) = new.filter(|n| options.contains(n)) {
                *field = new.to_owned();
            }
        };
        keep(&mut self.symbol, symbol, &SYMBOLS);
        keep(&mut self.color, color, &COLORS);
        if let Some(name) = clean_text(name) {
            self.name = name;
        }
    }
}

fn known<'a>(value: &Value, options: &[&'a str]) -> Option<&'a str> {
    options.iter().find(|o| value.as_str() == Some(o)).copied()
}

pub fn new_id() -> String {
    let mut bytes = [0u8; 16];
    getrandom::fill(&mut bytes).expect("o sistema não deu números aleatórios");
    format!("{:032x}", u128::from_ne_bytes(bytes))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_what_it_can_and_keeps_the_mac_format() {
        let saved = json!({
            "id": "trabalho", "name": "Trabalho", "symbol": "briefcase", "color": "xx", "defaultURL": "a.com",
            "urls": { "tela": "b.com", "outra": " " }, "page": { "city": "Recife", "lockScreen": { "enabled": true } },
            "widgets": { "tela": { "widgets": [] } }, "meeting": { "action": "switchProfile", "targetProfile": "default" }
        });
        let profile = Profile::from_value(&saved).unwrap();
        assert_eq!((profile.symbol.as_str(), profile.color.as_str(), profile.page.city.as_str()), ("briefcase", "blue", "Recife"));
        assert_eq!(profile.urls.len(), 1);
        assert!(profile.lock_screen.enabled);
        assert_eq!(profile.meeting.action, MeetingAction::SwitchProfile);
        let value = profile.to_value().unwrap();
        assert_eq!(value["widgets"], saved["widgets"]);
        assert_eq!(Profile::from_value(&value).unwrap(), profile);
        assert_eq!(Profile::from_value(&json!({ "name": "sem id" })), None);
    }

    #[test]
    fn restyle_ignores_what_does_not_exist() {
        let mut profile = Profile::blank("a", "A");
        profile.restyle(Some("  "), Some("foguete"), Some("red"));
        assert_eq!((profile.name.as_str(), profile.symbol.as_str(), profile.color.as_str()), ("A", "star", "red"));
        assert_ne!(new_id(), new_id());
    }
}
