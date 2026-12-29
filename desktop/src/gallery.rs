//! Ajustes › Galeria de widgets (GalleryPane.swift): instalar, atualizar, criar, importar, exportar e apagar.

use crate::engine::Engine;
use crate::log::Log;
use crate::native::{self, dialog::{self, FileKind}};
use crate::texts::t;
use crate::widgets::{card, open_in_editor, path_of};
use crate::{interaction, settings_window};
use deskweb_core::gallery::{Bulk, Problem};
use deskweb_core::http::FetchError;
use deskweb_core::library::{base_name, slug};
use deskweb_core::settings::write_atomically;
use deskweb_core::time::now;
use deskweb_core::updates::is_due;
use deskweb_core::widget_library::{Widget, manifest_name, renamed};
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use std::{fs, io};
use tauri::{AppHandle, Manager, State, Url, WebviewWindow};

const HOUR: Duration = Duration::from_secs(60 * 60);
/// Em branco primeiro; o resto na ordem do nome.
const TEMPLATES: [(&str, &str); 4] = [
    ("em-branco", include_str!("../../web/widget-templates/em-branco.widget.vue")),
    ("clima", include_str!("../../web/widget-templates/clima.widget.vue")),
    ("contador-de-dias", include_str!("../../web/widget-templates/contador-de-dias.widget.vue")),
    ("metrica", include_str!("../../web/widget-templates/metrica-do-mac.widget.vue")),
];

type Desk<'a> = State<'a, Arc<Engine>>;
type Reply<T> = Result<T, String>;

/// O arquivo escolhido para importar, à espera da confirmação.
#[derive(Default)]
pub struct Import(Mutex<Option<PathBuf>>);

/// Ao abrir o app e a cada hora: lê a lista se passou um dia, junto com a busca de atualização do app.
pub fn watch(engine: Arc<Engine>) {
    std::thread::spawn(move || {
        loop {
            if engine.with_settings(|s| s.updates.automatic) && is_due(engine.gallery.fetched(), now()) {
                engine.gallery.refresh(&*engine.http, engine.widgets.library.extension);
            }
            std::thread::sleep(HOUR);
        }
    });
}

pub fn describe(language: &str, problem: &Problem) -> String {
    match problem {
        Problem::Fetch(FetchError::Offline | FetchError::Timeout) => t(language, "Sem conexão").into(),
        Problem::Fetch(_) => t(language, "Resposta inesperada do GitHub.").into(),
        Problem::Status(status) => t(language, "O GitHub respondeu %lld").replace("%lld", &status.to_string()),
        Problem::List => t(language, "A lista da galeria veio num formato que esta versão não entende").into(),
        Problem::Broken(error) => t(language, "O arquivo da galeria não compilou: %@").replace("%@", error),
        Problem::File(error) => error.clone(),
        Problem::Unknown => t(language, "Este widget não está mais na galeria.").into(),
    }
}

/// Compila antes de gravar: um arquivo da galeria que não funciona não entra.
fn check(engine: &Engine) -> impl Fn(&str, &str) -> Result<(), String> + '_ {
    |file, source| engine.widgets.inspect(file, source).result.map(|_| ()).map_err(|error| engine.describe_error(&error))
}

#[tauri::command(async)]
pub fn read_gallery(engine: Desk, import: State<'_, Import>) -> Reply<Value> {
    let language = engine.language();
    let shown = engine.gallery.show(&engine.widgets.library, &language).map_err(|e| e.to_string())?;
    let library: Vec<_> = engine.widgets.items().iter().map(|widget| card(&engine, widget)).collect();
    let bulk = shown.bulk.map(|b| json!({ "total": b.total, "done": b.installed + b.failed.len(), "cancelled": b.cancelled }));
    let import = import.0.lock().unwrap().clone().map(|path| preview(&engine, &path));
    Ok(json!({
        "items": shown.items, "library": library, "loading": shown.loading, "bulk": bulk, "import": import,
        "fetched": shown.fetched.map(|time| time * 1000), "error": shown.error.map(|problem| describe(&language, &problem)),
        "folder": engine.widgets.library.folder,
    }))
}

#[tauri::command(async)]
pub fn refresh_gallery(engine: Desk) -> Reply<()> {
    engine.reload_widgets()?;
    engine.gallery.refresh(&*engine.http, engine.widgets.library.extension);
    Ok(())
}

/// Instala ou atualiza. `keep_copy`: antes, guarda à parte o arquivo que a pessoa mudou.
#[tauri::command(async)]
pub fn install_widget(engine: Desk, id: &str, keep_copy: bool) -> Reply<()> {
    let (language, library) = (engine.language(), &engine.widgets.library);
    let copy_name = |name: &str| t(&language, "%@ (minha)").replace("%@", name);
    let copied = if keep_copy { engine.gallery.keep_copy(library, id, copy_name) } else { Ok(()) };
    let installed = copied.and_then(|()| engine.gallery.install(&*engine.http, library, id, &check(&engine)));
    installed.map_err(|problem| describe(&language, &problem))?;
    engine.reload_widgets()
}

#[tauri::command(async)]
pub fn skip_widget_update(engine: Desk, id: &str) -> Reply<()> {
    engine.gallery.skip(&engine.widgets.library, id).map_err(|problem| describe(&engine.language(), &problem))
}

/// Só responde no fim; o andamento está em `read_gallery`.
#[tauri::command(async)]
pub fn install_missing_widgets(engine: Desk) -> Reply<Option<Value>> {
    let done = engine.gallery.install_missing(&*engine.http, &engine.widgets.library, &check(&engine)).map_err(|e| e.to_string())?;
    engine.reload_widgets()?;
    let result = |Bulk { total, installed, failed, stopped, .. }: Bulk| {
        json!({ "total": total, "installed": installed, "failed": failed, "stopped": stopped.map(|p| describe(&engine.language(), &p)) })
    };
    Ok(done.map(result))
}

#[tauri::command(async)]
pub fn cancel_missing_widgets(engine: Desk) {
    engine.gallery.cancel_missing();
}

/// O código no GitHub.
#[tauri::command(async)]
pub fn open_gallery_source(engine: Desk, id: &str) -> Reply<()> {
    let address = engine.gallery.source_url(id).ok_or("fora da galeria")?;
    interaction::open_externally(&Url::parse(&address).map_err(|e| e.to_string())?);
    Ok(())
}

// Novo widget

fn template(id: &str) -> Option<&'static str> {
    TEMPLATES.iter().find(|(name, _)| *name == id).map(|(_, source)| *source)
}

#[tauri::command(async)]
pub fn read_widget_templates(engine: Desk) -> Vec<Value> {
    let templates = TEMPLATES.iter().filter_map(|(id, source)| Some((id, engine.widgets.inspect(id, source).result.ok()?)));
    templates.map(|(id, compiled)| json!({ "id": id, "manifest": compiled.manifest })).collect()
}

/// Nome do arquivo que `create_widget` vai gravar.
#[tauri::command(async)]
pub fn plan_widget_file(engine: Desk, name: &str) -> String {
    engine.widgets.library.free_name(name)
}

#[tauri::command(async)]
pub fn create_widget(engine: Desk, from: &str, name: &str, open: bool) -> Reply<String> {
    let source = template(from).ok_or("modelo desconhecido")?;
    let file = engine.widgets.library.free_name(name);
    let widget = engine.widgets.write(&file, renamed(source, name).as_bytes()).map_err(|e| e.to_string())?;
    engine.reload_widgets()?;
    if open {
        open_in_editor(&path_of(&engine, &widget.id)?)?;
    }
    Ok(file)
}

// Importar e exportar

/// O que a pessoa vê antes de confirmar.
fn preview(engine: &Engine, path: &Path) -> Value {
    let file = path.file_name().map(|name| name.to_string_lossy().into_owned()).unwrap_or_default();
    let library = &engine.widgets.library;
    let target = library.free_name(base_name(&file));
    let (about, name) = match fs::read_to_string(path) {
        Ok(source) => (describe_widget(engine, &engine.widgets.inspect(&file, &source)), manifest_name(&source)),
        Err(error) => (json!({ "error": error.to_string() }), None),
    };
    let same_name = name.is_some_and(|name| engine.widgets.items().iter().any(|w| w.result.is_ok() && w.title() == name));
    let renamed = target != format!("{}{}", slug(base_name(&file)), library.extension);
    json!({ "file": file, "target": target, "renamed": renamed, "sameName": same_name, "widget": about })
}

fn describe_widget(engine: &Engine, widget: &Widget) -> Value {
    match &widget.result {
        Ok(compiled) => json!({ "manifest": compiled.manifest }),
        Err(error) => json!({ "error": engine.describe_error(error) }),
    }
}

pub fn is_widget_file(path: &Path) -> bool {
    path.extension().is_some_and(|extension| extension.eq_ignore_ascii_case("vue"))
}

/// Mostra a tela da galeria com a confirmação.
pub fn offer_import(app: &AppHandle, path: PathBuf) {
    *app.state::<Import>().0.lock().unwrap() = Some(path);
    settings_window::open_at(app, "gallery");
    settings_window::refresh(app);
}

#[tauri::command(async)]
pub fn choose_widget_file(window: WebviewWindow, engine: Desk, import: State<'_, Import>) -> Reply<()> {
    let language = engine.language();
    let kind = FileKind { name: t(&language, "Widgets do DeskWeb"), extension: "vue" };
    if let Some(path) = dialog::open_file(native::window_handle(&window), kind)? {
        if !is_widget_file(&path) {
            return Err(t(&language, "Escolha um arquivo .widget.vue (ou .vue).").into());
        }
        *import.0.lock().unwrap() = Some(path);
    }
    Ok(())
}

/// Nunca por cima de outro: repete o nome com -2, -3… Com erro também entra, para corrigir depois.
#[tauri::command(async)]
pub fn finish_import(engine: Desk, import: State<'_, Import>, accept: bool) -> Reply<Option<String>> {
    let Some(path) = import.0.lock().unwrap().take().filter(|_| accept) else { return Ok(None) };
    let name = path.file_name().map(|name| name.to_string_lossy().into_owned()).unwrap_or_default();
    let target = engine.widgets.library.free_name(base_name(&name));
    let save = || -> io::Result<()> { engine.widgets.write(&target, &fs::read(&path)?).map(|_| ()) };
    save().map_err(|e| e.to_string())?;
    engine.reload_widgets()?;
    Ok(Some(target))
}

/// Uma cópia onde a pessoa escolher.
#[tauri::command(async)]
pub fn export_widget(window: WebviewWindow, engine: Desk, id: &str) -> Reply<Option<PathBuf>> {
    let path = path_of(&engine, id)?;
    let name = path.file_name().map(|name| name.to_string_lossy().into_owned()).unwrap_or_default();
    let language = engine.language();
    let kind = FileKind { name: t(&language, "Widgets do DeskWeb"), extension: "vue" };
    let Some(target) = dialog::save_file(native::window_handle(&window), kind, &name)? else { return Ok(None) };
    let copy = || write_atomically(&target, &fs::read(&path)?);
    copy().map_err(|e| e.to_string())?;
    Ok(Some(target))
}

/// Vai para a Lixeira e sai de todas as telas de todos os perfis.
#[tauri::command(async)]
pub fn delete_widget(engine: Desk, log: State<'_, Arc<Log>>, id: &str) -> Reply<()> {
    remove_from_library(&engine, &log, id)
}

pub fn remove_from_library(engine: &Engine, log: &Log, id: &str) -> Reply<()> {
    let path = path_of(engine, id)?;
    native::recycle(&path)?;
    if let Some(file) = path.file_name().and_then(|name| name.to_str())
        && let Err(error) = engine.gallery.forget(&engine.widgets.library, file)
    {
        log.write(&format!("registro da galeria: {error}"));
    }
    engine.reload_widgets()?;
    engine.change(|settings| settings.forget_widget(id))
}
