//! Ícone perto do relógio e o menu dele. O menu é refeito a cada mudança, já no idioma e com os vistos certos.

use crate::engine::{Engine, Reload};
use crate::log::Log;
use crate::settings_window;
use crate::texts::t;
use deskweb_core::settings::Settings;
use std::sync::Arc;
use tauri::menu::{CheckMenuItem, Menu, MenuEvent, MenuItem, PredefinedMenuItem, Submenu};
use tauri::tray::TrayIconBuilder;
use tauri::{App, AppHandle, Manager, Wry};

const TRAY: &str = "deskweb";
const WALLPAPER: &str = "papel:";

pub fn install(app: &App) -> tauri::Result<()> {
    let mut builder = TrayIconBuilder::with_id(TRAY).tooltip("DeskWeb").menu(&menu(app.handle())?);
    if let Some(icon) = app.default_window_icon() {
        builder = builder.icon(icon.clone());
    }
    builder.on_menu_event(on_click).build(app)?;
    Ok(())
}

/// Pode ser chamada de qualquer thread.
pub fn refresh(app: &AppHandle) {
    let handle = app.clone();
    let result = app.run_on_main_thread(move || {
        let updated = menu(&handle).and_then(|menu| match handle.tray_by_id(TRAY) {
            Some(tray) => tray.set_menu(Some(menu)),
            None => Ok(()),
        });
        if let Err(error) = updated {
            handle.state::<Arc<Log>>().write(&format!("menu da bandeja não atualizou: {error}"));
        }
    });
    if let Err(error) = result {
        app.state::<Arc<Log>>().write(&format!("menu da bandeja não atualizou: {error}"));
    }
}

fn menu(app: &AppHandle) -> tauri::Result<Menu<Wry>> {
    let engine = app.state::<Arc<Engine>>();
    let language = engine.language();
    let active = engine.active_id();
    let enabled = engine.is_enabled();

    let reason = engine.pause_reason();
    let item = |id: &str, text: &str| MenuItem::with_id(app, id, text, true, None::<&str>);
    let menu = Menu::new(app)?;

    // Mesma ordem do menu do Mac: estado e como mudá-lo, ações do dia a dia e, no fim, Ajustes e Sair.
    let header = match reason {
        _ if !enabled => t(&language, "DeskWeb desativado"),
        Some(reason) => t(&language, reason.title()),
        None => t(&language, "Animando"),
    };
    menu.append(&MenuItem::new(app, header, false, None::<&str>)?)?;
    if enabled {
        if reason.is_some() {
            menu.append(&item("retomar", t(&language, "Retomar agora"))?)?;
        } else {
            menu.append(&item("pausar", t(&language, "Pausar agora"))?)?;
        }
        menu.append(&item("ligar", t(&language, "Desativar"))?)?;
        menu.append(&PredefinedMenuItem::separator(app)?)?;

        let wallpapers = Submenu::new(app, t(&language, "Papel de parede"), true)?;
        for (id, name) in engine.wallpapers() {
            let checked = Some(id) == active;
            let id = format!("{WALLPAPER}{id}");
            wallpapers.append(&CheckMenuItem::with_id(app, id, t(&language, name), true, checked, None::<&str>)?)?;
        }
        menu.append(&wallpapers)?;
        menu.append(&item("recarregar", t(&language, "Recarregar páginas"))?)?;
    } else {
        menu.append(&item("ligar", t(&language, "Ativar"))?)?;
    }
    menu.append(&PredefinedMenuItem::separator(app)?)?;
    menu.append(&item("ajustes", t(&language, "Ajustes…"))?)?;
    menu.append(&item("sair", t(&language, "Sair do DeskWeb"))?)?;
    Ok(menu)
}

fn on_click(app: &AppHandle, event: MenuEvent) {
    let engine = app.state::<Arc<Engine>>();
    match event.id().as_ref() {
        "pausar" => engine.set_paused(true),
        "retomar" => engine.set_paused(false),
        "ligar" => save(&engine, |s| s.enabled = !s.enabled),
        "recarregar" => engine.request_reload(Reload::All),
        "ajustes" => settings_window::open(app),
        "sair" => app.exit(0),
        id => {
            if let Some(wallpaper) = id.strip_prefix(WALLPAPER) {
                save(&engine, |s| s.page.wallpaper_id = Some(wallpaper.to_owned()));
            }
        }
    }
}

fn save(engine: &Engine, edit: impl FnOnce(&mut Settings)) {
    // Se não gravar, `change` já anota no registro; a escolha vale até o app fechar.
    let _ = engine.change(edit);
}
