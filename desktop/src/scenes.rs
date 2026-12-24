//! Ajustes › Papéis de parede (WallpapersPane.swift, WallpaperGalleryService.swift): os que vêm com o app, os da galeria e
//! os da pessoa numa lista só.

use crate::engine::Engine;
use crate::gallery::describe;
use crate::interaction;
use crate::log::Log;
use crate::native;
use crate::texts::t;
use deskweb_core::catalog::LocalWallpaper;
use deskweb_core::gallery::{Item, Problem};
use deskweb_core::library::base_name;
use deskweb_core::time::now;
use deskweb_core::updates::is_due;
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;
use tauri::{State, Url};

const HOUR: Duration = Duration::from_secs(60 * 60);

type Desk<'a> = State<'a, Arc<Engine>>;
type Reply<T> = Result<T, String>;

/// Ao abrir o app e a cada hora: lê a lista se passou um dia e instala as versões novas.
pub fn watch(engine: Arc<Engine>, log: Arc<Log>) {
    std::thread::spawn(move || {
        loop {
            if engine.with_settings(|s| s.updates.automatic) && is_due(engine.scene_gallery.fetched(), now()) {
                refresh(&engine, &log);
            }
            std::thread::sleep(HOUR);
        }
    });
}

fn refresh(engine: &Engine, log: &Log) {
    let (gallery, library) = (&engine.scene_gallery, &engine.scenes.library);
    gallery.refresh(&*engine.http, library.extension);
    if !engine.with_settings(|s| s.updates.wallpapers) {
        return;
    }
    let updates = gallery.automatic_updates(library).unwrap_or_else(|error| {
        log.write(&format!("papéis de parede: {error}"));
        Vec::new()
    });
    for id in updates {
        log.write(&match install(engine, &id) {
            Ok(()) => format!("papel de parede {id} atualizado"),
            Err(error) => format!("papel de parede {id} não atualizado: {error}"),
        });
    }
}

/// Compila antes de gravar: um arquivo da galeria que não funciona não entra.
fn install(engine: &Engine, id: &str) -> Reply<()> {
    let check = |file: &str, source: &str| {
        let result = engine.scenes.inspect(file, source).result;
        result.map(|_| ()).map_err(|error| engine.describe_error(&error))
    };
    let installed = engine.scene_gallery.install(&*engine.http, &engine.scenes.library, id, &check);
    installed.map_err(|problem| explain(engine, &problem))?;
    engine.reload_scenes()
}

fn explain(engine: &Engine, problem: &Problem) -> String {
    let language = engine.language();
    match problem {
        Problem::Unknown => t(&language, "Este papel de parede não está mais na galeria.").into(),
        problem => describe(&language, problem),
    }
}

/// `use`: o id para pôr em uso; nulo no que falta baixar e no que não compilou.
fn local_card(engine: &Engine, local: &LocalWallpaper) -> Value {
    let mut card = json!({ "id": local.id, "file": local.file });
    match &local.result {
        Ok(wallpaper) => (card["manifest"], card["use"]) = (wallpaper.manifest.document().clone(), local.id.clone().into()),
        Err(error) => card["error"] = engine.describe_error(error).into(),
    }
    card
}

fn cards(engine: &Engine, entries: &[Item]) -> Vec<Value> {
    let mut locals = engine.scenes.items();
    let mut take = |file: &str| locals.iter().position(|l| l.file == file).map(|index| locals.remove(index));
    let bundled = |id: &str| engine.catalog.iter().find(|w| w.id == id);
    // O arquivo da pessoa com o nome de um que vem com o app entra no lugar dele.
    let suffix = engine.scenes.library.extension;
    let mut cards = Vec::new();
    for item in entries {
        let own = item.local.as_deref().map(str::to_owned).or_else(|| bundled(&item.entry.id).map(|w| format!("{}{suffix}", w.id)));
        let mut card = match own.and_then(|file| take(&file)) {
            Some(local) => local_card(engine, &local),
            None => bundled(&item.entry.id).map_or_else(|| json!({}), |w| json!({ "use": w.id, "manifest": w.manifest.document() })),
        };
        card["id"] = item.entry.id.clone().into();
        card["bundled"] = bundled(&item.entry.id).is_some().into();
        card["entry"] = json!(item);
        cards.push(card);
    }
    for wallpaper in engine.catalog.iter().filter(|w| !entries.iter().any(|item| item.entry.id == w.id)) {
        let local = take(&format!("{}{suffix}", wallpaper.id)).map(|local| local_card(engine, &local));
        let mut card = local.unwrap_or_else(|| json!({ "id": wallpaper.id, "use": wallpaper.id, "manifest": wallpaper.manifest.document() }));
        card["bundled"] = true.into();
        cards.push(card);
    }
    locals.iter().map(|local| local_card(engine, local)).chain(cards).collect()
}

#[tauri::command(async)]
pub fn read_wallpapers(engine: Desk) -> Reply<Value> {
    let shown = engine.scene_gallery.show(&engine.scenes.library, &engine.language()).map_err(|e| e.to_string())?;
    Ok(json!({
        "items": cards(&engine, &shown.items), "loading": shown.loading, "fetched": shown.fetched.map(|time| time * 1000),
        "error": shown.error.map(|problem| explain(&engine, &problem)), "automatic": engine.with_settings(|s| s.updates.wallpapers),
    }))
}

#[tauri::command(async)]
pub fn refresh_wallpapers(engine: Desk, log: State<'_, Arc<Log>>) -> Reply<()> {
    engine.reload_scenes()?;
    refresh(&engine, &log);
    Ok(())
}

/// Instala ou atualiza. `keep_copy`: antes, guarda à parte o arquivo que a pessoa mudou.
#[tauri::command(async)]
pub fn install_wallpaper(engine: Desk, id: &str, keep_copy: bool) -> Reply<()> {
    if keep_copy {
        let copy_name = |name: &str| t(&engine.language(), "%@ (meu)").replace("%@", name);
        let copied = engine.scene_gallery.keep_copy(&engine.scenes.library, id, copy_name);
        copied.map_err(|problem| explain(&engine, &problem))?;
    }
    install(&engine, id)
}

#[tauri::command(async)]
pub fn skip_wallpaper_update(engine: Desk, id: &str) -> Reply<()> {
    engine.scene_gallery.skip(&engine.scenes.library, id).map_err(|problem| explain(&engine, &problem))
}

#[tauri::command(async)]
pub fn set_wallpaper_updates(engine: Desk, on: bool) -> Reply<()> {
    engine.change(|settings| settings.updates.wallpapers = on)
}

/// O arquivo de um cartão, só pelo nome e se estiver na pasta.
fn path_of(engine: &Engine, file: &str) -> Reply<PathBuf> {
    let known = engine.scenes.items().into_iter().find(|local| local.file == file).ok_or("papel de parede não encontrado")?;
    Ok(engine.scenes.library.folder.join(known.file))
}

/// Vai para a Lixeira. O que vem com o app volta à versão dele; os outros saem de uso.
#[tauri::command(async)]
pub fn remove_wallpaper(engine: Desk, log: State<'_, Arc<Log>>, file: &str) -> Reply<()> {
    native::recycle(&path_of(&engine, file)?)?;
    if let Err(error) = engine.scene_gallery.forget(&engine.scenes.library, file) {
        log.write(&format!("registro da galeria: {error}"));
    }
    engine.reload_scenes()?;
    let id = base_name(file);
    if engine.catalog.iter().any(|w| w.id == id) { Ok(()) } else { engine.change(|settings| settings.forget_wallpaper(id)) }
}

#[tauri::command(async)]
pub fn show_wallpaper_file(engine: Desk, file: &str) -> Reply<()> {
    native::show_in_folder(&path_of(&engine, file)?)
}

#[tauri::command(async)]
pub fn open_wallpapers_folder(engine: Desk) -> Reply<()> {
    let folder = &engine.scenes.library.folder;
    std::fs::create_dir_all(folder).map_err(|e| e.to_string())?;
    native::open(folder.as_os_str())
}

/// O código no GitHub.
#[tauri::command(async)]
pub fn open_wallpaper_source(engine: Desk, id: &str) -> Reply<()> {
    let address = engine.scene_gallery.source_url(id).ok_or("fora da galeria")?;
    interaction::open_externally(&Url::parse(&address).map_err(|e| e.to_string())?);
    Ok(())
}
