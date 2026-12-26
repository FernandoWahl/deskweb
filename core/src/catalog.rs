//! Papéis de parede, os que vêm com o app já compilados e os da pasta da pessoa, e as opções de cada um
//! (`WallpaperLibrary.swift`).

use crate::library::{Library, base_name};
use crate::settings::{Options, PageSettings};
use crate::weather::Coordinate;
use crate::media_files;
use crate::widget_compiler::{Parts, compile_with};
use crate::widget_library::{Content, Item, Shelf};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::HashMap;
use std::sync::Arc;

#[derive(Clone, Debug, PartialEq, Deserialize)]
pub struct Wallpaper {
    pub id: String,
    pub manifest: Manifest,
    pub code: String,
    #[serde(default)]
    pub css: String,
}

#[derive(Clone, Debug, PartialEq, Deserialize)]
#[serde(from = "Value")]
pub struct Manifest {
    document: Value,
    pub name: String,
    pub capabilities: Vec<String>,
    pub options: Options,
}

impl From<Value> for Manifest {
    fn from(document: Value) -> Self {
        let capabilities = document["capabilities"].as_array().into_iter().flatten();
        Self {
            name: document["name"].as_str().unwrap_or_default().to_owned(),
            capabilities: capabilities.filter_map(Value::as_str).map(str::to_owned).collect(),
            options: document["options"].as_object().cloned().unwrap_or_default(),
            document,
        }
    }
}

impl Manifest {
    /// Inteiro, com descrição, versão e autor, para a janela de ajustes.
    pub fn document(&self) -> &Value {
        &self.document
    }
}

/// Papel de parede como a página recebe em `window.deskweb.wallpaper`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct PageWallpaper {
    pub id: String,
    pub name: String,
    pub code: String,
    pub css: String,
    pub options: Options,
}

impl Wallpaper {
    fn has(&self, capability: &str) -> bool {
        self.manifest.capabilities.iter().any(|c| c == capability)
    }

    pub fn uses_system(&self) -> bool {
        self.has("system")
    }

    /// Todas as opções do manifesto: o valor escolhido quando serve, senão o padrão.
    pub fn options(&self, chosen: Option<&Options>) -> Options {
        self.manifest
            .options
            .iter()
            .map(|(key, spec)| {
                let value = chosen.and_then(|c| c.get(key)).and_then(|v| accept(spec, v));
                (key.clone(), value.unwrap_or_else(|| spec["default"].clone()))
            })
            .collect()
    }

    pub fn for_page(&self, chosen: Option<&Options>) -> PageWallpaper {
        let mut options = self.options(chosen);
        for key in self.media_keys() {
            let files = media_files::expand(&paths(&options[key]));
            options[key] = files.iter().map(|path| media_files::address(path)).collect();
        }
        PageWallpaper {
            id: self.id.clone(),
            name: self.manifest.name.clone(),
            code: self.code.clone(),
            css: self.css.clone(),
            options,
        }
    }

    pub fn media_keys(&self) -> impl Iterator<Item = &String> {
        self.manifest.options.iter().filter(|(_, spec)| spec["type"] == "media").map(|(key, _)| key)
    }

    /// Caminhos escolhidos nas opções de fotos e vídeos: só eles podem ser lidos pela página.
    pub fn media_sources(&self, chosen: Option<&Options>) -> Vec<String> {
        let options = self.options(chosen);
        self.media_keys().flat_map(|key| paths(&options[key])).collect()
    }

    /// Para a foto da tela de bloqueio: as opções de `lockScreen` no manifesto (sem relógio, sem faixa…) por cima das
    /// escolhidas. Nada quando o papel de parede não serve para ela.
    pub fn for_lock_screen(&self, chosen: Option<&Options>) -> Option<PageWallpaper> {
        let lock_screen = self.manifest.document["lockScreen"].as_object()?;
        let mut page = self.for_page(chosen);
        for (key, value) in lock_screen.get("options").and_then(Value::as_object).into_iter().flatten() {
            if let Some(option) = page.options.get_mut(key) {
                *option = value.clone();
            }
        }
        Some(page)
    }

    /// Os Céus mostram a ISS passando.
    pub fn is_sky(&self) -> bool {
        self.manifest.document["category"] == "sky"
    }

    /// Onde buscar o tempo; nada quando o papel de parede não usa clima ou a opção está desligada.
    pub fn weather_place(&self, page: &PageSettings) -> Option<Coordinate> {
        let options = self.options(page.wallpaper_options.as_ref());
        if !self.has("weather") || options.get("weather") != Some(&Value::Bool(true)) {
            return None;
        }
        let city = options.get("city");
        let number = |key: &str| city.and_then(|c| c[key].as_f64());
        Some(Coordinate {
            latitude: number("lat").unwrap_or(page.latitude),
            longitude: number("lon").unwrap_or(page.longitude),
        })
    }
}

/// O valor salvo, dentro dos limites da opção; nada quando não é do tipo dela.
fn paths(value: &Value) -> Vec<String> {
    value.as_array().into_iter().flatten().filter_map(|path| path.as_str().map(str::to_owned)).collect()
}

fn accept(spec: &Value, value: &Value) -> Option<Value> {
    let is_choice = |v: &Value| spec["choices"].as_array().is_some_and(|c| c.iter().any(|choice| choice["value"] == *v));
    let valid = match spec["type"].as_str()? {
        "toggle" => value.is_boolean(),
        "text" | "color" => value.is_string(),
        "select" => is_choice(value),
        "city" => value["city"].is_string() && value["lat"].is_number() && value["lon"].is_number(),
        "number" | "range" => {
            let n = value.as_f64()?;
            let min = spec["min"].as_f64().unwrap_or(n);
            let max = spec["max"].as_f64().unwrap_or(n);
            return if n < min {
                Some(spec["min"].clone())
            } else if n > max {
                Some(spec["max"].clone())
            } else {
                Some(value.clone())
            };
        }
        "media" => return Some(paths(value).into()),
        "multiselect" => return Some(value.as_array()?.iter().filter(|v| is_choice(v)).cloned().collect()),
        _ => false,
    };
    valid.then(|| value.clone())
}

impl Content for Wallpaper {
    const PREFIX: &str = "";

    fn name(&self) -> &str {
        &self.manifest.name
    }
}

pub type LocalWallpaper = Item<Wallpaper>;

/// Os arquivos `.wallpaper.vue` da pessoa. `texts` troca os textos dos manifestos que citam o Mac.
pub fn shelf(library: Library, script: &'static str, texts: HashMap<String, String>) -> Shelf<Wallpaper> {
    Shelf::new(library, move |sources| {
        let adapted = |id: &str, Parts { manifest, code, css }: Parts<Value>| {
            Wallpaper { id: id.to_owned(), manifest: adapt(manifest, &texts).into(), code, css }
        };
        let outcomes = compile_with(script, "compileWallpaper", sources).into_iter();
        outcomes.map(|(file, outcome)| (file.clone(), outcome.map(|parts| adapted(base_name(&file), parts)))).collect()
    })
}

fn adapt(value: Value, texts: &HashMap<String, String>) -> Value {
    match value {
        Value::String(text) => texts.get(&text).cloned().unwrap_or(text).into(),
        Value::Array(list) => list.into_iter().map(|value| adapt(value, texts)).collect(),
        Value::Object(object) => object.into_iter().map(|(key, value)| (key, adapt(value, texts))).collect::<Options>().into(),
        other => other,
    }
}

/// Os que vêm com o app.
pub struct Catalog(Vec<Arc<Wallpaper>>);

impl Catalog {
    pub fn parse(json: &str) -> serde_json::Result<Self> {
        serde_json::from_str::<Vec<Wallpaper>>(json).map(|list| Self(list.into_iter().map(Arc::new).collect()))
    }

    pub fn iter(&self) -> impl Iterator<Item = &Arc<Wallpaper>> {
        self.0.iter()
    }

    /// Todos os que dá para usar: o arquivo da pessoa vale no lugar do que vem com o app com o mesmo id, menos com erro.
    pub fn with(&self, local: &[LocalWallpaper]) -> Vec<Arc<Wallpaper>> {
        let mut own: Vec<_> = local.iter().filter_map(|w| w.result.as_ref().ok().cloned()).collect();
        let mut take = |id: &str| own.iter().position(|w| w.id == id).map(|index| own.remove(index));
        let mut all: Vec<_> = self.0.iter().map(|w| take(&w.id).unwrap_or_else(|| w.clone())).collect();
        all.extend(own);
        all
    }

    /// O escolhido; o primeiro quando nada foi escolhido ou ele não existe mais.
    pub fn find(&self, id: Option<&str>, local: &[LocalWallpaper]) -> Option<Arc<Wallpaper>> {
        let all = self.with(local);
        all.iter().find(|w| Some(w.id.as_str()) == id).or(all.first()).cloned()
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use crate::testing::TempFolder;
    use crate::widget_compiler::tests::script;
    use serde_json::json;

    pub fn sky() -> Wallpaper {
        serde_json::from_value(json!({
            "id": "ceu-teste", "code": "return {}",
            "manifest": { "name": "Céu", "capabilities": ["location", "weather", "system"], "options": {
                "clock": { "type": "toggle", "default": true },
                "weather": { "type": "toggle", "default": false },
                "height": { "type": "range", "default": 90, "min": 20, "max": 240 },
                "stars": { "type": "select", "default": "never", "choices": [{ "value": "never" }, { "value": "always" }] },
                "groups": { "type": "multiselect", "default": ["cpu"], "choices": [{ "value": "cpu" }, { "value": "disk" }] },
                "city": { "type": "city", "default": { "city": "São Paulo", "lat": -23.55, "lon": -46.63 } }
            } }
        }))
        .unwrap()
    }

    fn chosen(value: Value) -> Options {
        value.as_object().unwrap().clone()
    }

    #[test]
    fn unset_options_use_the_default() {
        let options = sky().options(None);
        assert_eq!(options.len(), 6);
        assert_eq!(options["clock"], true);
        assert_eq!(options["height"], 90);
    }

    #[test]
    fn lock_screen_options_win_over_the_chosen_ones() {
        assert!(sky().for_lock_screen(None).is_none());
        let mut lockable = sky();
        lockable.manifest.document["lockScreen"] = json!({ "options": { "clock": false, "unknown": 1 } });
        let page = lockable.for_lock_screen(Some(&chosen(json!({ "clock": true, "height": 50 })))).unwrap();
        assert_eq!((&page.options["clock"], &page.options["height"]), (&json!(false), &json!(50)));
        assert!(!page.options.contains_key("unknown"));
    }

    #[test]
    fn invalid_choices_are_fixed_or_dropped() {
        let options = sky().options(Some(&chosen(json!({
            "clock": "sim", "height": 999, "stars": "xx", "groups": ["disk", "xx"], "city": { "city": "X" }, "old": 1
        }))));
        assert_eq!(options["clock"], true);
        assert_eq!(options["height"], 240);
        assert_eq!(options["stars"], "never");
        assert_eq!(options["groups"], json!(["disk"]));
        assert_eq!(options["city"]["city"], "São Paulo");
        assert!(!options.contains_key("old"));
    }

    #[test]
    fn weather_follows_the_city_of_the_wallpaper() {
        let mut page = PageSettings::default();
        assert_eq!(sky().weather_place(&page), None, "desligado de fábrica");
        page.wallpaper_options =
            Some(chosen(json!({ "weather": true, "city": { "city": "Recife", "lat": -8.05, "lon": -34.9 } })));
        assert_eq!(sky().weather_place(&page), Some(Coordinate { latitude: -8.05, longitude: -34.9 }));
        let mut clock = sky();
        clock.manifest.capabilities.clear();
        assert_eq!(clock.weather_place(&page), None);
    }

    #[test]
    fn unknown_wallpaper_falls_back_to_the_first() {
        let catalog = Catalog(vec![sky().into()]);
        assert_eq!(catalog.find(Some("xx"), &[]).unwrap().id, "ceu-teste");
        assert!(Catalog(vec![]).find(None, &[]).is_none());
    }

    #[test]
    fn files_of_the_person_come_first() {
        let folder = TempFolder::new();
        let texts = HashMap::from([("Mostrar dados do Mac".to_owned(), "Mostrar dados do computador".to_owned())]);
        let shelf = shelf(Library::wallpapers(folder.path()), script().leak(), texts);
        let source = |name: &str| {
            let option = r#""options": { "dados": { "type": "toggle", "label": "Mostrar dados do Mac", "default": true } }"#;
            format!(r#"<wallpaper>{{ "name": "{name}", "category": "ambient", {option} }}</wallpaper><template><p>oi</p></template>"#)
        };
        shelf.write("ceu-teste.wallpaper.vue", source("Meu céu").as_bytes()).unwrap();
        shelf.write("outro.wallpaper.vue", source("Outro").as_bytes()).unwrap();
        assert!(shelf.write("ruim.wallpaper.vue", b"nada").unwrap().result.is_err());
        let catalog = Catalog(vec![sky().into()]);
        let found = catalog.find(Some("ceu-teste"), &shelf.items()).unwrap();
        assert_eq!((found.name(), &found.manifest.options["dados"]["label"]), ("Meu céu", &json!("Mostrar dados do computador")));
        assert_eq!(catalog.with(&shelf.items()).iter().map(|w| w.id.as_str()).collect::<Vec<_>>(), ["ceu-teste", "outro"]);
        assert_eq!(catalog.find(Some("ruim"), &shelf.items()).unwrap().id, "ceu-teste");
        assert_eq!(catalog.find(Some("ceu-teste"), &[]).unwrap().name(), "Céu");
    }
}
