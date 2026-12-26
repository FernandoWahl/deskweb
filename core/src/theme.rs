//! Um tema: papel de parede, widgets e posições num arquivo `.deskwebtheme` (Theme.swift). Nunca leva contas, chaves,
//! textos, cidade, URLs nem caminhos deste computador.

use crate::backup::is_safe;
use crate::catalog::Wallpaper;
use crate::library::slug;
use crate::media_files;
use crate::profiles::{MeetingSettings, Profile, new_id};
use crate::settings::write_atomically;
use crate::widget_compiler::Manifest;
use crate::widget_library::PREFIX;
use crate::widgets::ScreenWidgets;
use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

pub const EXTENSION: &str = "deskwebtheme";
/// Soma das fotos e dos vídeos que cabem num arquivo.
pub const MEDIA_LIMIT: u64 = 100 << 20;
const FILE_LIMIT: u64 = 200 << 20;
const WIDGET_LIMIT: usize = 60;
const NAME_LIMIT: usize = 60;
const FORMAT: &str = "deskweb-theme";
const VERSION: i64 = 1;

type Options = Map<String, Value>;

#[derive(Debug, PartialEq, Eq)]
pub enum Failure {
    NotATheme,
    Newer,
    TooBig,
    File(String),
}

impl From<io::Error> for Failure {
    fn from(error: io::Error) -> Self {
        Self::File(error.to_string())
    }
}

/// Foto ou vídeo dentro do arquivo. O nome é nosso: o original pode dizer algo de quem fez.
#[derive(Clone, Debug, PartialEq)]
pub struct Media {
    pub name: String,
    pub data: Vec<u8>,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Theme {
    pub name: String,
    pub author: String,
    pub symbol: String,
    pub color: String,
    /// Papel de parede e as opções dele.
    pub wallpaper: Option<(String, Options)>,
    /// A mesma disposição em todas as telas; cada uma ajusta à própria grade.
    pub layout: ScreenWidgets,
    /// Código dos widgets e papéis de parede que não são da Galeria, pelo nome do arquivo.
    pub widget_files: BTreeMap<String, String>,
    pub wallpaper_files: BTreeMap<String, String>,
    pub media: Vec<Media>,
}

fn text(value: &Value) -> String {
    value.as_str().unwrap_or_default().trim().chars().take(NAME_LIMIT).collect()
}

fn files(value: &Value, extension: &str) -> BTreeMap<String, String> {
    let all = value.as_object().into_iter().flatten();
    let safe = all.filter(|(name, _)| is_safe(name, extension) && !name.contains(".."));
    safe.filter_map(|(name, source)| Some((name.clone(), source.as_str()?.to_owned()))).collect()
}

impl Theme {
    pub fn read(path: &Path) -> Result<Self, Failure> {
        if fs::metadata(path)?.len() > FILE_LIMIT {
            return Err(Failure::TooBig);
        }
        Self::parse(&fs::read(path)?)
    }

    pub fn parse(data: &[u8]) -> Result<Self, Failure> {
        let value: Value = serde_json::from_slice(data).map_err(|_| Failure::NotATheme)?;
        if value["format"] != FORMAT || !value["layout"].is_object() {
            return Err(Failure::NotATheme);
        }
        if value["version"].as_i64().ok_or(Failure::NotATheme)? > VERSION {
            return Err(Failure::Newer);
        }
        let mut layout = ScreenWidgets::from_value(&value["layout"]);
        layout.widgets.retain(|w| w.widget.starts_with(PREFIX));
        layout.widgets.truncate(WIDGET_LIMIT);
        let wallpaper = &value["wallpaper"];
        let media = value["media"].as_array().into_iter().flatten().filter_map(|media| {
            let name = media["name"].as_str().filter(|name| media_files::is_media(name))?.to_owned();
            Some(Media { name, data: BASE64_STANDARD.decode(media["data"].as_str()?).ok()? })
        });
        let theme = Self {
            name: text(&value["name"]),
            author: text(&value["author"]),
            symbol: text(&value["symbol"]),
            color: text(&value["color"]),
            wallpaper: wallpaper["id"].as_str().map(|id| (id.to_owned(), wallpaper["options"].as_object().cloned().unwrap_or_default())),
            layout,
            widget_files: files(&value["widgetFiles"], ".widget.vue"),
            wallpaper_files: files(&value["wallpaperFiles"], ".wallpaper.vue"),
            media: media.collect(),
        };
        if theme.name.is_empty() { Err(Failure::NotATheme) } else { Ok(theme) }
    }

    pub fn data(&self) -> serde_json::Result<Vec<u8>> {
        let mut value = json!({
            "format": FORMAT, "version": VERSION, "name": self.name, "author": self.author,
            "symbol": self.symbol, "color": self.color, "layout": self.layout,
        });
        if let Some((id, options)) = &self.wallpaper {
            value["wallpaper"] = json!({ "id": id, "options": options });
        }
        if !self.widget_files.is_empty() {
            value["widgetFiles"] = json!(self.widget_files);
        }
        if !self.wallpaper_files.is_empty() {
            value["wallpaperFiles"] = json!(self.wallpaper_files);
        }
        if !self.media.is_empty() {
            value["media"] = self.media.iter().map(|m| json!({ "name": m.name, "data": BASE64_STANDARD.encode(&m.data) })).collect();
        }
        serde_json::to_vec_pretty(&value)
    }

    /// Troca o nome dos arquivos que entraram com outro (`de.widget.vue` vira `de-2.widget.vue`).
    pub fn rename(&mut self, widgets: &BTreeMap<String, String>, wallpapers: &BTreeMap<String, String>) {
        for item in &mut self.layout.widgets {
            if let Some(new) = widgets.get(&item.widget) {
                item.widget.clone_from(new);
            }
        }
        if let Some((id, _)) = &mut self.wallpaper
            && let Some(new) = wallpapers.get(id)
        {
            *id = new.clone();
        }
    }

    /// Só o que é da mesa e pode sair daqui. `widget` acha o manifesto; sem ele (apagado, com erro ou atalho), fica de fora.
    pub fn clean(&mut self, wallpaper: Option<&Wallpaper>, widget: impl Fn(&str) -> Option<Manifest>) {
        self.layout.widgets.retain_mut(|item| {
            let Some(manifest) = widget(&item.widget) else { return false };
            item.options = item.options.take().map(|options| shareable_widget(&manifest, &options));
            true
        });
        self.wallpaper = self.wallpaper.take().and_then(|(id, options)| Some((id, shareable_wallpaper(wallpaper?, &options))));
    }

    /// Perfil com o tema em todas as `screens`. `base` é o perfil de agora: dele ficam a cidade e o que o tema não decide.
    /// O que não há neste computador fica de fora. As opções passam pelo mesmo filtro da exportação: um arquivo recebido não
    /// escolhe caminhos nem para onde vão as chamadas com as contas daqui.
    pub fn profile(
        mut self,
        id: &str,
        base: &Profile,
        screens: &[String],
        wallpaper: Option<&Wallpaper>,
        widget: impl Fn(&str) -> Option<Manifest>,
        media: Option<&Path>,
    ) -> serde_json::Result<Profile> {
        self.clean(wallpaper, widget);
        let mut profile = base.clone();
        profile.id = id.to_owned();
        profile.restyle(Some(&self.name), Some(&self.symbol), Some(&self.color));
        profile.default_url = None;
        profile.urls.clear();
        profile.meeting = MeetingSettings::default();
        if let (Some((scene, chosen)), Some(wallpaper)) = (self.wallpaper, wallpaper) {
            let mut options = profile.page.wallpaper_options.take().unwrap_or_default();
            options.retain(|_, value| value["lat"].is_number());
            options.extend(chosen);
            let folder: Vec<_> = media.iter().map(|folder| folder.to_string_lossy()).collect();
            options.extend(wallpaper.media_keys().map(|key| (key.clone(), json!(folder))));
            profile.page.wallpaper_id = Some(scene);
            profile.page.wallpaper_options = Some(options);
        }
        profile.widgets = Map::new();
        for screen in screens {
            for item in &mut self.layout.widgets {
                item.id = new_id();
            }
            profile.widgets.insert(screen.clone(), serde_json::to_value(&self.layout)?);
        }
        Ok(profile)
    }
}

/// Só escolhas de aparência. Texto fica de fora sempre: é onde estão chaves, endereços, contas e o que a pessoa escreveu.
fn shareable_widget(manifest: &Manifest, options: &Options) -> Options {
    let allowed = |key: &str| {
        let spec = manifest.options.iter().find(|spec| spec["key"] == key);
        spec.and_then(|s| s["type"].as_str()).is_some_and(|kind| ["number", "toggle", "choice", "color"].contains(&kind))
    };
    let resolved = manifest.resolve(options);
    resolved.into_iter().filter(|(key, _)| options.contains_key(key) && allowed(key)).collect()
}

/// Só escolhas de aparência: sem texto, cidade nem caminhos de fotos.
fn shareable_wallpaper(wallpaper: &Wallpaper, options: &Options) -> Options {
    const KINDS: [&str; 6] = ["toggle", "number", "range", "select", "multiselect", "color"];
    let allowed = |key: &str| wallpaper.manifest.options[key]["type"].as_str().is_some_and(|kind| KINDS.contains(&kind));
    let resolved = wallpaper.options(Some(options));
    resolved.into_iter().filter(|(key, _)| options.contains_key(key) && allowed(key)).collect()
}

/// Temas recebidos: o arquivo sem as fotos, que ficam numa pasta com o mesmo nome.
pub struct ThemeStore {
    pub folder: PathBuf,
}

impl ThemeStore {
    fn file(&self, id: &str) -> PathBuf {
        self.folder.join(format!("{id}.{EXTENSION}"))
    }

    /// Nome do arquivo (sem a extensão) e o tema. Os ilegíveis são pulados.
    pub fn items(&self) -> Vec<(String, Theme)> {
        let entries = fs::read_dir(&self.folder).into_iter().flatten().flatten(); // ainda sem a pasta: vazio
        let paths = entries.map(|entry| entry.path()).filter(|path| path.extension().is_some_and(|e| e == EXTENSION));
        let mut items: Vec<_> =
            paths.filter_map(|path| Some((path.file_stem()?.to_str()?.to_owned(), Theme::read(&path).ok()?))).collect();
        items.sort_by(|a, b| a.0.cmp(&b.0));
        items
    }

    pub fn add(&self, mut theme: Theme) -> Result<String, Failure> {
        let slug = slug(&theme.name);
        let mut names = std::iter::once(slug.clone()).chain((2..).map(|n| format!("{slug}-{n}")));
        let id = names.find(|id| !self.file(id).exists()).expect("sempre há um número livre");
        for (index, media) in std::mem::take(&mut theme.media).iter().enumerate() {
            let extension = Path::new(&media.name).extension().unwrap_or_default().to_string_lossy().to_lowercase();
            write_atomically(&self.folder.join(&id).join(format!("{:04}.{extension}", index + 1)), &media.data)?;
        }
        let data = theme.data().map_err(|error| Failure::File(error.to_string()))?;
        write_atomically(&self.file(&id), &data)?;
        Ok(id)
    }

    /// Pasta das fotos que vieram no tema.
    pub fn media(&self, id: &str) -> Option<PathBuf> {
        Some(self.folder.join(id)).filter(|folder| folder.is_dir())
    }

    /// `keeps_media`: um perfil ainda mostra as fotos dele.
    pub fn delete(&self, id: &str, keeps_media: bool) -> Result<(), Failure> {
        if !self.items().iter().any(|(known, _)| known == id) {
            return Ok(());
        }
        fs::remove_file(self.file(id))?;
        if let Some(folder) = self.media(id).filter(|_| !keeps_media) {
            fs::remove_dir_all(folder)?;
        }
        Ok(())
    }
}

/// Manifesto do widget, para `clean` e `profile`.
pub fn manifest_of(result: &Result<Arc<crate::widget_compiler::Compiled>, crate::widget_compiler::CompileError>) -> Option<Manifest> {
    result.as_ref().ok().map(|compiled| compiled.manifest.clone())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::catalog::Catalog;

    fn manifest() -> Manifest {
        let option = |key: &str, kind: &str, default: Value| json!({ "key": key, "type": kind, "label": key, "default": default });
        serde_json::from_value(json!({
            "name": "W", "icon": "x", "size": { "default": { "w": 2, "h": 2 }, "min": { "w": 1, "h": 1 }, "max": { "w": 4, "h": 4 } },
            "options": [option("token", "text", json!("")), option("url", "text", json!("")), option("grafico", "toggle", json!(true))],
        }))
        .unwrap()
    }

    fn known(id: &str) -> Option<Manifest> {
        (id == "user:cpu").then(manifest)
    }

    fn scene() -> Arc<Wallpaper> {
        let options = json!({
            "arquivos": { "type": "media", "label": "F", "default": [] }, "titulo": { "type": "text", "label": "T", "default": "" },
            "city": { "type": "city", "label": "C", "default": { "city": "São Paulo", "lat": -23, "lon": -46 } },
            "clock": { "type": "toggle", "label": "R", "default": true },
        });
        let list = json!([{ "id": "fotos", "manifest": { "name": "Fotos", "capabilities": [], "options": options }, "code": "", "css": "" }]);
        Catalog::parse(&list.to_string()).unwrap().find(None, &[]).unwrap()
    }

    fn bait() -> Theme {
        let options = json!({ "token": "ghp_segredo", "url": "https://interno", "grafico": false });
        let layout = json!({ "widgets": [
            { "id": "1", "widget": "user:cpu", "x": 1, "y": 2, "w": 2, "h": 2, "options": options },
            { "id": "2", "widget": "deskweb.folder", "x": 3, "y": 0, "w": 1, "h": 1, "options": { "path": "/Users/alguem" } },
            { "id": "3", "widget": "user:falta", "x": 5, "y": 0, "w": 1, "h": 1 },
        ] });
        let chosen = json!({ "arquivos": ["/Users/alguem/Fotos"], "titulo": "Família", "clock": false, "city": { "city": "Recife", "lat": -8, "lon": -34 } });
        let wallpaper = Some(("fotos".to_owned(), chosen.as_object().unwrap().clone()));
        Theme { name: "Isca".into(), wallpaper, layout: ScreenWidgets::from_value(&layout), ..Theme::default() }
    }

    #[test]
    fn o_arquivo_nao_leva_nada_pessoal() {
        let mut theme = bait();
        theme.clean(Some(&scene()), known);
        let text = String::from_utf8(theme.data().unwrap()).unwrap();
        for secret in ["ghp_segredo", "interno", "/Users", "Família", "Recife", "falta"] {
            assert!(!text.contains(secret), "{secret}");
        }
        assert_eq!(theme.layout.widgets[0].options, json!({ "grafico": false }).as_object().cloned());
        assert_eq!(Theme::parse(text.as_bytes()).unwrap(), theme);
    }

    #[test]
    fn um_tema_recebido_nao_escolhe_enderecos_nem_pastas() {
        let mut base = Profile::blank("default", "Padrão");
        base.default_url = Some("https://painel".into());
        let recife = json!({ "city": "Recife", "lat": -8, "lon": -34 });
        base.page.wallpaper_options = json!({ "city": recife, "titulo": "Meu" }).as_object().cloned();
        let mut theme = bait();
        theme.wallpaper.as_mut().unwrap().1.remove("city");
        let profile = theme.profile("theme-isca", &base, &["a".into(), "b".into()], Some(&scene()), known, None).unwrap();
        assert_eq!(json!(profile.page.wallpaper_options), json!({ "arquivos": [], "clock": false, "city": recife }));
        assert_eq!((profile.default_url, profile.widgets.len()), (None, 2));
        let widgets = profile.widgets["a"]["widgets"].as_array().unwrap();
        assert_eq!((widgets.len(), &widgets[0]["options"]), (1, &json!({ "grafico": false })));
    }

    #[test]
    fn recusa_o_que_nao_e_tema_e_nomes_de_arquivo_ruins() {
        let parse = |text: &str| Theme::parse(text.as_bytes());
        assert_eq!(parse("oi"), Err(Failure::NotATheme));
        assert_eq!(parse(r#"{"format":"outro","version":1,"name":"a","layout":{}}"#), Err(Failure::NotATheme));
        assert_eq!(parse(r#"{"format":"deskweb-theme","version":2,"name":"a","layout":{}}"#), Err(Failure::Newer));
        let files = r#"{"../x.widget.vue":"1","a.sh":"2","b.widget.vue":"3"}"#;
        let theme = parse(&format!(r#"{{"format":"deskweb-theme","version":1,"name":" a ","layout":{{}},"widgetFiles":{files}}}"#)).unwrap();
        assert_eq!((theme.name.as_str(), theme.widget_files), ("a", BTreeMap::from([("b.widget.vue".into(), "3".into())])));
    }

    #[test]
    fn guarda_as_fotos_a_parte_e_nunca_por_cima() {
        let store = ThemeStore { folder: std::env::temp_dir().join(format!("deskweb-temas-{}", std::process::id())) };
        let theme = Theme { name: "Praia".into(), media: vec![Media { name: "../../x.JPG".into(), data: b"foto".to_vec() }], ..Theme::default() };
        assert_eq!((store.add(theme.clone()).unwrap(), store.add(theme).unwrap()), ("praia".into(), "praia-2".into()));
        assert!(store.items().iter().all(|(_, theme)| theme.media.is_empty()));
        assert_eq!(fs::read(store.media("praia").unwrap().join("0001.jpg")).unwrap(), b"foto");
        store.delete("praia", true).unwrap();
        store.delete("praia-2", false).unwrap();
        store.delete("../fora", false).unwrap();
        assert!(store.media("praia").is_some() && store.media("praia-2").is_none() && store.items().is_empty());
        fs::remove_dir_all(&store.folder).unwrap();
    }
}
