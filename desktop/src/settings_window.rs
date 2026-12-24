//! Janela de ajustes e os comandos que a página dela chama (web/src/settings).

use crate::engine::{Engine, Reload, parse_url};
use crate::log::Log;
use crate::native;
use crate::texts::t;
use deskweb_core::cities::City;
use deskweb_core::format::{FormatSettings, ResolvedFormat};
use deskweb_core::settings::Settings;
use serde_json::Value;
use std::sync::Arc;
use tauri::{AppHandle, Manager, State, WebviewUrl, WebviewWindowBuilder};

const LABEL: &str = "ajustes";

/// Mostra a janela, ou traz para a frente a que já está aberta.
pub fn open(app: &AppHandle) {
    let app = app.clone();
    // Criar janela na thread principal, dentro de um evento, trava no Windows.
    std::thread::spawn(move || {
        if let Err(error) = show(&app) {
            app.state::<Arc<Log>>().write(&format!("a janela de ajustes não abriu: {error}"));
        }
    });
}

fn show(app: &AppHandle) -> tauri::Result<()> {
    if let Some(window) = app.get_webview_window(LABEL) {
        window.unminimize()?;
        return window.set_focus();
    }
    let language = app.state::<Arc<Engine>>().language();
    let builder = WebviewWindowBuilder::new(app, LABEL, WebviewUrl::App("settings.html".into()))
        .title(t(&language, "Ajustes do DeskWeb"))
        .inner_size(960.0, 670.0)
        .min_inner_size(820.0, 560.0)
        .center();
    #[cfg(windows)]
    let builder = builder.additional_browser_args(crate::stage::BROWSER_ARGS);
    builder.build()?;
    Ok(())
}

fn overview(engine: &Engine) -> Result<Value, String> {
    let mut overview = engine.overview().map_err(|e| e.to_string())?;
    overview["startsWithSystem"] = native::starts_with_system().into();
    Ok(overview)
}

#[tauri::command]
pub fn read_settings(engine: State<'_, Arc<Engine>>) -> Result<Value, String> {
    overview(&engine)
}

/// Grava tudo de uma vez, como o Salvar do Mac. Ligado ou desligado é escolha da bandeja e não muda aqui.
#[tauri::command]
pub fn save_settings(engine: State<'_, Arc<Engine>>, settings: Value) -> Result<Value, String> {
    let settings = Settings::from_value(&settings);
    if settings.pages.all().any(|text| parse_url(text).is_none()) {
        return Err(t(&engine.language(), "URL inválida").to_string());
    }
    engine.change(|current| *current = Settings { enabled: current.enabled, interaction_pinned: current.interaction_pinned, ..settings })?;
    overview(&engine)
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

/// Só estes lugares: a página não escolhe o que abrir.
#[tauri::command]
pub fn open_place(log: State<'_, Arc<Log>>, place: &str) -> Result<(), String> {
    let target = match place {
        "log" => log.folder.as_os_str(),
        "author" => "https://github.com/FernandoWahl".as_ref(),
        "repository" => "https://github.com/FernandoWahl/deskweb".as_ref(),
        _ => return Err(format!("lugar desconhecido: {place}")),
    };
    let program = if cfg!(windows) { "explorer" } else { "open" };
    std::process::Command::new(program).arg(target).spawn().map(|_| ()).map_err(|e| e.to_string())
}
