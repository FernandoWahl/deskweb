//! Fotografa o papel de parede da tela principal numa janela fora dos monitores e a usa na tela de bloqueio do Windows.

use crate::bridge;
use crate::engine::Engine;
use crate::log::Log;
use crate::native;
use deskweb_core::context::Screen;
use deskweb_core::time::{Seconds, now};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::sync::mpsc::{Sender, channel};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use std::{fs, io};
use tauri::webview::PageLoadEvent;
use tauri::{AppHandle, PhysicalPosition, PhysicalSize, State, WebviewUrl, WebviewWindow, WebviewWindowBuilder};

const TIMEOUT: Duration = Duration::from_secs(40);
/// Tempo para a cena montar, as fontes carregarem e a transição de entrada acabar.
const SETTLE: Duration = Duration::from_secs(3);
/// Longe de qualquer monitor.
const OUTSIDE: i32 = -30_000;

#[derive(Default)]
struct Photo {
    /// O que a última foto mostra: papel de parede, opções e tamanho.
    content: Option<(Value, (u32, u32))>,
    taken: Seconds,
    working: bool,
    asked: bool,
    error: Option<String>,
}

pub struct LockScreen {
    app: AppHandle,
    log: Arc<Log>,
    engine: Arc<Engine>,
    photo: Mutex<Photo>,
    /// A imagem que o Windows tinha antes; existe enquanto a tela de bloqueio é nossa.
    original: PathBuf,
}

impl LockScreen {
    pub fn new(app: AppHandle, log: Arc<Log>, engine: Arc<Engine>, folder: PathBuf) -> Arc<Self> {
        Arc::new(Self { app, log, engine, photo: Mutex::default(), original: folder.join("tela-de-bloqueio.original") })
    }

    /// Chamada a cada segundo com a tela principal. `just_locked`: o computador acabou de ser bloqueado.
    /// Tira outra foto na próxima passada.
    pub fn refresh_now(&self) {
        self.photo.lock().unwrap().asked = true;
    }

    pub fn follow(self: &Arc<Self>, screen: Option<(Screen, (u32, u32))>, just_locked: bool) {
        let settings = self.engine.with_settings(|s| s.lock_screen.clone());
        let mut photo = self.photo.lock().unwrap();
        if photo.working {
            return;
        }
        if !settings.enabled {
            if self.original.exists() {
                photo.working = true;
                self.start(|lock_screen| lock_screen.restore());
            }
            return;
        }
        let Some((screen, size)) = screen else { return };
        let Some(context) = self.engine.lock_screen_context(screen) else { return };
        let content = (json!([context["wallpaper"]["id"], context["wallpaper"]["options"]]), size);
        let changed = photo.content.as_ref() != Some(&content);
        let due = settings.is_due(photo.taken, now(), self.engine.power().as_ref());
        if changed || due || photo.asked || (just_locked && settings.refresh_on_lock) {
            photo.asked = false;
            photo.working = true;
            photo.content = Some(content);
            // Mesmo se falhar, a próxima tentativa espera o intervalo.
            photo.taken = now();
            self.start(move |lock_screen| lock_screen.take(&context, size));
        }
    }

    fn start(self: &Arc<Self>, work: impl FnOnce(&Self) -> Result<(), String> + Send + 'static) {
        let lock_screen = Arc::clone(self);
        std::thread::spawn(move || {
            let result = work(&lock_screen);
            if let Err(error) = &result {
                lock_screen.log.write(&format!("tela de bloqueio: {error}"));
            }
            let mut photo = lock_screen.photo.lock().unwrap();
            photo.error = result.err();
            photo.working = false;
        });
    }

    fn take(&self, context: &Value, size: (u32, u32)) -> Result<(), String> {
        let image = self.photograph(context, size)?;
        if !self.original.exists() {
            let folder = self.original.parent().unwrap_or(&self.original);
            let save = |image: Vec<u8>| fs::create_dir_all(folder).and_then(|()| fs::write(&self.original, image));
            native::lock_screen_image().and_then(|image| save(image).map_err(|e| e.to_string()))?;
        }
        native::set_lock_screen_image(&image)
    }

    /// Desligou: volta a imagem de antes, mesmo que isso tenha sido com o app fechado.
    fn restore(&self) -> Result<(), String> {
        let image = fs::read(&self.original).map_err(|e| e.to_string())?;
        native::set_lock_screen_image(&image)?;
        *self.photo.lock().unwrap() = Photo { working: true, ..Photo::default() };
        self.log.write("tela de bloqueio: voltou a imagem de antes");
        fs::remove_file(&self.original).or_else(|e| if e.kind() == io::ErrorKind::NotFound { Ok(()) } else { Err(e) }).map_err(|e| e.to_string())
    }

    fn photograph(&self, context: &Value, (width, height): (u32, u32)) -> Result<Vec<u8>, String> {
        let (loaded, wait) = channel();
        let window = self.open(context, loaded).map_err(|e| e.to_string())?;
        let shoot = || {
            window.set_size(PhysicalSize::new(width, height)).map_err(|e| e.to_string())?;
            window.set_position(PhysicalPosition::new(OUTSIDE, OUTSIDE)).map_err(|e| e.to_string())?;
            window.show().map_err(|e| e.to_string())?;
            wait.recv_timeout(TIMEOUT).map_err(|_| "a página não abriu".to_string())?;
            std::thread::sleep(SETTLE);
            native::capture(&window, TIMEOUT)
        };
        let image = shoot();
        // Só falha se a janela já fechou.
        let _ = window.destroy();
        image
    }

    fn open(&self, context: &Value, loaded: Sender<()>) -> Result<WebviewWindow, Box<dyn std::error::Error>> {
        let builder = WebviewWindowBuilder::new(&self.app, "foto", WebviewUrl::App("index.html".into()))
            .initialization_script(bridge::install(context, &self.engine.snapshot())?)
            .on_page_load(move |_, page| {
                if page.event() == PageLoadEvent::Finished {
                    // Quem espera já pode ter desistido.
                    let _ = loaded.send(());
                }
            })
            .decorations(false)
            .shadow(false)
            .skip_taskbar(true)
            .focused(false)
            .visible(false);
        #[cfg(windows)]
        let builder = builder.additional_browser_args(crate::stage::BROWSER_ARGS);
        Ok(builder.build()?)
    }
}

#[tauri::command]
pub fn read_lock_screen(lock_screen: State<'_, Arc<LockScreen>>) -> Value {
    let photo = lock_screen.photo.lock().unwrap();
    let ours = lock_screen.original.exists();
    json!({ "updated": ours.then_some(photo.taken * 1000).filter(|t| *t > 0), "working": photo.working, "error": photo.error })
}

#[tauri::command]
pub fn refresh_lock_screen(lock_screen: State<'_, Arc<LockScreen>>) {
    lock_screen.refresh_now();
}
