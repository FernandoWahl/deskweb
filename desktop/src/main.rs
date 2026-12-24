#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod bridge;
mod engine;
mod layer;
mod log;
mod native;
mod stage;

use deskweb_core::http::Client;
use deskweb_core::settings::Options;
use engine::Engine;
use log::Log;
use stage::Stage;
use std::sync::Arc;
use tauri::menu::{CheckMenuItem, Menu, MenuItem, PredefinedMenuItem, Submenu};
use tauri::tray::TrayIconBuilder;
use tauri::{App, Manager, RunEvent, Wry};

fn main() {
    if layer::another_copy_is_running() {
        return;
    }
    tauri::Builder::default()
        .setup(setup)
        .build(tauri::generate_context!())
        .expect("falha ao abrir o DeskWeb")
        .run(|_, event| {
            // Sem janelas (Explorer reiniciando) o app continua; `code` só vem quando a pessoa escolhe Sair.
            if let RunEvent::ExitRequested { api, code: None, .. } = event {
                api.prevent_exit();
            }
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
    tray(app, Arc::clone(&engine), Arc::clone(&log))?;
    Stage::new(app.handle().clone(), log, engine).watch();
    Ok(())
}

fn check(items: &[CheckMenuItem<Wry>], chosen: usize) {
    for (i, item) in items.iter().enumerate() {
        // Só o visto do menu depende disso; a cena já mudou.
        let _ = item.set_checked(i == chosen);
    }
}

fn tray(app: &App, engine: Arc<Engine>, log: Arc<Log>) -> tauri::Result<()> {
    let active = engine.active_id();
    let ids: Vec<String> = engine.wallpapers().map(|(id, _)| id.to_owned()).collect();
    let wallpapers = engine
        .wallpapers()
        .enumerate()
        .map(|(i, (id, name))| {
            CheckMenuItem::with_id(app, format!("papel-{i}"), name, true, Some(id) == active, None::<&str>)
        })
        .collect::<tauri::Result<Vec<_>>>()?;
    let wallpaper_menu = Submenu::new(app, "Papel de parede", true)?;
    for item in &wallpapers {
        wallpaper_menu.append(item)?;
    }
    let weather = CheckMenuItem::with_id(app, "clima", "Clima ao vivo", true, engine.weather_is_on(), None::<&str>)?;
    let menu = Menu::with_items(
        app,
        &[
            &wallpaper_menu,
            &weather,
            &PredefinedMenuItem::separator(app)?,
            &MenuItem::with_id(app, "registro", "Abrir a pasta do registro", true, None::<&str>)?,
            &MenuItem::with_id(app, "sair", "Sair", true, None::<&str>)?,
        ],
    )?;

    let mut builder = TrayIconBuilder::new().tooltip("DeskWeb").menu(&menu);
    if let Some(icon) = app.default_window_icon() {
        builder = builder.icon(icon.clone());
    }
    builder
        .on_menu_event(move |app, event| {
            let id = event.id().as_ref();
            if let Some(i) = id.strip_prefix("papel-").and_then(|n| n.parse::<usize>().ok()) {
                engine.change(|s| s.page.wallpaper_id = ids.get(i).cloned());
                check(&wallpapers, i);
                let _ = weather.set_checked(engine.weather_is_on());
            } else if id == "clima" {
                let on = !engine.weather_is_on();
                engine.change(|s| {
                    s.page.wallpaper_options.get_or_insert_with(Options::new).insert("weather".into(), on.into());
                });
                // Relógio e Painel não têm clima: lá o visto continua apagado.
                let _ = weather.set_checked(engine.weather_is_on());
            } else if id == "registro" {
                let program = if cfg!(windows) { "explorer" } else { "open" };
                if let Err(error) = std::process::Command::new(program).arg(&log.folder).spawn() {
                    log.write(&format!("não abriu a pasta do registro: {error}"));
                }
            } else if id == "sair" {
                app.exit(0);
            }
        })
        .build(app)?;
    Ok(())
}
