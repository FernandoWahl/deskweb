#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod accounts;
mod agents;
mod backup;
mod bridge;
mod calendars;
mod desk_menu;
mod engine;
mod gallery;
mod interaction;
mod layer;
mod lock_screen;
mod location;
mod log;
mod media;
mod messages;
mod native;
mod navigation;
mod opening;
mod photos;
mod profiles;
mod scenes;
mod screenshot;
mod settings_window;
mod shortcuts;
mod stage;
mod texts;
mod themes;
mod tray;
mod updates;
mod widgets;

use deskweb_core::http::Client;
use accounts::Accounts;
use agents::Agents;
use backup::Backups;
use engine::Engine;
use lock_screen::LockScreen;
use log::Log;
use shortcuts::Shortcut;
use stage::Stage;
use std::path::Path;
use std::sync::Arc;
use tauri::{App, AppHandle, Manager, RunEvent};
use updates::Updates;

fn main() {
    opening::leave();
    if layer::another_copy_is_running() {
        return;
    }
    tauri::Builder::default()
        .register_asynchronous_uri_scheme_protocol(deskweb_core::media_files::SCHEME, |context, request, responder| {
            photos::serve(context.app_handle(), context.webview_label(), request, responder);
        })
        .setup(setup)
        .invoke_handler(tauri::generate_handler![
            settings_window::read_settings,
            settings_window::save_settings,
            settings_window::check_url,
            settings_window::reload_screen,
            settings_window::identify_screens,
            settings_window::read_status,
            settings_window::preview_format,
            settings_window::set_paused,
            settings_window::pin_interaction,
            settings_window::start_with_system,
            settings_window::find_city,
            settings_window::open_place,
            photos::read_media,
            photos::choose_media,
            themes::read_themes,
            themes::choose_theme,
            themes::close_theme,
            themes::keep_theme,
            themes::delete_theme,
            themes::use_theme,
            themes::preview_share,
            themes::share_theme,
            updates::read_updates,
            updates::check_updates,
            updates::set_automatic_updates,
            updates::install_update,
            updates::open_release,
            updates::read_news,
            settings_window::close_window,
            lock_screen::read_lock_screen,
            lock_screen::refresh_lock_screen,
            agents::read_agents,
            agents::save_agents,
            agents::new_agent_token,
            agents::set_agent_hooks,
            agents::forget_agents,
            agents::edit_agent_project,
            agents::mute_agent_session,
            agents::remove_cards,
            profiles::read_profiles,
            profiles::activate_profile,
            profiles::create_profile,
            profiles::update_profile,
            profiles::delete_profile,
            profiles::save_schedule,
            backup::read_backup,
            backup::create_backup,
            backup::show_backup,
            backup::choose_backup,
            backup::unlock_backup,
            backup::restore_backup,
            backup::undo_restore,
            backup::delete_undo,
            backup::close_backup,
            backup::save_auto_backup,
            backup::choose_auto_folder,
            widgets::read_widgets,
            widgets::add_widget,
            widgets::remove_widget,
            widgets::set_grid,
            widgets::edit_widgets,
            widgets::set_desktop_icons,
            widgets::read_widget_options,
            widgets::set_widget_options,
            widgets::open_widget_file,
            widgets::show_widget_file,
            widgets::open_widgets_folder,
            gallery::delete_widget,
            widgets::open_widget_options,
            settings_window::open_settings_at,
            settings_window::fit_window,
            gallery::read_gallery,
            gallery::refresh_gallery,
            gallery::install_widget,
            gallery::skip_widget_update,
            gallery::install_missing_widgets,
            gallery::cancel_missing_widgets,
            gallery::open_gallery_source,
            gallery::read_widget_templates,
            gallery::plan_widget_file,
            gallery::create_widget,
            gallery::choose_widget_file,
            gallery::finish_import,
            gallery::export_widget,
            accounts::read_accounts,
            accounts::read_account,
            accounts::save_account,
            accounts::remove_account,
            accounts::test_account,
            calendars::read_calendars,
            calendars::save_calendar,
            calendars::remove_calendar,
            scenes::read_wallpapers,
            scenes::refresh_wallpapers,
            scenes::install_wallpaper,
            scenes::skip_wallpaper_update,
            scenes::set_wallpaper_updates,
            scenes::remove_wallpaper,
            scenes::show_wallpaper_file,
            scenes::open_wallpapers_folder,
            scenes::open_wallpaper_source,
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

fn open_file(app: &AppHandle, path: &Path) {
    if themes::is_theme(path) { themes::open_and_show(app, path) } else { app.state::<Arc<Backups>>().open_and_show(path) }
}

/// Alguém abriu o app de novo: um arquivo de backup ou um tema, ou só os ajustes.
fn open_requested(app: &AppHandle) {
    match opening::take() {
        Some(path) => open_file(app, &path),
        None => settings_window::open(app),
    }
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
    app.manage(desk_menu::DeskMenu::default());
    app.manage(gallery::Import::default());
    gallery::watch(Arc::clone(&engine));
    location::watch(Arc::clone(&engine), Arc::clone(&log));
    scenes::watch(Arc::clone(&engine), Arc::clone(&log));
    let updates = Updates::new(Arc::clone(&engine), Arc::clone(&log), app.handle().clone());
    app.manage(Arc::clone(&updates));
    tray::install(app)?;
    updates.watch();
    let (handle, pressed_engine, failed_log) = (app.handle().clone(), Arc::clone(&engine), Arc::clone(&log));
    shortcuts::listen(
        move |shortcut| match shortcut {
            Shortcut::Interactive => pressed_engine.toggle_interactive(),
            Shortcut::Settings => settings_window::open(&handle),
        },
        move |shortcut| failed_log.write(&format!("{} não registrado: outro app pode estar usando", shortcut.display())),
    );
    let agents = Agents::new(Arc::clone(&engine), Arc::clone(&log), paths.app_config_dir()?, paths.home_dir()?);
    app.manage(Accounts::new(Arc::clone(&engine), Arc::clone(&agents), Arc::clone(&log)));
    app.manage(agents);
    app.manage(calendars::Calendars::watch(Arc::clone(&engine), Arc::clone(&log)));
    media::watch(Arc::clone(&engine), Arc::clone(&log));
    let lock_screen = LockScreen::new(app.handle().clone(), Arc::clone(&log), Arc::clone(&engine), app.path().app_config_dir()?);
    app.manage(Arc::clone(&lock_screen));
    app.manage(themes::Themes::new(&app.path().app_config_dir()?));
    let backups = Backups::new(app.handle().clone(), Arc::clone(&engine), Arc::clone(&log), &app.path().app_config_dir()?);
    let _ = app.state::<Arc<Agents>>().backups.set(Arc::clone(&backups)); // só aqui, uma vez
    app.manage(backups);
    match opening::take() {
        Some(path) => open_file(app.handle(), &path),
        None if engine.first_run || engine.with_settings(|s| s.intro_pending) => {
            // Se não gravar, `change` já anota no registro.
            let _ = engine.change(|s| s.intro_pending = true);
            settings_window::open_intro(app.handle());
        }
        None => {}
    }
    Stage::new(app.handle().clone(), log, engine, lock_screen).watch();
    Ok(())
}
