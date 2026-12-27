//! `window.deskweb.profiles`: o que os widgets de perfil mostram, e o que eles podem pedir (ProfileFeed.swift).

use crate::profile_automation::{Plan, Reason, Step, Switch};
use crate::profiles::{ContentKind, Profile, shown_url};
use crate::settings::Settings;
use serde::Serialize;
use serde_json::Value;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Item {
    pub id: String,
    pub name: String,
    pub symbol: String,
    pub color: String,
    /// Widgets do perfil nesta tela; ausente quando ele não mostra widgets nela (site ou nada).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub widgets: Option<Vec<String>>,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ProfileFeed {
    pub list: Vec<Item>,
    /// O que vale nesta tela e o ativo, que as telas sem perfil fixo seguem.
    pub current: String,
    pub active: String,
    /// Perfil fixo: "screen". A mesa com perfil próprio só existe no Mac.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fixed: Option<&'static str>,
    pub desks: bool,
    pub automatic: bool,
    /// A escolha da pessoa está valendo por cima das regras, e até quando.
    pub chosen: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub chosen_until: Option<f64>,
    pub reason: Reason,
    /// Da mais antiga para a mais nova.
    pub history: Vec<Switch>,
    pub next: Vec<Step>,
    pub day: Vec<Step>,
}

impl ProfileFeed {
    pub fn new(settings: &Settings, screen: &str, chosen: bool, reason: &Reason, history: &[Switch], plan: &Plan) -> Self {
        let item = |profile: Profile| {
            let nothing = profile.contents.get(screen).is_some_and(|c| c.kind == ContentKind::None);
            let site = shown_url(&profile.contents, &profile.urls, profile.default_url.as_ref(), screen).is_some();
            let names = || settings.screen_widgets(&profile.id, screen).widgets.into_iter().map(|w| w.widget).collect();
            Item { widgets: (!nothing && !site).then(names), id: profile.id, name: profile.name, symbol: profile.symbol, color: profile.color }
        };
        Self {
            list: settings.profiles().into_iter().map(item).collect(),
            current: settings.profile_on(screen).to_owned(),
            active: settings.active_profile().to_owned(),
            fixed: settings.fixed_profile(screen).map(|_| "screen"),
            desks: false,
            automatic: settings.schedule.enabled,
            chosen,
            chosen_until: plan.chosen_until,
            reason: reason.clone(),
            history: history.to_vec(),
            next: plan.next.clone(),
            day: plan.day.clone(),
        }
    }
}

/// O que um widget pode pedir sobre perfis (`deskweb.profile`). Nada aqui apaga ou edita um perfil.
#[derive(Debug, PartialEq, Eq)]
pub enum Command {
    /// `everywhere` vale para as telas todas; senão, só para a de quem pediu. `widget` vai para o perfil de destino antes
    /// da troca, para a pessoa ter como voltar.
    Activate { id: String, everywhere: bool, widget: Option<String> },
    /// Volta a seguir as regras.
    Resume,
    /// Solta o perfil fixo da tela.
    Follow,
    Settings,
}

impl Command {
    pub fn parse(body: &Value) -> Option<Self> {
        let text = |key: &str| body[key].as_str().filter(|text| (1..=200).contains(&text.len())).map(str::to_owned);
        Some(match body["action"].as_str()? {
            "switch" => {
                let everywhere = match body["where"].as_str() {
                    None | Some("all") => true,
                    Some("screen") => false,
                    _ => return None,
                };
                Self::Activate { id: text("id")?, everywhere, widget: text("widget") }
            }
            "resume" => Self::Resume,
            "follow" => Self::Follow,
            "settings" => Self::Settings,
            _ => return None,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{json, to_value};

    #[test]
    fn tells_what_each_profile_shows_on_the_screen() {
        let mut settings = Settings::default();
        let work = settings.create_profile("Trabalho", "briefcase", "blue", None);
        settings.edit_profile(&work, |p| _ = p.widgets.insert("tela".into(), json!({ "widgets": [{ "id": "1", "widget": "perfil", "x": 0, "y": 0, "w": 2, "h": 2 }] })));
        let site = settings.create_profile("Site", "star", "red", None);
        settings.edit_profile(&site, |p| p.default_url = Some("https://a.com".into()));
        settings.pages.profiles.insert("tela".into(), work.clone());

        let feed = to_value(ProfileFeed::new(&settings, "tela", true, &Reason::Manual, &[], &Plan::default())).unwrap();
        assert_eq!(feed["list"][1]["widgets"], json!(["perfil"]));
        assert_eq!(feed["list"][2].get("widgets"), None);
        assert_eq!((&feed["current"], &feed["active"], &feed["fixed"]), (&json!(work), &json!("default"), &json!("screen")));
        assert_eq!(feed["reason"], json!({ "kind": "manual" }));
    }

    #[test]
    fn reads_only_known_commands() {
        let switch = |place: &str| Command::parse(&json!({ "action": "switch", "id": "p1", "where": place, "widget": "" }));
        assert_eq!(switch("screen"), Some(Command::Activate { id: "p1".into(), everywhere: false, widget: None }));
        assert_eq!(switch("desk"), None); // só no Mac
        assert_eq!(Command::parse(&json!({ "action": "resume", "id": "" })), Some(Command::Resume));
        assert_eq!(Command::parse(&json!({ "action": "switch", "id": "" })), None);
        assert_eq!(Command::parse(&json!({ "action": "delete", "id": "p1" })), None);
    }
}
