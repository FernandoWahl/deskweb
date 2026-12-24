//! Janela de ajustes e os comandos que a página dela chama (web/src/settings).

use crate::backup::Backups;
use crate::engine::{Engine, Reload, parse_url};
use crate::log::Log;
use crate::native;
use crate::texts::t;
use deskweb_core::backup::EXTENSION;
use deskweb_core::cities::City;
use deskweb_core::format::{FormatSettings, ResolvedFormat};
use deskweb_core::settings::Settings;
use serde_json::Value;
use std::path::PathBuf;
use std::sync::Arc;
use tauri::{AppHandle, DragDropEvent, Manager, State, WebviewUrl, WebviewWindow, WebviewWindowBuilder, WindowEvent};

/// Janela com uma tela de `settings.html`.
#[derive(Clone, Copy)]
struct View {
    label: &'static str,
    /// Tela do menu lateral em que abre; vazio é a primeira.
    pane: &'static str,
    title: &'static str,
    size: (f64, f64),
    resizable: bool,
}

const SETTINGS: View = View { label: "ajustes", pane: "", title: "Ajustes do DeskWeb", size: (960.0, 720.0), resizable: true };
const NEWS: View = View { label: "novidades", pane: "", title: "O que há de novo", size: (460.0, 460.0), resizable: false };
#[cfg(test)]
pub const TITLES: [&str; 2] = [SETTINGS.title, NEWS.title];

/// Mostra a janela, ou traz para a frente a que já está aberta.
pub fn open(app: &AppHandle) {
    open_view(app, SETTINGS);
}

/// Abre já numa das telas do menu lateral, pelo id dela.
pub fn open_at(app: &AppHandle, pane: &'static str) {
    if let Some(window) = app.get_webview_window(SETTINGS.label) {
        // Só falha com a janela fechando.
        let _ = window.eval(format!("window.deskwebGo('{pane}')"));
    }
    open_view(app, View { pane, ..SETTINGS });
}

/// A página relê os dados ao voltar a ser usada; isto pede o mesmo com ela já na frente.
pub fn refresh(app: &AppHandle) {
    if let Some(window) = app.get_webview_window(SETTINGS.label) {
        let _ = window.eval("window.dispatchEvent(new Event('focus'))");
    }
}

/// Um backup solto em qualquer lugar da janela abre na tela dele.
fn follow_drops(app: &AppHandle, window: &WebviewWindow) {
    let (app, target) = (app.clone(), window.clone());
    window.on_window_event(move |event| {
        let WindowEvent::DragDrop(event) = event else { return };
        let is_backup = |path: &&PathBuf| path.extension().is_some_and(|e| e == EXTENSION);
        let hovering = matches!(event, DragDropEvent::Enter { paths, .. } if paths.iter().any(|p| is_backup(&p)));
        if !matches!(event, DragDropEvent::Over { .. }) {
            let _ = target.eval(format!("document.body.classList.toggle('dropping', {hovering})"));
        }
        if let DragDropEvent::Drop { paths, .. } = event
            && let Some(path) = paths.iter().find(is_backup).cloned()
        {
            // Lê o arquivo fora da thread das janelas.
            let backups = Arc::clone(&app.state::<Arc<Backups>>());
            std::thread::spawn(move || backups.open_and_show(&path));
        }
    });
}

pub fn open_news(app: &AppHandle) {
    open_view(app, NEWS);
}

fn open_view(app: &AppHandle, view: View) {
    let app = app.clone();
    // Criar janela na thread principal, dentro de um evento, trava no Windows.
    std::thread::spawn(move || {
        if let Err(error) = show(&app, &view) {
            app.state::<Arc<Log>>().write(&format!("a janela {} não abriu: {error}", view.label));
        }
    });
}

fn show(app: &AppHandle, view: &View) -> tauri::Result<()> {
    if let Some(window) = app.get_webview_window(view.label) {
        window.unminimize()?;
        return window.set_focus();
    }
    let language = app.state::<Arc<Engine>>().language();
    let (width, height) = view.size;
    let builder = WebviewWindowBuilder::new(app, view.label, WebviewUrl::App("settings.html".into()))
        .initialization_script(format!("window.deskwebView = '{}'; window.deskwebPane = '{}';", view.label, view.pane))
        .title(t(&language, view.title))
        .inner_size(width, height)
        .min_inner_size(width.min(820.0), height.min(560.0))
        .resizable(view.resizable)
        .maximizable(view.resizable)
        .center();
    #[cfg(windows)]
    let builder = builder.additional_browser_args(crate::stage::BROWSER_ARGS);
    let window = builder.build()?;
    if view.label == SETTINGS.label {
        follow_drops(app, &window);
    }
    Ok(())
}

fn overview(engine: &Engine, profile: Option<&str>) -> Result<Value, String> {
    let mut overview = engine.overview(profile).map_err(|e| e.to_string())?;
    overview["startsWithSystem"] = native::starts_with_system().into();
    Ok(overview)
}

#[tauri::command]
pub fn read_settings(engine: State<'_, Arc<Engine>>, profile: Option<&str>) -> Result<Value, String> {
    overview(&engine, profile)
}

/// Grava de uma vez o que a página edita, no perfil que ela está mostrando, como o Salvar do Mac. O resto (ligado, atualizações…) muda por fora.
#[tauri::command]
pub fn save_settings(engine: State<'_, Arc<Engine>>, settings: Value, profile: &str) -> Result<Value, String> {
    let settings = Settings::from_value(&settings);
    if settings.pages.all().any(|text| parse_url(text).is_none()) {
        return Err(t(&engine.language(), "URL inválida").to_string());
    }
    engine.change(|current| current.save_edited(settings, profile))?;
    overview(&engine, Some(profile))
}

/// O que a pessoa digitou vira um endereço?
#[tauri::command]
pub fn check_url(text: &str) -> bool {
    parse_url(text).is_some()
}

#[tauri::command]
pub fn reload_screen(engine: State<'_, Arc<Engine>>, id: String) {
    engine.request_reload(Reload::Screen(id));
}

#[tauri::command]
pub fn read_status(engine: State<'_, Arc<Engine>>) -> Value {
    engine.status()
}

/// Como ficam data, hora e unidades com uma escolha ainda não salva.
#[tauri::command]
pub fn preview_format(engine: State<'_, Arc<Engine>>, formats: Value) -> ResolvedFormat {
    engine.preview_format(&FormatSettings::from_value(&formats))
}

#[tauri::command]
pub fn set_paused(engine: State<'_, Arc<Engine>>, paused: bool) -> Value {
    engine.set_paused(paused);
    engine.status()
}

/// Vale na hora, sem esperar o Salvar.
#[tauri::command]
pub fn pin_interaction(engine: State<'_, Arc<Engine>>, on: bool) -> Result<bool, String> {
    engine.change(|settings| settings.interaction_pinned = on)?;
    Ok(engine.is_interaction_pinned())
}

#[tauri::command]
pub fn start_with_system(on: bool) -> Result<bool, String> {
    native::set_starts_with_system(on)?;
    Ok(native::starts_with_system())
}

/// `async`: espera a rede fora da thread das janelas.
#[tauri::command(async)]
pub fn find_city(engine: State<'_, Arc<Engine>>, name: String) -> Result<Vec<City>, String> {
    engine.find_city(&name)
}

/// `window.close()` da página deixaria a moldura vazia.
#[tauri::command]
pub fn close_window(window: WebviewWindow) -> Result<(), String> {
    window.close().map_err(|e| e.to_string())
}

/// Só estes lugares: a página não escolhe o que abrir.
#[tauri::command]
pub fn open_place(log: State<'_, Arc<Log>>, place: &str) -> Result<(), String> {
    let target = match place {
        "log" => log.folder.as_os_str(),
        "location" => "ms-settings:privacy-location".as_ref(),
        "author" => "https://github.com/FernandoWahl".as_ref(),
        "repository" => "https://github.com/FernandoWahl/deskweb".as_ref(),
        _ => return Err(format!("lugar desconhecido: {place}")),
    };
    let program = if cfg!(windows) { "explorer" } else { "open" };
    std::process::Command::new(program).arg(target).spawn().map(|_| ()).map_err(|e| e.to_string())
}
