#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod bridge;
mod engine;
mod layer;
mod log;
mod native;
mod navigation;
mod settings_window;
mod stage;
mod texts;
mod tray;

use deskweb_core::http::Client;
use engine::Engine;
use log::Log;
use stage::Stage;
use std::sync::Arc;
use tauri::{App, Manager, RunEvent};

fn main() {
    if layer::another_copy_is_running() {
        return;
    }
    tauri::Builder::default()
        .setup(setup)
        .invoke_handler(tauri::generate_handler![
            settings_window::read_settings,
            settings_window::save_settings,
            settings_window::check_url,
            settings_window::reload_screen,
            settings_window::read_status,
            settings_window::preview_format,
            settings_window::set_paused,
            settings_window::start_with_system,
            settings_window::find_city,
            settings_window::open_place,
        ])
        .build(tauri::generate_context!())
        .expect("falha ao abrir o DeskWeb")
        .run(|_, event| match event {
            // Sem janelas (Explorer reiniciando) o app continua; `code` só vem quando a pessoa escolhe Sair.
            RunEvent::ExitRequested { api, code: None, .. } => api.prevent_exit(),
            RunEvent::Exit => layer::restore_wallpaper(),
            _ => {}
        });
}

fn setup(app: &mut App) -> Result<(), Box<dyn std::error::Error>> {
    let log = Arc::new(Log::open(app.path().app_log_dir()?));
    log.write(&format!("DeskWeb {} em {}", env!("CARGO_PKG_VERSION"), layer::system_version()));

    let paths = app.path();
    let engine = Engine::open(
        Arc::clone(&log),
        Box::new(native::Native),
        Arc::new(Client::default()),
        &paths.app_config_dir()?,
        &paths.app_cache_dir()?,
    )?;
    app.manage(Arc::clone(&engine));
    app.manage(Arc::clone(&log));
    tray::install(app)?;
    if engine.first_run {
        settings_window::open(app.handle());
    }
    Stage::new(app.handle().clone(), log, engine).watch();
    Ok(())
}
