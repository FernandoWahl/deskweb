//! Idioma e formatos. Mesmas regras de `Formats.swift`: os dois lados leem `contract/cases/format.json`.

use serde::{Deserialize, Serialize};
use serde_json::Value;

/// Idiomas do app e a região de cada um: o português do código e os arquivos de `locales/`.
const LANGUAGES: [(&str, &str); 3] = [("pt", "BR"), ("en", "US"), ("es", "ES")];
const SYSTEM: &str = "system";

/// Escolhas da pessoa, gravadas em `page.formats`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct FormatSettings {
    /// "system" ou o código de um idioma.
    pub language: String,
    /// Código ISO ("BR"); nada = automática.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub region: Option<String>,
    /// auto, short, medium, long ou iso
    pub date: String,
    /// system, h24 ou h12
    pub hour: String,
    /// celsius ou fahrenheit
    pub temperature: String,
    /// 1 = domingo, 2 = segunda; nada = o da região.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub first_weekday: Option<u8>,
}

impl Default for FormatSettings {
    fn default() -> Self {
        Self::from_value(&Value::Null)
    }
}

impl FormatSettings {
    /// O que falta ou não vale fica com o padrão.
    pub fn from_value(value: &Value) -> Self {
        let text = |key: &str| value[key].as_str();
        let one_of = |key: &str, options: &[&str]| {
            text(key).filter(|v| options.contains(v)).unwrap_or(options[0]).to_owned()
        };
        let language = text("language").filter(|l| LANGUAGES.iter().any(|(code, _)| code == l));
        Self {
            language: language.unwrap_or(SYSTEM).to_owned(),
            region: text("region").filter(|r| r.chars().count() == 2).map(str::to_uppercase),
            date: one_of("date", &["auto", "short", "medium", "long", "iso"]),
            hour: one_of("hour", &[SYSTEM, "h24", "h12"]),
            temperature: one_of("temperature", &["celsius", "fahrenheit"]),
            first_weekday: value["firstWeekday"].as_u64().filter(|d| (1..=7).contains(d)).map(|d| d as u8),
        }
    }

    pub fn resolve(&self, system: &SystemFormat) -> ResolvedFormat {
        let follows_system = self.language == SYSTEM;
        let language = if follows_system { closest(&system.languages) } else { &self.language };
        let own_region = LANGUAGES.iter().find(|(code, _)| *code == language).map_or("US", |(_, region)| region);
        let system_region = system.region.as_deref().filter(|_| follows_system);
        let region = self.region.as_deref().or(system_region).unwrap_or(own_region);
        let uses_24_hour = match self.hour.as_str() {
            "h24" => true,
            "h12" => false,
            _ => system.uses_24_hour,
        };
        ResolvedFormat {
            locale: format!("{language}-{region}"),
            language: language.to_owned(),
            hour_cycle: if uses_24_hour { "h23" } else { "h12" }.into(),
            temperature_unit: self.temperature.clone(),
            wind_unit: if self.temperature == "fahrenheit" { "mph" } else { "kmh" }.into(),
            date_style: self.date.clone(),
            first_weekday: self.first_weekday.unwrap_or_else(|| first_weekday(region)),
        }
    }
}

/// O idioma do app mais próximo da lista de preferidos do sistema; inglês se nenhum.
fn closest(preferred: &[String]) -> &'static str {
    preferred
        .iter()
        .find_map(|tag| {
            let base = tag.split('-').next().unwrap_or(tag);
            LANGUAGES.iter().map(|(code, _)| *code).find(|code| base.eq_ignore_ascii_case(code))
        })
        .unwrap_or("en")
}

/// Primeiro dia da semana por região (CLDR, o mesmo dado que o macOS usa).
fn first_weekday(region: &str) -> u8 {
    const SUNDAY: &str = "AG AS BD BR BS BT BW BZ CA CO DM DO ET GT GU HK HN ID IL IN JM JP KE KH KR LA MH MM MO MT MX \
                          MZ NI NP PA PE PH PK PR PT PY SA SG SV TH TT TW UM US VE VI WS YE ZA ZW";
    const SATURDAY: &str = "AF BH DJ DZ EG IQ IR JO KW LY OM QA SD SY";
    let has = |list: &str| list.split_whitespace().any(|r| r == region);
    if has(SUNDAY) {
        1
    } else if has(SATURDAY) {
        7
    } else {
        2
    }
}

/// Preferências do sistema, usadas quando a escolha é "igual ao sistema".
#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
pub struct SystemFormat {
    /// Do preferido para o menos ("pt-BR", "en-US").
    pub languages: Vec<String>,
    pub region: Option<String>,
    #[serde(rename = "uses24Hour")]
    pub uses_24_hour: bool,
}

/// O que as páginas recebem em `format`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ResolvedFormat {
    pub locale: String,
    pub language: String,
    pub hour_cycle: String,
    pub temperature_unit: String,
    pub wind_unit: String,
    pub date_style: String,
    pub first_weekday: u8,
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::{cases, root};

    #[test]
    fn matches_the_cases_shared_with_swift() {
        for case in cases("format") {
            let system: SystemFormat = serde_json::from_value(case["system"].clone()).unwrap();
            let resolved = FormatSettings::from_value(&case["settings"]).resolve(&system);
            assert_eq!(serde_json::to_value(resolved).unwrap(), case["expected"], "{}", case["name"]);
        }
    }

    #[test]
    fn knows_every_language_in_locales() {
        let mut found = vec![("pt".to_owned(), "BR".to_owned())];
        for entry in std::fs::read_dir(root().join("locales")).unwrap() {
            let path = entry.unwrap().path();
            if path.extension().is_some_and(|e| e == "json") {
                let texts: Value = serde_json::from_slice(&std::fs::read(&path).unwrap()).unwrap();
                let code = path.file_stem().unwrap().to_string_lossy().into_owned();
                found.push((code, texts["@region"].as_str().unwrap().to_owned()));
            }
        }
        found.sort();
        let mut known = LANGUAGES.map(|(code, region)| (code.to_owned(), region.to_owned()));
        known.sort();
        assert_eq!(found, known);
    }

    #[test]
    fn choices_survive_saving() {
        let saved = serde_json::json!({ "language": "es", "region": "MX", "date": "long", "hour": "h12",
            "temperature": "fahrenheit", "firstWeekday": 2 });
        assert_eq!(serde_json::to_value(FormatSettings::from_value(&saved)).unwrap(), saved);
    }
}
