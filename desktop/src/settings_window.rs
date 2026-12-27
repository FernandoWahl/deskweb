//! Janela de ajustes e os comandos que a página dela chama (web/src/settings).

use crate::backup::Backups;
use crate::engine::{Engine, Reload, parse_url};
use crate::gallery;
use crate::log::Log;
use crate::native;
use crate::photos;
use crate::texts::t;
use crate::themes;
use deskweb_core::backup::EXTENSION;
use deskweb_core::cities::City;
use deskweb_core::format::{FormatSettings, ResolvedFormat};
use deskweb_core::settings::Settings;
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;
use tauri::{AppHandle, DragDropEvent, LogicalSize, Manager, PhysicalPosition, State, Theme, WebviewUrl, WebviewWindow, WebviewWindowBuilder, WindowEvent};

/// Janela com uma tela de `settings.html`.
#[derive(Clone, Copy)]
struct View {
    label: &'static str,
    title: &'static str,
    size: (f64, f64),
    resizable: bool,
    /// Fica por cima das outras: as que nascem do modo de edição da mesa.
    floating: bool,
    /// Tem cores próprias, sempre escuras.
    dark: bool,
}

const SETTINGS: View = View { label: "ajustes", title: "Ajustes do DeskWeb", size: (960.0, 720.0), resizable: true, floating: false, dark: false };
const NEWS: View = View { label: "novidades", title: "O que há de novo", size: (460.0, 460.0), resizable: false, floating: false, dark: false };
const INTRO: View = View { label: "apresentacao", title: "Bem-vindo ao DeskWeb", size: (880.0, 600.0), resizable: false, floating: false, dark: true };
const WIDGET_OPTIONS: View = View { label: "opcoes", title: "Opções do widget", size: (560.0, 420.0), resizable: false, floating: true, dark: false };
const PICKER: View = View { label: "adicionar", title: "Adicionar widgets", size: (560.0, 600.0), resizable: true, floating: true, dark: false };
#[cfg(test)]
pub const TITLES: [&str; 5] = [SETTINGS.title, NEWS.title, INTRO.title, WIDGET_OPTIONS.title, PICKER.title];

/// Mostra a janela, ou traz para a frente a que já está aberta.
pub fn open(app: &AppHandle) {
    open_with(app, SETTINGS, json!({}));
}

/// Abre já numa das telas do menu lateral, pelo id dela.
pub fn open_at(app: &AppHandle, pane: &str) {
    if let Some(window) = app.get_webview_window(SETTINGS.label) {
        // Só falha com a janela fechando.
        let _ = window.eval(format!("window.deskwebGo({})", json!(pane)));
    }
    open_with(app, SETTINGS, json!({ "pane": pane }));
}

/// A página relê os dados ao voltar a ser usada; isto pede o mesmo com ela já na frente.
pub fn refresh(app: &AppHandle) {
    if let Some(window) = app.get_webview_window(SETTINGS.label) {
        let _ = window.eval("window.dispatchEvent(new Event('focus'))");
    }
}

/// Um backup ou um widget solto em qualquer lugar da janela abre na tela dele.
fn follow_drops(app: &AppHandle, window: &WebviewWindow) {
    let (app, target) = (app.clone(), window.clone());
    window.on_window_event(move |event| {
        let WindowEvent::DragDrop(event) = event else { return };
        let accepts = |path: &&PathBuf| gallery::is_widget_file(path) || themes::is_theme(path) || path.extension().is_some_and(|e| e == EXTENSION);
        let hovering = matches!(event, DragDropEvent::Enter { paths, .. } if paths.iter().any(|p| accepts(&p)));
        if !matches!(event, DragDropEvent::Over { .. }) {
            let _ = target.eval(format!("document.body.classList.toggle('dropping', {hovering})"));
            let media = matches!(event, DragDropEvent::Enter { paths, .. } if paths.iter().any(|p| photos::is_accepted(p)));
            let _ = target.eval(format!("document.body.classList.toggle('dropping-media', {media})"));
        }
        if let DragDropEvent::Drop { paths, .. } = event {
            // Quem recebe é o campo de fotos e vídeos, se estiver na tela.
            let paths: Vec<_> = paths.iter().filter(|p| photos::is_accepted(p)).map(|p| p.to_string_lossy()).collect();
            let _ = target.eval(format!("window.dispatchEvent(new CustomEvent('deskweb:media', {{ detail: {} }}))", json!(paths)));
        }
        if let DragDropEvent::Drop { paths, .. } = event
            && let Some(path) = paths.iter().find(accepts).cloned()
        {
            if gallery::is_widget_file(&path) {
                return gallery::offer_import(&app, path);
            }
            if themes::is_theme(&path) {
                let app = app.clone();
                std::thread::spawn(move || themes::open_and_show(&app, &path));
                return;
            }
            // Lê o arquivo fora da thread das janelas.
            let backups = Arc::clone(&app.state::<Arc<Backups>>());
            std::thread::spawn(move || backups.open_and_show(&path));
        }
    });
}

pub fn open_news(app: &AppHandle) {
    open_with(app, NEWS, json!({}));
}

/// A primeira abertura (OnboardingController.swift); depois, pela bandeja.
pub fn open_intro(app: &AppHandle) {
    open_with(app, INTRO, json!({}));
}

/// Fechar também conta: a apresentação não volta a cada abertura.
fn finish_intro(app: &AppHandle, window: &WebviewWindow) {
    let app = app.clone();
    window.on_window_event(move |event| {
        let engine = app.state::<Arc<Engine>>();
        if matches!(event, WindowEvent::Destroyed) && engine.with_settings(|s| s.intro_pending) {
            // Se não gravar, `change` já anota no registro.
            let _ = engine.change(|s| s.intro_pending = false);
        }
    });
}

pub fn open_widget_options(app: &AppHandle, screen: &str, instance: &str) {
    open_with(app, WIDGET_OPTIONS, json!({ "screen": screen, "instance": instance }));
}

pub fn open_picker(app: &AppHandle, screen: &str) {
    open_with(app, PICKER, json!({ "screen": screen }));
}

/// `arguments` diz à página do que ela trata: a tela do menu lateral, o widget…
fn open_with(app: &AppHandle, view: View, arguments: Value) {
    let app = app.clone();
    // Criar janela na thread principal, dentro de um evento, trava no Windows.
    std::thread::spawn(move || {
        if let Err(error) = show(&app, &view, &arguments) {
            app.state::<Arc<Log>>().write(&format!("a janela {} não abriu: {error}", view.label));
        }
    });
}

fn show(app: &AppHandle, view: &View, arguments: &Value) -> tauri::Result<()> {
    let arguments = format!("window.deskwebArguments = {arguments};");
    if let Some(window) = app.get_webview_window(view.label) {
        window.eval(format!("{arguments} window.dispatchEvent(new Event('deskweb:arguments'))"))?;
        window.unminimize()?;
        return window.set_focus();
    }
    let language = app.state::<Arc<Engine>>().language();
    let (width, height) = view.size;
    let builder = WebviewWindowBuilder::new(app, view.label, WebviewUrl::App("settings.html".into()))
        .initialization_script(format!("window.deskwebView = '{}'; {arguments}", view.label))
        .title(t(&language, view.title))
        .inner_size(width, height)
        .min_inner_size(if view.floating { 360.0 } else { width.min(820.0) }, if view.floating { 200.0 } else { height.min(560.0) })
        .resizable(view.resizable)
        .maximizable(view.resizable && !view.floating)
        .minimizable(!view.floating)
        .always_on_top(view.floating)
        .theme(view.dark.then_some(Theme::Dark))
        .center();
    #[cfg(windows)]
    let builder = builder.additional_browser_args(crate::stage::BROWSER_ARGS);
    let window = builder.build()?;
    if view.label == SETTINGS.label {
        follow_drops(app, &window);
    }
    if view.label == INTRO.label {
        finish_intro(app, &window);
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

/// Número, nome e perfil no meio de cada monitor, por instantes (IdentifyScreens.swift).
#[tauri::command]
pub fn identify_screens(app: AppHandle) {
    std::thread::spawn(move || {
        let engine = app.state::<Arc<Engine>>();
        let (frames, language) = (engine.frames(), engine.language());
        let labels: Vec<_> = engine.connected().iter().map(|s| format!("identificar-{}", s.index)).collect();
        let close = || labels.iter().filter_map(|l| app.get_webview_window(l)).for_each(|w| _ = w.destroy());
        close(); // clicou de novo antes de sumir
        for (screen, label) in engine.connected().iter().zip(&labels) {
            let Some(frame) = frames.get(&screen.id) else { continue };
            let profile = engine.with_settings(|s| s.profile(s.profile_on(&screen.id)).map(|p| (p.id.clone(), p.name.clone())));
            let profile = profile.map(|(id, name)| crate::tray::profile_name(&language, &id, &name).to_owned());
            let arguments = json!({ "number": screen.index, "name": engine.title(screen), "profile": profile });
            if let Err(error) = identify(&app, label, &arguments, (frame.x + frame.width / 2.0, frame.y + frame.height / 2.0)) {
                app.state::<Arc<Log>>().write(&format!("tela {}: não se identificou: {error}", screen.index));
            }
        }
        std::thread::sleep(Duration::from_secs(3));
        close();
    });
}

fn identify(app: &AppHandle, label: &str, arguments: &Value, (x, y): (f64, f64)) -> tauri::Result<()> {
    let builder = WebviewWindowBuilder::new(app, label, WebviewUrl::App("settings.html".into()))
        .initialization_script(format!("window.deskwebView = 'identificar'; window.deskwebArguments = {arguments};"))
        .inner_size(420.0, 260.0)
        .decorations(false)
        .resizable(false)
        .skip_taskbar(true)
        .always_on_top(true)
        .focused(false)
        .visible(false);
    #[cfg(windows)]
    let builder = builder.additional_browser_args(crate::stage::BROWSER_ARGS);
    let window = builder.build()?;
    // Duas vezes: ao chegar no monitor, a escala dele muda o tamanho da janela.
    for _ in 0..2 {
        let size = window.outer_size()?;
        window.set_position(PhysicalPosition::new(x - f64::from(size.width) / 2.0, y - f64::from(size.height) / 2.0))?;
    }
    window.show()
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

/// A janela fica do tamanho do que ela mostra, sem passar da tela.
#[tauri::command(async)]
pub fn fit_window(window: WebviewWindow, height: f64) -> Result<(), String> {
    let scale = window.scale_factor().map_err(|e| e.to_string())?;
    let monitor = window.current_monitor().map_err(|e| e.to_string())?;
    let limit = monitor.map_or(height, |m| f64::from(m.work_area().size.height) / scale - 80.0);
    let width = f64::from(window.inner_size().map_err(|e| e.to_string())?.width) / scale;
    window.set_size(LogicalSize::new(width, height.min(limit).max(200.0))).map_err(|e| e.to_string())?;
    window.center().map_err(|e| e.to_string())
}

/// De uma janela pequena para uma das telas dos ajustes.
#[tauri::command(async)]
pub fn open_settings_at(app: AppHandle, pane: String) {
    open_at(&app, &pane);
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
