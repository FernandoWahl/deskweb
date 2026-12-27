//! Ajustes › Widgets, a janela de opções e a de adicionar (WidgetsPane.swift, WidgetOptionsSheet.swift). Tudo vale na hora.

use crate::engine::{Engine, GridChoice};
use crate::{layer, native, settings_window};
use deskweb_core::desk_shortcut::{self, Kind};
use deskweb_core::settings::Options;
use deskweb_core::widget_library::Widget;
use deskweb_core::widgets::Placement;
use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use tauri::{AppHandle, State};

type Reply = Result<Value, String>;
type Desk<'a> = State<'a, Arc<Engine>>;

/// Um widget da biblioteca, sem o código.
pub fn card(engine: &Engine, widget: &Widget) -> Value {
    let about = match &widget.result {
        Ok(compiled) => json!({ "manifest": compiled.manifest }),
        Err(error) => json!({ "error": engine.describe_error(error) }),
    };
    let screens = engine.with_settings(|s| s.screens_using(&widget.id));
    let mut card = json!({ "id": widget.id, "file": widget.file, "title": widget.title(), "screens": screens });
    card.as_object_mut().zip(about.as_object().cloned()).into_iter().for_each(|(card, about)| card.extend(about));
    card
}

fn view(engine: &Engine, profile: Option<&str>) -> Value {
    let previews = engine.gallery.previews(&engine.widgets.library);
    let with_preview = |widget: &Widget| {
        let mut card = card(engine, widget);
        card["preview"] = previews.get(&widget.file).cloned().into();
        card
    };
    let library: Vec<_> = engine.widgets.items().iter().map(with_preview).collect();
    let screens = engine.connected().into_iter().filter_map(|screen| {
        let (layer, grid, items) = engine.layout_in(&screen.id, profile)?;
        let items: Vec<_> = items.iter().map(describe).collect();
        let blocked = engine.with_settings(|s| s.widgets_blocked(&screen.id, profile));
        let title = engine.title(&screen);
        Some(json!({ "screen": { "id": screen.id, "name": title, "index": screen.index }, "layer": layer, "grid": grid, "items": items, "blocked": blocked }))
    });
    json!({
        "loaded": engine.widgets.is_loaded(),
        "library": library,
        "screens": screens.collect::<Vec<_>>(),
        "desktopIcons": engine.desktop_icons(),
        "editing": engine.is_editing(),
        "enabled": engine.is_enabled(),
    })
}

/// Um widget posto numa tela, com o nome que a lista mostra.
fn describe(item: &Placement) -> Value {
    let mut value = json!({ "id": item.id, "widget": item.widget, "x": item.x, "y": item.y, "w": item.w, "h": item.h });
    if Kind::of(&item.widget).is_some() {
        let path = desk_shortcut::path(item).unwrap_or_default();
        value["title"] = desk_shortcut::name(path).into();
        value["shortcut"] = path.into();
        value["missing"] = (!Path::new(path).exists()).into();
    }
    value
}

#[tauri::command(async)]
pub fn read_widgets(engine: Desk, profile: Option<&str>) -> Value {
    view(&engine, profile)
}

/// Devolve o id do widget posto (nulo sem espaço livre) e a tela já com ele.
#[tauri::command(async)]
pub fn add_widget(engine: Desk, widget: &str, screen: &str, profile: Option<&str>) -> Result<(Option<String>, Value), String> {
    let added = engine.add_widget(widget, screen, profile)?;
    Ok((added, view(&engine, profile)))
}

#[tauri::command(async)]
pub fn remove_widget(engine: Desk, instance: &str, screen: &str, profile: Option<&str>) -> Reply {
    engine.remove_widget(instance, screen, profile)?;
    Ok(view(&engine, profile))
}

#[tauri::command(async)]
pub fn set_grid(engine: Desk, screen: &str, choice: GridChoice, profile: Option<&str>) -> Reply {
    engine.set_grid(choice, screen, profile)?;
    Ok(view(&engine, profile))
}

#[tauri::command(async)]
pub fn edit_widgets(engine: Desk, on: bool) {
    engine.set_editing(on);
}

#[tauri::command(async)]
pub fn set_desktop_icons(engine: Desk, on: bool, profile: Option<&str>) -> Reply {
    if engine.desktop_icons() != on {
        layer::toggle_icons()?;
        engine.take_note_of_icons(on);
    }
    Ok(view(&engine, profile))
}

/// O widget de uma tela, as opções do arquivo e o que está escolhido.
#[tauri::command(async)]
pub fn read_widget_options(engine: Desk, instance: &str, screen: &str, profile: Option<&str>) -> Result<Option<Value>, String> {
    let Some((layer, ..)) = engine.layout_in(screen, profile) else { return Ok(None) };
    let Some(item) = layer.widgets.iter().find(|w| w.id == instance) else { return Ok(None) };
    let Some(widget) = engine.widgets.find(&item.widget) else { return Ok(None) };
    let Ok(compiled) = &widget.result else { return Ok(None) };
    let chosen = compiled.manifest.resolve(&item.options.clone().unwrap_or_default());
    let accounts: Vec<_> = engine.with_settings(|s| s.accounts.iter().map(|a| json!({ "id": a.id, "name": a.name, "service": a.service })).collect());
    Ok(Some(json!({
        "manifest": compiled.manifest, "chosen": chosen, "defaults": compiled.manifest.defaults(), "accounts": accounts, "size": item.size(),
    })))
}

/// Na janela própria, por cima da mesa.
#[tauri::command(async)]
pub fn open_widget_options(app: AppHandle, instance: &str, screen: &str) {
    settings_window::open_widget_options(&app, screen, instance);
}

/// Igual aos padrões, não guarda nada: o widget segue os do arquivo se eles mudarem.
#[tauri::command(async)]
pub fn set_widget_options(engine: Desk, instance: &str, screen: &str, options: Options, profile: Option<&str>) -> Result<(), String> {
    let widget = engine.layout_in(screen, profile).and_then(|(layer, ..)| layer.widgets.into_iter().find(|w| w.id == instance));
    let library = widget.and_then(|w| engine.widgets.find(&w.widget)).ok_or("o widget não está mais na tela")?;
    let manifest = &library.result.as_ref().map_err(|error| engine.describe_error(error))?.manifest;
    let options = Some(manifest.resolve(&options)).filter(|options| *options != manifest.defaults());
    engine.set_widget_options(instance, options, screen, profile)
}

pub fn path_of(engine: &Engine, id: &str) -> Result<PathBuf, String> {
    let widget = engine.widgets.find(id).ok_or("widget não encontrado")?;
    Ok(engine.widgets.library.folder.join(widget.file))
}

/// No editor padrão de `.vue` ou, sem um, no Bloco de Notas.
pub fn open_in_editor(path: &Path) -> Result<(), String> {
    let notepad = || std::process::Command::new("notepad").arg(path).spawn().map(|_| ()).map_err(|e| e.to_string());
    native::open(path.as_os_str()).or_else(|_| notepad())
}

#[tauri::command(async)]
pub fn open_widget_file(engine: Desk, id: &str) -> Result<(), String> {
    open_in_editor(&path_of(&engine, id)?)
}

#[tauri::command(async)]
pub fn show_widget_file(engine: Desk, id: &str) -> Result<(), String> {
    native::show_in_folder(&path_of(&engine, id)?)
}

#[tauri::command(async)]
pub fn open_widgets_folder(engine: Desk) -> Result<(), String> {
    let folder = &engine.widgets.library.folder;
    std::fs::create_dir_all(folder).map_err(|e| e.to_string())?;
    native::open(folder.as_os_str())
}
