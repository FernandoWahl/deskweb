//! Ajustes › Temas (ThemesController.swift): usar um tema pronto ou recebido, que vira um perfil, e compartilhar a mesa.

use crate::engine::Engine;
use crate::gallery::describe;
use crate::log::Log;
use crate::native::{self, dialog};
use crate::settings_window;
use crate::texts::t;
use deskweb_core::gallery;
use deskweb_core::library::{Library, base_name, slug};
use deskweb_core::media_files;
use deskweb_core::theme::{self, EXTENSION, Failure, MEDIA_LIMIT, Media, Theme, ThemeStore};
use deskweb_core::widget_library::PREFIX;
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use tauri::{AppHandle, Manager, State, WebviewWindow};

const KIND: dialog::FileKind = dialog::FileKind { name: "DeskWeb", extension: EXTENSION };
const BUILT_IN: [(&str, &str); 3] = [
    ("dev", include_str!("../../themes/dev.deskwebtheme")),
    ("minimalista", include_str!("../../themes/minimalista.deskwebtheme")),
    ("foco", include_str!("../../themes/foco.deskwebtheme")),
];
/// Começo da chave de um tema recebido; o resto é o nome do arquivo na pasta.
const RECEIVED: &str = "r-";

type Reply<T> = Result<T, String>;
type Desk<'a> = State<'a, Arc<Engine>>;

pub struct Themes {
    store: ThemeStore,
    /// Aberto e ainda não guardado, ou o motivo de não abrir.
    open: Mutex<Option<Result<Theme, Failure>>>,
}

impl Themes {
    pub fn new(config: &Path) -> Self {
        Self { store: ThemeStore { folder: config.join("temas") }, open: Mutex::default() }
    }

    fn find(&self, engine: &Engine, key: Option<&str>) -> Option<Theme> {
        let Some(key) = key else { return self.open.lock().unwrap().as_ref()?.as_ref().ok().cloned() };
        if let Some(id) = key.strip_prefix(RECEIVED) {
            return self.store.items().into_iter().find(|(known, _)| known == id).map(|(_, theme)| theme);
        }
        let mut theme = BUILT_IN.iter().find(|(id, _)| *id == key).and_then(|(_, text)| Theme::parse(text.as_bytes()).ok())?;
        let language = engine.language();
        theme.name = match key {
            "minimalista" => t(&language, "Minimalista").into(),
            "foco" => t(&language, "Foco").into(),
            _ => theme.name,
        };
        Some(theme)
    }

    /// Guarda em Recebidos o que está aberto. Devolve a chave dele.
    fn keep(&self, engine: &Engine) -> Reply<String> {
        let open = self.open.lock().unwrap().take();
        let theme = open.and_then(Result::ok).ok_or_else(|| explain(engine, &Failure::NotATheme))?;
        let id = self.store.add(theme).map_err(|e| explain(engine, &e))?;
        Ok(format!("{RECEIVED}{id}"))
    }
}

fn explain(engine: &Engine, failure: &Failure) -> String {
    let language = engine.language();
    match failure {
        Failure::NotATheme => t(&language, "Este arquivo não é um tema do DeskWeb.").into(),
        Failure::Newer => t(&language, "Este tema foi feito numa versão mais nova do DeskWeb. Atualize o app para abrir.").into(),
        Failure::TooBig => t(&language, "O tema é grande demais.").into(),
        Failure::File(error) => error.clone(),
    }
}

/// Dois cliques num `.deskwebtheme`, ou solto na janela dos ajustes.
pub fn open_and_show(app: &AppHandle, path: &Path) {
    *app.state::<Themes>().open.lock().unwrap() = Some(Theme::read(path));
    settings_window::open_at(app, "themes");
    settings_window::refresh(app);
}

pub fn is_theme(path: &Path) -> bool {
    path.extension().is_some_and(|e| e.eq_ignore_ascii_case(EXTENSION))
}

/// Este código já está na pasta, igual? Então não é novidade.
fn has(library: &Library, name: &str, source: &str) -> bool {
    fs::read_to_string(library.folder.join(name)).is_ok_and(|here| here == source)
}

/// Código que não é da Galeria e ainda não está aqui: só entra com o aceite da pessoa.
fn unknown(engine: &Engine, theme: &Theme) -> Vec<(String, String)> {
    let widgets = theme.widget_files.iter().filter(|(name, source)| !has(&engine.widgets.library, name, source));
    let scenes = theme.wallpaper_files.iter().filter(|(name, source)| !has(&engine.scenes.library, name, source));
    widgets.chain(scenes).map(|(name, source)| (name.clone(), source.clone())).collect()
}

fn wallpaper_name(engine: &Engine, id: &str) -> String {
    let all = engine.wallpapers();
    all.iter().find(|w| w.id == id).map_or(id.to_owned(), |w| t(&engine.language(), &w.manifest.name).to_owned())
}

/// Nome do papel de parede e dos widgets, sem repetir.
fn contents(engine: &Engine, theme: &Theme) -> Vec<String> {
    let mut names: Vec<_> = theme.wallpaper.iter().map(|(id, _)| wallpaper_name(engine, id)).collect();
    let listed = engine.gallery.show(&engine.widgets.library, &engine.language()).map(|shown| shown.items).unwrap_or_default();
    for item in &theme.layout.widgets {
        let id = item.widget.trim_start_matches(PREFIX);
        let here = engine.widgets.find(&item.widget).map(|w| w.title().to_owned());
        let name = here.or_else(|| Some(listed.iter().find(|i| i.entry.id == id)?.entry.name.clone())).unwrap_or(id.to_owned());
        if !names.contains(&name) {
            names.push(name);
        }
    }
    names
}

fn card(engine: &Engine, key: Option<&str>, theme: &Theme) -> Value {
    let blocks: Vec<_> = theme.layout.widgets.iter().map(|w| json!({ "x": w.x, "y": w.y, "w": w.w, "h": w.h })).collect();
    let unknown: Vec<_> = unknown(engine, theme).into_iter().map(|(name, source)| json!({ "name": name, "source": source })).collect();
    let preview = theme.wallpaper.as_ref().filter(|(id, _)| engine.catalog.iter().any(|w| w.id == *id));
    json!({
        "key": key, "name": theme.name, "author": theme.author, "contents": contents(engine, theme), "blocks": blocks, "unknown": unknown,
        "preview": preview.map(|(id, _)| format!("previews/{id}.png")),
        "github": theme.layout.widgets.iter().any(|w| w.widget == "user:github-prs"),
        "active": key.is_some_and(|key| engine.with_settings(|s| s.active_profile() == profile_id(key))),
    })
}

fn profile_id(key: &str) -> String {
    format!("theme-{key}")
}

#[tauri::command(async)]
pub fn read_themes(engine: Desk, themes: State<'_, Themes>) -> Value {
    let built_in: Vec<_> = BUILT_IN.iter().filter_map(|(id, _)| Some(card(&engine, Some(id), &themes.find(&engine, Some(id))?))).collect();
    let received = themes.store.items();
    let received: Vec<_> = received.iter().map(|(id, theme)| card(&engine, Some(&format!("{RECEIVED}{id}")), theme)).collect();
    let (open, error) = match &*themes.open.lock().unwrap() {
        Some(Ok(theme)) => (Some(card(&engine, None, theme)), None),
        Some(Err(failure)) => (None, Some(explain(&engine, failure))),
        None => (None, None),
    };
    let profile = engine.with_settings(|s| s.profile(s.active_profile()).map(|p| p.name.clone()));
    json!({ "builtIn": built_in, "received": received, "open": open, "error": error, "profile": profile })
}

#[tauri::command(async)]
pub fn choose_theme(window: WebviewWindow, themes: State<'_, Themes>) -> Reply<()> {
    if let Some(path) = dialog::open_file(native::window_handle(&window), KIND)? {
        *themes.open.lock().unwrap() = Some(Theme::read(&path));
    }
    Ok(())
}

#[tauri::command]
pub fn close_theme(themes: State<'_, Themes>) {
    *themes.open.lock().unwrap() = None;
}

#[tauri::command(async)]
pub fn keep_theme(engine: Desk, themes: State<'_, Themes>) -> Reply<()> {
    themes.keep(&engine).map(|_| ())
}

#[tauri::command(async)]
pub fn delete_theme(engine: Desk, themes: State<'_, Themes>, key: &str) -> Reply<()> {
    let Some(id) = key.strip_prefix(RECEIVED) else { return Ok(()) };
    let shows = |folder: &PathBuf| {
        let folder = folder.to_string_lossy().into_owned();
        let has = |options: &serde_json::Map<String, Value>| {
            options.values().any(|v| v.as_array().is_some_and(|list| list.iter().any(|path| *path == folder)))
        };
        engine.with_settings(|s| s.profiles().iter().any(|p| p.page.wallpaper_options.as_ref().is_some_and(has)))
    };
    let in_use = themes.store.media(id).as_ref().is_some_and(shows);
    themes.store.delete(id, in_use).map_err(|e| explain(&engine, &e))
}

/// Põe o tema em uso num perfil só dele; `key` nulo é o que está aberto. `accepted`: arquivos de fora da Galeria que a pessoa
/// quis incluir. Devolve o que ficou de fora e o perfil de antes.
#[tauri::command(async)]
pub fn use_theme(
    engine: Desk,
    themes: State<'_, Themes>,
    log: State<'_, Arc<Log>>,
    key: Option<String>,
    accepted: Vec<String>,
) -> Reply<Value> {
    let key = key.map_or_else(|| themes.keep(&engine), Ok)?;
    let mut theme = themes.find(&engine, Some(&key)).ok_or_else(|| explain(&engine, &Failure::NotATheme))?;
    let id = profile_id(&key);
    let previous = engine.with_settings(|s| s.profile(s.active_profile()).map(|p| json!({ "id": p.id, "name": p.name })));
    let mut missing = Vec::new();
    // Já usado: volta como a pessoa deixou.
    if engine.with_settings(|s| s.profile(&id).is_none()) {
        install_files(&engine, &mut theme, &accepted)?;
        missing = install_missing(&engine, &log, &theme)?;
        let wallpaper = theme.wallpaper.as_ref().and_then(|(id, _)| engine.wallpapers().into_iter().find(|w| w.id == *id));
        let widget = |id: &str| engine.widgets.find(id).and_then(|w| theme::manifest_of(&w.result));
        let media = key.strip_prefix(RECEIVED).and_then(|id| themes.store.media(id));
        let base = engine.with_settings(|s| s.profile(s.active_profile()).cloned()).ok_or("sem perfil ativo")?;
        let mut screens: Vec<_> = engine.connected().into_iter().map(|s| s.id).collect();
        screens.extend(base.widgets.keys().filter(|id| !screens.contains(id)).cloned().collect::<Vec<_>>());
        let profile = theme.profile(&id, &base, &screens, wallpaper.as_deref(), widget, media.as_deref()).map_err(|e| e.to_string())?;
        engine.change(|settings| settings.add_profile(profile))?;
    }
    engine.activate_profile(&id)?;
    Ok(json!({ "missing": missing, "previous": previous }))
}

/// Grava os arquivos aceitos, sem passar por cima de outro com o mesmo nome. O que a pessoa não aceitou sai do tema: não pode
/// virar outro widget daqui que só tem o mesmo nome.
fn install_files(engine: &Engine, theme: &mut Theme, accepted: &[String]) -> Reply<()> {
    let news = unknown(engine, theme);
    let refused = |name: String| news.iter().any(|(known, _)| *known == name) && !accepted.contains(&name);
    theme.layout.widgets.retain(|w| !refused(format!("{}.widget.vue", w.widget.trim_start_matches(PREFIX))));
    theme.wallpaper.take_if(|(id, _)| refused(format!("{id}.wallpaper.vue")));

    let install = |library: &Library, files: &BTreeMap<String, String>, prefix: &str| -> Reply<BTreeMap<String, String>> {
        let mut renamed = BTreeMap::new();
        for (name, source) in files.iter().filter(|(name, source)| accepted.contains(name) && !has(library, name, source)) {
            let file = library.free_name(base_name(name));
            fs::create_dir_all(&library.folder).map_err(|e| e.to_string())?;
            fs::write(library.folder.join(&file), source).map_err(|e| e.to_string())?;
            renamed.insert(format!("{prefix}{}", base_name(name)), format!("{prefix}{}", base_name(&file)));
        }
        Ok(renamed)
    };
    let widgets = install(&engine.widgets.library, &theme.widget_files, PREFIX)?;
    let scenes = install(&engine.scenes.library, &theme.wallpaper_files, "")?;
    theme.rename(&widgets, &scenes);
    engine.reload_widgets()?;
    engine.reload_scenes()
}

/// Baixa da Galeria o que faltar. Devolve o que não deu, com o motivo no registro.
fn install_missing(engine: &Engine, log: &Log, theme: &Theme) -> Reply<Vec<String>> {
    let language = engine.language();
    let mut missing = Vec::new();
    for item in &theme.layout.widgets {
        let id = item.widget.trim_start_matches(PREFIX).to_owned();
        if engine.widgets.find(&item.widget).is_some() || missing.contains(&id) {
            continue;
        }
        let check = |file: &str, source: &str| engine.widgets.inspect(file, source).result.map(|_| ()).map_err(|e| engine.describe_error(&e));
        if let Err(problem) = engine.gallery.install(&*engine.http, &engine.widgets.library, &id, &check) {
            log.write(&format!("tema: {id} não foi baixado: {}", describe(&language, &problem)));
            missing.push(id);
        }
    }
    engine.reload_widgets()?;
    if let Some((id, _)) = &theme.wallpaper
        && !engine.wallpapers().iter().any(|w| w.id == *id)
    {
        let check = |file: &str, source: &str| engine.scenes.inspect(file, source).result.map(|_| ()).map_err(|e| engine.describe_error(&e));
        if let Err(problem) = engine.scene_gallery.install(&*engine.http, &engine.scenes.library, id, &check) {
            log.write(&format!("tema: {id} não foi baixado: {}", describe(&language, &problem)));
            missing.push(id.clone());
        }
        engine.reload_scenes()?;
    }
    Ok(missing)
}

/// A mesa de agora como tema: a da primeira tela sem URL própria.
fn draft(engine: &Engine) -> Reply<Theme> {
    let connected = engine.connected();
    let mut theme = engine.with_settings(|settings| {
        let own = connected.iter().find(|s| settings.pages.url(&s.id).is_none()).or(connected.first());
        let profile = settings.profile(settings.active_profile());
        let page = &settings.page;
        Theme {
            symbol: profile.map(|p| p.symbol.clone()).unwrap_or_default(),
            color: profile.map(|p| p.color.clone()).unwrap_or_default(),
            wallpaper: page.wallpaper_id.clone().map(|id| (id, page.wallpaper_options.clone().unwrap_or_default())),
            layout: own.map(|s| settings.screen_widgets(settings.active_profile(), &s.id)).unwrap_or_default(),
            ..Theme::default()
        }
    });
    let wallpaper = theme.wallpaper.as_ref().and_then(|(id, _)| engine.wallpapers().into_iter().find(|w| w.id == *id));
    theme.clean(wallpaper.as_deref(), |id| engine.widgets.find(id).and_then(|w| theme::manifest_of(&w.result)));

    let source = |library: &Library, file: &str| fs::read_to_string(library.folder.join(file)).map_err(|e| e.to_string());
    for item in &theme.layout.widgets {
        let file = engine.widgets.find(&item.widget).map(|w| w.file).unwrap_or_default();
        if !gallery::is_original(&engine.widgets.library, &file) {
            theme.widget_files.insert(file.clone(), source(&engine.widgets.library, &file)?);
        }
    }
    let scene = theme.wallpaper.as_ref().and_then(|(id, _)| engine.scenes.find(id));
    if let Some(scene) = scene.filter(|s| !gallery::is_original(&engine.scenes.library, &s.file)) {
        theme.wallpaper_files.insert(scene.file.clone(), source(&engine.scenes.library, &scene.file)?);
    }
    Ok(theme)
}

/// O que vai no arquivo, para a pessoa ver antes de salvar.
#[tauri::command(async)]
pub fn preview_share(engine: Desk) -> Reply<Value> {
    let theme = draft(&engine)?;
    let own: Vec<_> = theme.widget_files.keys().chain(theme.wallpaper_files.keys()).collect();
    let media = media_files::expand(&engine.media_sources()).len();
    Ok(json!({ "contents": contents(&engine, &theme), "own": own, "media": media }))
}

/// Devolve o nome do arquivo salvo; nada se a pessoa cancelar.
#[tauri::command(async)]
pub fn share_theme(window: WebviewWindow, engine: Desk, name: &str, author: &str, media: bool) -> Reply<Option<String>> {
    let mut theme = draft(&engine)?;
    theme.name = name.trim().to_owned();
    theme.author = author.trim().to_owned();
    if media {
        theme.media = load(&media_files::expand(&engine.media_sources())).map_err(|e| explain(&engine, &e))?;
    }
    let suggested = format!("{}.{EXTENSION}", slug(&theme.name));
    let Some(path) = dialog::save_file(native::window_handle(&window), KIND, &suggested)? else { return Ok(None) };
    fs::write(&path, theme.data().map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;
    Ok(path.file_name().map(|name| name.to_string_lossy().into_owned()))
}

fn load(paths: &[String]) -> Result<Vec<Media>, Failure> {
    let mut total = 0;
    let read = |(index, path): (usize, &String)| {
        total += fs::metadata(path)?.len();
        if total > MEDIA_LIMIT {
            return Err(Failure::TooBig);
        }
        let extension = Path::new(path).extension().unwrap_or_default().to_string_lossy().to_lowercase();
        Ok(Media { name: format!("{}.{extension}", index + 1), data: fs::read(path)? })
    };
    paths.iter().enumerate().map(read).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn os_temas_prontos_usam_so_a_galeria() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("..");
        for (id, text) in BUILT_IN {
            let theme = Theme::parse(text.as_bytes()).unwrap();
            let (wallpaper, _) = theme.wallpaper.as_ref().unwrap();
            assert!(root.join(format!("wallpapers/{wallpaper}.wallpaper.vue")).exists(), "{id}");
            for item in &theme.layout.widgets {
                assert!(root.join(format!("gallery/{}.widget.vue", item.widget.trim_start_matches(PREFIX))).exists(), "{}", item.widget);
            }
            assert!(theme.widget_files.is_empty() && theme.wallpaper_files.is_empty());
        }
    }
}
