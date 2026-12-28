//! Menu do botão direito na mesa, no modo interação (DesktopMenu.swift): o que fazer com o widget clicado, se houver, e com
//! a mesa. O que também existe na bandeja usa os mesmos ids dela.

use crate::engine::{Engine, Reload};
use crate::lock_screen::LockScreen;
use crate::log::Log;
use crate::texts::t;
use crate::{layer, native, settings_window, tray};
use deskweb_core::desk_shortcut::{self, Kind};
use deskweb_core::widgets::{Placement, Size};
use std::ffi::OsStr;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tauri::menu::{CheckMenuItem, Menu, MenuItem, PredefinedMenuItem, Submenu};
use tauri::{AppHandle, Manager, WebviewWindow, Wry};

const PREFIX: &str = "mesa:";
/// Itens de uma pasta que cabem no menu.
const CONTENTS: usize = 60;
const NOTE: &str = "user:nota";

type Spot = Option<(i64, i64)>;

#[derive(Clone)]
enum Action {
    Options(String),
    Resize(String, Size),
    Duplicate(String),
    /// O widget e a tela para onde vai.
    Move(String, String),
    Remove(String),
    ShowFile(PathBuf),
    OpenShortcut(String),
    Open(PathBuf),
    Terminal(PathBuf),
    AddWidget(Spot),
    AddApp(Spot),
    AddFolder(Spot),
    AddNote(Spot),
    Edit,
    Reload,
    CopyImage,
    LockScreenPhoto,
    WidgetSettings,
    Background(Vec<PathBuf>),
    Shortcuts(Vec<PathBuf>, (f64, f64)),
}

/// O menu aberto por último: a tela, a janela dela e o que cada item faz.
#[derive(Default)]
pub struct DeskMenu(Mutex<Option<(String, WebviewWindow, Vec<Action>)>>);

struct Builder<'a> {
    screen: &'a str,
    app: &'a AppHandle,
    engine: Arc<Engine>,
    language: String,
    menu: Menu<Wry>,
    actions: Vec<Action>,
}

/// `point`: onde a pessoa clicou, em px da página.
pub fn popup(app: &AppHandle, window: &WebviewWindow, screen: &str, point: (f64, f64)) {
    show(app, window, screen, move |app, screen| build(app, screen, point));
}

/// Fotos e vídeos soltos na mesa: pergunta se viram o fundo ou atalhos.
pub fn ask_about(app: &AppHandle, window: &WebviewWindow, screen: &str, paths: &[PathBuf], point: (f64, f64)) {
    let paths = paths.to_vec();
    show(app, window, screen, move |app, screen| {
        let engine = Arc::clone(&app.state::<Arc<Engine>>());
        let language = engine.language();
        let mut builder = Builder { app, screen, engine, language, menu: Menu::new(app)?, actions: Vec::new() };
        builder.add("Usar como fundo", Action::Background(paths.clone()))?;
        builder.add("Pôr na mesa como atalhos", Action::Shortcuts(paths, point))?;
        builder.separator()?;
        builder.menu.append(&MenuItem::new(app, t(&builder.language, "Cancelar"), true, None::<&str>)?)?;
        Ok((builder.menu, builder.actions))
    });
}

type Built = tauri::Result<(Menu<Wry>, Vec<Action>)>;

fn show(app: &AppHandle, window: &WebviewWindow, screen: &str, build: impl FnOnce(&AppHandle, &str) -> Built + Send + 'static) {
    let (handle, window, screen) = (app.clone(), window.clone(), screen.to_owned());
    // Depois que o WebView2 terminar de avisar: o menu prende a thread enquanto está aberto.
    std::thread::spawn(move || {
        let shown = handle.clone().run_on_main_thread(move || {
            let show = || {
                let (menu, actions) = build(&handle, &screen)?;
                *handle.state::<DeskMenu>().0.lock().unwrap() = Some((screen.clone(), window.clone(), actions));
                layer::with_menu_keyboard(&window, || window.popup_menu(&menu))
            };
            if let Err(error) = show() {
                handle.state::<Arc<Log>>().write(&format!("menu da página não abriu: {error}"));
            }
        });
        // Só falha com o app fechando.
        drop(shown);
    });
}

fn build(app: &AppHandle, screen: &str, (x, y): (f64, f64)) -> Built {
    let engine = Arc::clone(&app.state::<Arc<Engine>>());
    let language = engine.language();
    let mut builder = Builder { app, screen, engine, language, menu: Menu::new(app)?, actions: Vec::new() };
    let layout = builder.engine.layout(screen);
    let hit = layout.as_ref().and_then(|(grid, items)| grid.item_at(x, y, items));
    let spot = layout.as_ref().filter(|_| hit.is_none()).and_then(|(grid, items)| {
        let cell = grid.cell_at(x, y)?;
        grid.fits(&Placement::new("", cell, Size { w: 1, h: 1 }), items).then_some(cell)
    });
    if let (Some(item), Some((grid, items))) = (hit, &layout) {
        let sizes = builder.engine.widgets.sizes().get(&item.widget).map(|limits| grid.sizes(item, limits, items)).unwrap_or_default();
        match Kind::of(&item.widget) {
            Some(kind) => builder.shortcut(item, kind, &sizes)?,
            None => builder.widget(item, &sizes)?,
        }
        builder.separator()?;
    }
    builder.desk(layout.is_some(), spot)?;
    Ok((builder.menu, builder.actions))
}

impl Builder<'_> {
    fn item(&mut self, text: &str, action: Action) -> tauri::Result<MenuItem<Wry>> {
        self.actions.push(action);
        MenuItem::with_id(self.app, format!("{PREFIX}{}", self.actions.len() - 1), text, true, None::<&str>)
    }

    fn add(&mut self, key: &str, action: Action) -> tauri::Result<()> {
        let text = t(&self.language, key).to_owned();
        let item = self.item(&text, action)?;
        self.menu.append(&item)
    }

    /// Item que a bandeja também tem.
    fn shared(&self, id: &str, key: &str) -> tauri::Result<()> {
        self.menu.append(&MenuItem::with_id(self.app, id, t(&self.language, key), true, None::<&str>)?)
    }

    fn header(&self, text: &str) -> tauri::Result<()> {
        self.menu.append(&MenuItem::new(self.app, text, false, None::<&str>)?)
    }

    fn separator(&self) -> tauri::Result<()> {
        self.menu.append(&PredefinedMenuItem::separator(self.app)?)
    }

    fn widget(&mut self, item: &Placement, sizes: &[Size]) -> tauri::Result<()> {
        let widget = self.engine.widgets.find(&item.widget);
        self.header(widget.as_ref().map_or(item.widget.as_str(), |w| w.title()))?;
        let has_options = widget.as_ref().and_then(|w| w.result.as_ref().ok()).is_some_and(|c| !c.manifest.options.is_empty());
        if has_options {
            self.add("Opções…", Action::Options(item.id.clone()))?;
        }
        self.sizes(item, sizes)?;
        self.add("Duplicar", Action::Duplicate(item.id.clone()))?;
        self.moves(item)?;
        if let Some(widget) = widget {
            let path = self.engine.widgets.library.folder.join(widget.file);
            self.add("Mostrar no Explorador", Action::ShowFile(path))?;
        }
        self.add("Remover da mesa", Action::Remove(item.id.clone()))
    }

    fn sizes(&mut self, item: &Placement, sizes: &[Size]) -> tauri::Result<()> {
        if sizes.len() < 2 {
            return Ok(());
        }
        let submenu = Submenu::new(self.app, t(&self.language, "Tamanho"), true)?;
        for size in sizes {
            let text = t(&self.language, "%lld × %lld quadros").replacen("%lld", &size.w.to_string(), 1).replacen("%lld", &size.h.to_string(), 1);
            self.actions.push(Action::Resize(item.id.clone(), *size));
            let id = format!("{PREFIX}{}", self.actions.len() - 1);
            submenu.append(&CheckMenuItem::with_id(self.app, id, text, true, *size == item.size(), None::<&str>)?)?;
        }
        self.menu.append(&submenu)
    }

    /// "Mover para" com as outras telas; nada quando só há uma.
    fn moves(&mut self, item: &Placement) -> tauri::Result<()> {
        let targets = self.engine.move_targets(&item.id, self.screen);
        if targets.is_empty() {
            return Ok(());
        }
        let submenu = Submenu::new(self.app, t(&self.language, "Mover para"), true)?;
        for (screen, title, has_room) in targets {
            // O & sublinharia a letra seguinte.
            let title = title.replace('&', "&&");
            if has_room {
                submenu.append(&self.item(&title, Action::Move(item.id.clone(), screen))?)?;
            } else {
                let text = t(&self.language, "%@ (sem espaço)").replace("%@", &title);
                submenu.append(&MenuItem::new(self.app, text, false, None::<&str>)?)?;
            }
        }
        self.menu.append(&submenu)
    }

    fn shortcut(&mut self, item: &Placement, kind: Kind, sizes: &[Size]) -> tauri::Result<()> {
        let Some(path) = desk_shortcut::path(item).map(PathBuf::from) else { return Ok(()) };
        self.header(desk_shortcut::name(&path.to_string_lossy()))?;
        if path.exists() {
            self.add("Abrir", Action::OpenShortcut(item.id.clone()))?;
            if kind == Kind::Folder {
                self.add("Abrir no Terminal", Action::Terminal(path.clone()))?;
                self.contents(&path)?;
            }
            self.add("Mostrar no Explorador", Action::ShowFile(path))?;
        } else {
            let folder = path.parent().unwrap_or(&path).display().to_string();
            self.header(&t(&self.language, "Não está mais em %@").replace("%@", &folder))?;
        }
        self.sizes(item, sizes)?;
        self.moves(item)?;
        self.add("Remover da mesa", Action::Remove(item.id.clone()))
    }

    /// Itens da pasta, sem os ocultos: um clique abre. Pasta vazia ou sem acesso, nada.
    fn contents(&mut self, folder: &Path) -> tauri::Result<()> {
        let entries = std::fs::read_dir(folder).into_iter().flatten().flatten();
        let mut paths: Vec<PathBuf> = entries.filter(|e| !is_hidden(e)).map(|e| e.path()).collect();
        paths.sort_by_key(|p| p.to_string_lossy().to_lowercase());
        if paths.is_empty() {
            return Ok(());
        }
        let submenu = Submenu::new(self.app, t(&self.language, "Conteúdo"), true)?;
        for path in paths.iter().take(CONTENTS) {
            // O & sublinharia a letra seguinte.
            let name = desk_shortcut::name(&path.to_string_lossy()).replace('&', "&&");
            submenu.append(&self.item(&name, Action::Open(path.clone()))?)?;
        }
        if let Some(more) = paths.len().checked_sub(CONTENTS).filter(|n| *n > 0) {
            submenu.append(&PredefinedMenuItem::separator(self.app)?)?;
            let text = t(&self.language, "Mais %lld no Explorador…").replace("%lld", &more.to_string());
            submenu.append(&self.item(&text, Action::Open(folder.to_owned()))?)?;
        }
        self.menu.append(&submenu)
    }

    fn desk(&mut self, has_widgets: bool, spot: Spot) -> tauri::Result<()> {
        if has_widgets {
            self.add(if spot.is_some() { "Adicionar widget aqui…" } else { "Adicionar widget…" }, Action::AddWidget(spot))?;
            self.add("Adicionar app…", Action::AddApp(spot))?;
            self.add("Adicionar pasta…", Action::AddFolder(spot))?;
            if self.engine.widgets.find(NOTE).is_some() {
                self.add("Nota rápida", Action::AddNote(spot))?;
            }
            self.actions.push(Action::Edit);
            let (id, text) = (format!("{PREFIX}{}", self.actions.len() - 1), t(&self.language, "Editar widgets"));
            self.menu.append(&CheckMenuItem::with_id(self.app, id, text, true, self.engine.is_editing(), None::<&str>)?)?;
            self.menu.append(&tray::wallpapers_menu(self.app, &self.engine, &self.language, Some(self.screen))?)?;
        }
        self.menu.append(&tray::desk_profiles_menu(self.app, &self.engine, &self.language, self.screen)?)?;
        self.separator()?;

        match self.engine.pause_reason() {
            Some(_) => self.shared("retomar", "Retomar animação")?,
            None => self.shared("pausar", "Pausar animação")?,
        }
        self.add("Recarregar esta tela", Action::Reload)?;
        if self.engine.connected().len() > 1 {
            self.shared("recarregar", "Recarregar todas as telas")?;
        }
        self.separator()?;

        self.add("Copiar imagem da mesa", Action::CopyImage)?;
        if self.engine.with_settings(|s| s.lock_screen.enabled) {
            self.add("Atualizar a foto da tela de bloqueio", Action::LockScreenPhoto)?;
        }
        if let Ok(desktop) = self.app.path().desktop_dir() {
            self.add("Abrir a pasta Área de Trabalho", Action::Open(desktop))?;
        }
        self.separator()?;

        self.add("Ajustes dos widgets…", Action::WidgetSettings)?;
        self.shared("ajustes", "Ajustes…")?;
        if !self.engine.is_interaction_pinned() {
            self.shared("interacao", "Sair do modo interação")?;
        }
        Ok(())
    }
}

#[cfg(windows)]
fn is_hidden(entry: &std::fs::DirEntry) -> bool {
    use std::os::windows::fs::MetadataExt;
    const HIDDEN: u32 = 2;
    entry.metadata().is_ok_and(|about| about.file_attributes() & HIDDEN != 0)
}

#[cfg(not(windows))]
fn is_hidden(entry: &std::fs::DirEntry) -> bool {
    entry.file_name().to_string_lossy().starts_with('.')
}

/// Devolve se o item era deste menu.
pub fn on_click(app: &AppHandle, id: &str) -> bool {
    let Some(index) = id.strip_prefix(PREFIX).and_then(|n| n.parse::<usize>().ok()) else { return false };
    let open = app.state::<DeskMenu>().0.lock().unwrap().take();
    if let Some((screen, window, actions)) = open
        && let Some(action) = actions.get(index).cloned()
    {
        let app = app.clone();
        // As janelas de arquivo, a foto e a gravação não podem prender a thread das janelas.
        std::thread::spawn(move || {
            if let Err(error) = run(&app, &screen, &window, action) {
                native::beep();
                app.state::<Arc<Log>>().write(&format!("menu da página: {error}"));
            }
        });
    }
    true
}

fn run(app: &AppHandle, screen: &str, window: &WebviewWindow, action: Action) -> Result<(), String> {
    let engine = app.state::<Arc<Engine>>();
    let had_space = |added: bool| if added { Ok(()) } else { Err("sem espaço livre".to_owned()) };
    let owner = || native::window_handle(window);
    match action {
        Action::Options(instance) => settings_window::open_widget_options(app, screen, &instance),
        Action::Resize(instance, size) => engine.resize_widget(&instance, size, screen)?,
        Action::Duplicate(instance) => had_space(engine.duplicate_widget(&instance, screen)?)?,
        Action::Move(instance, to) => had_space(engine.move_widget(&instance, screen, &to, None)?)?,
        Action::Remove(instance) => engine.remove_widget(&instance, screen, None)?,
        Action::ShowFile(path) => native::show_in_folder(&path)?,
        Action::OpenShortcut(instance) => open_shortcut(&engine, &instance, screen)?,
        Action::Open(path) => native::open(path.as_os_str())?,
        Action::Terminal(folder) => open_terminal(&folder)?,
        Action::AddWidget(spot) => {
            engine.aim(screen, spot);
            engine.set_editing(true);
            settings_window::open_picker(app, screen);
        }
        Action::AddApp(spot) => {
            let chosen = native::dialog::open_program(owner(), t(&engine.language(), "Apps"))?;
            chosen.map_or(Ok(()), |path| had_space(engine.add_shortcut(&path, screen, spot)?))?;
        }
        Action::AddFolder(spot) => {
            let chosen = native::dialog::open_folder(owner())?;
            chosen.map_or(Ok(()), |path| had_space(engine.add_shortcut(&path, screen, spot)?))?;
        }
        Action::AddNote(spot) => {
            engine.aim(screen, spot);
            let added = engine.add_widget(NOTE, screen, None)?.ok_or("sem espaço livre")?;
            settings_window::open_widget_options(app, screen, &added);
        }
        Action::Edit => engine.set_editing(!engine.is_editing()),
        Action::Reload => engine.request_reload(Reload::Screen(screen.to_owned())),
        Action::CopyImage => native::copy_image(&native::capture(window, Duration::from_secs(10))?)?,
        Action::LockScreenPhoto => app.state::<Arc<LockScreen>>().refresh_now(),
        Action::WidgetSettings => settings_window::open_at(app, "widgets"),
        Action::Background(paths) => engine.use_as_background(&paths, screen)?,
        Action::Shortcuts(paths, point) => had_space(engine.drop_files(&paths, screen, point))?,
    }
    Ok(())
}

pub fn open_shortcut(engine: &Engine, instance: &str, screen: &str) -> Result<(), String> {
    let path = engine.shortcut_path(instance, screen).ok_or("atalho sem caminho")?;
    native::open(OsStr::new(&path))
}

/// No Terminal do Windows ou, sem ele, no PowerShell.
fn open_terminal(folder: &Path) -> Result<(), String> {
    let open = |program: &str| std::process::Command::new(program).current_dir(folder).spawn();
    open("wt.exe").or_else(|_| open("powershell.exe")).map(|_| ()).map_err(|e| e.to_string())
}
