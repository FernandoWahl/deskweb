//! Ícone perto do relógio e o menu dele. O menu é refeito a cada mudança, já no idioma e com os vistos certos.

use crate::engine::{Engine, Reload};
use crate::log::Log;
use crate::{desk_menu, settings_window};
use crate::shortcuts::Shortcut;
use crate::texts::t;
use crate::updates::Updates;
use deskweb_core::profile_automation::Reason;
use deskweb_core::profiles::Profile;
use deskweb_core::settings::Settings;
use std::sync::Arc;
use tauri::menu::{CheckMenuItem, Menu, MenuEvent, MenuItem, PredefinedMenuItem, Submenu};
use tauri::tray::TrayIconBuilder;
use tauri::{App, AppHandle, Manager, Wry};

const TRAY: &str = "deskweb";
const WALLPAPER: &str = "papel:";
const PROFILE: &str = "perfil:";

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
    let enabled = engine.is_enabled();

    let reason = engine.pause_reason();
    let item = |id: &str, text: &str| MenuItem::with_id(app, id, text, true, None::<&str>);
    let menu = Menu::new(app)?;

    if let Some(version) = app.state::<Arc<Updates>>().available() {
        let text = t(&language, "Atualização disponível: %@…").replace("%@", &version);
        menu.append(&item("atualizar", &text)?)?;
        menu.append(&PredefinedMenuItem::separator(app)?)?;
    }

    // Mesma ordem do menu do Mac: estado e como mudá-lo, ações do dia a dia e, no fim, Ajustes e Sair.
    let header = match reason {
        _ if !enabled => t(&language, "DeskWeb desativado"),
        Some(reason) => t(&language, reason.title()),
        None => t(&language, "Animando"),
    };
    menu.append(&MenuItem::new(app, header, false, None::<&str>)?)?;
    let profiles_menu = profiles_menu(app, &engine, &language)?;
    if enabled {
        if reason.is_some() {
            menu.append(&item("retomar", t(&language, "Retomar agora"))?)?;
        } else {
            menu.append(&item("pausar", t(&language, "Pausar agora"))?)?;
        }
        menu.append(&item("ligar", t(&language, "Desativar"))?)?;
        menu.append(&PredefinedMenuItem::separator(app)?)?;
        menu.append(&profiles_menu)?;

        menu.append(&wallpapers_menu(app, &engine, &language)?)?;
        let pinned = engine.is_interaction_pinned();
        let title = t(&language, if pinned { "Modo interação (sempre ligado)" } else { "Modo interação" });
        // O texto depois da tabulação fica à direita, como atalho. Quem escuta as teclas é shortcuts.rs.
        let title = format!("{title}\t{}", Shortcut::Interactive.display());
        let interactive = engine.is_interactive();
        menu.append(&CheckMenuItem::with_id(app, "interacao", title, !pinned, interactive, None::<&str>)?)?;
        menu.append(&item("recarregar", t(&language, "Recarregar páginas"))?)?;
    } else {
        menu.append(&item("ligar", t(&language, "Ativar"))?)?;
        // Vale também desativado: escolhe o que aparece ao ativar.
        menu.append(&profiles_menu)?;
    }
    menu.append(&PredefinedMenuItem::separator(app)?)?;
    menu.append(&item("ajustes", &format!("{}\t{}", t(&language, "Ajustes…"), Shortcut::Settings.display()))?)?;
    menu.append(&item("novidades", t(&language, "O que há de novo…"))?)?;
    menu.append(&item("apresentacao", t(&language, "Apresentação…"))?)?;
    menu.append(&item("sair", t(&language, "Sair do DeskWeb"))?)?;
    Ok(menu)
}

/// "Perfil: Trabalho · por regra até 15:00", com todos dentro.
pub fn profiles_menu(app: &AppHandle, engine: &Engine, language: &str) -> tauri::Result<Submenu<Wry>> {
    let (profiles, active_profile, why, chosen) = engine.profile_menu();
    let mut title = String::new();
    let submenu = Submenu::new(app, "", true)?;
    let item = |id: &str, text: &str| MenuItem::with_id(app, id, text, true, None::<&str>);
    if chosen {
        submenu.append(&item("regras", t(language, "Voltar à troca automática"))?)?;
        submenu.append(&PredefinedMenuItem::separator(app)?)?;
    }
    for (id, name) in &profiles {
        let checked = *id == active_profile;
        let name = profile_name(language, id, name);
        if checked {
            title = t(language, "Perfil: %@").replace("%@", name);
        }
        submenu.append(&CheckMenuItem::with_id(app, format!("{PROFILE}{id}"), name, true, checked, None::<&str>)?)?;
    }
    submenu.append(&PredefinedMenuItem::separator(app)?)?;
    submenu.append(&item("perfis", t(language, "Gerenciar perfis…"))?)?;
    if let Some(why) = why_text(engine, language, &why) {
        title = format!("{title} · {why}");
    }
    submenu.set_text(title)?;
    Ok(submenu)
}

/// "Papel de parede", com um visto no que está em uso.
pub fn wallpapers_menu(app: &AppHandle, engine: &Engine, language: &str) -> tauri::Result<Submenu<Wry>> {
    let active = engine.active_id();
    let submenu = Submenu::new(app, t(language, "Papel de parede"), true)?;
    for wallpaper in engine.wallpapers() {
        let checked = Some(&wallpaper.id) == active.as_ref();
        let (id, name) = (format!("{WALLPAPER}{}", wallpaper.id), &wallpaper.manifest.name);
        submenu.append(&CheckMenuItem::with_id(app, id, t(language, name), true, checked, None::<&str>)?)?;
    }
    Ok(submenu)
}

/// O Padrão tem o nome traduzido até a pessoa renomear.
pub fn profile_name<'a>(language: &str, id: &str, name: &'a str) -> &'a str {
    if id == Profile::DEFAULT_ID && name == "Padrão" { t(language, "Padrão") } else { name }
}

/// Complemento do perfil no menu: "por regra até 15:00".
fn why_text(engine: &Engine, language: &str, why: &Reason) -> Option<String> {
    Some(match why {
        Reason::Manual | Reason::Fallback => return None,
        Reason::Wifi { ssid } => t(language, "no Wi-Fi %@").replace("%@", ssid),
        Reason::Rule { until } => t(language, "por regra até %@").replace("%@", &engine.clock(*until)),
        Reason::Meeting { until } => t(language, "reunião até %@").replace("%@", &engine.clock(*until)),
    })
}

fn on_click(app: &AppHandle, event: MenuEvent) {
    let engine = app.state::<Arc<Engine>>();
    match event.id().as_ref() {
        "pausar" => engine.set_paused(true),
        "retomar" => engine.set_paused(false),
        "ligar" => save(&engine, |s| s.enabled = !s.enabled),
        "interacao" => engine.toggle_interactive(),
        "recarregar" => engine.request_reload(Reload::All),
        "atualizar" => app.state::<Arc<Updates>>().open_page(),
        "novidades" => app.state::<Arc<Updates>>().show_news(),
        "apresentacao" => settings_window::open_intro(app),
        "regras" => engine.resume_profiles(),
        "perfis" => settings_window::open_at(app, "profiles"),
        "ajustes" => settings_window::open(app),
        "sair" => app.exit(0),
        id if desk_menu::on_click(app, id) => {}
        id => {
            if let Some(wallpaper) = id.strip_prefix(WALLPAPER) {
                save(&engine, |s| s.page.wallpaper_id = Some(wallpaper.to_owned()));
            } else if let Some(profile) = id.strip_prefix(PROFILE) {
                // Se não gravar, o motor já anota no registro.
                let _ = engine.activate_profile(profile);
            }
        }
    }
}

fn save(engine: &Engine, edit: impl FnOnce(&mut Settings)) {
    // Se não gravar, `change` já anota no registro; a escolha vale até o app fechar.
    let _ = engine.change(edit);
}
