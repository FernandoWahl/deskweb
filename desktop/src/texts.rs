//! Textos da bandeja e da janela, com as traduções de `locales/`. A chave é o texto em português.

use std::collections::HashMap;
use std::sync::LazyLock;

type Table = HashMap<String, String>;

static ENGLISH: LazyLock<Table> = LazyLock::new(|| parse(include_str!("../../locales/en.json")));
static SPANISH: LazyLock<Table> = LazyLock::new(|| parse(include_str!("../../locales/es.json")));

fn parse(json: &str) -> Table {
    serde_json::from_str(json).expect("locales/ é conferido pelos testes")
}

/// Sem tradução, fica o português.
pub fn t<'a>(language: &str, key: &'a str) -> &'a str {
    let table = match language {
        "en" => &*ENGLISH,
        "es" => &*SPANISH,
        _ => return key,
    };
    table.get(key).map_or(key, String::as_str)
}

#[cfg(test)]
mod tests {
    use super::*;
    use deskweb_core::energy::PauseReason;

    #[test]
    fn every_text_is_translated() {
        let sources = [include_str!("tray.rs"), include_str!("settings_window.rs"), include_str!("stage.rs"), include_str!("updates.rs"), include_str!("agents.rs"), include_str!("backup.rs"), include_str!("desk_menu.rs"), include_str!("engine/widgets.rs"), include_str!("gallery.rs"), include_str!("accounts.rs"), include_str!("calendars.rs"), include_str!("scenes.rs"), include_str!("engine.rs"), include_str!("widgets.rs")].concat().replace(r#"\""#, "\0");
        let sources = sources.replace("t(language,", "t(&language,").replace("t(&self.language,", "t(&language,").replace("self.add(\"", "t(&language, \"");
        let sources = sources.replace("self.failure(", "t(&language, ").replace("backups.failure(", "t(&language, ");
        let keys: Vec<&str> =
            sources.split("t(&language, \"").skip(1).filter_map(|rest| rest.split('"').next()).collect();
        assert!(keys.len() >= 6);
        let reasons = PauseReason::ALL.iter().flat_map(|r| [r.title(), r.detail()]);
        let keys = keys.iter().map(|key| key.replace('\0', "\""));
        for key in keys.chain(reasons.chain(crate::settings_window::TITLES).map(str::to_owned)) {
            assert!(ENGLISH.contains_key(key.as_str()) && SPANISH.contains_key(key.as_str()), "falta traduzir {key:?}");
        }
    }

    #[test]
    fn unknown_text_stays_in_portuguese() {
        assert_eq!(t("en", "Papel de parede"), "Wallpaper");
        assert_eq!(t("pt", "Papel de parede"), "Papel de parede");
        assert_eq!(t("en", "não existe"), "não existe");
    }
}
