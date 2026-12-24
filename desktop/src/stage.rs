//! Uma janela por monitor, refeita quando os monitores mudam ou quando o Explorer reinicia.

use crate::bridge;
use crate::engine::Engine;
use crate::layer::{Area, Host};
use crate::log::Log;
use deskweb_core::context::Screen as PageScreen;
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tauri::{AppHandle, WebviewUrl, WebviewWindow, WebviewWindowBuilder};

const TICK: Duration = Duration::from_secs(1);

/// O padrão do wry mais `CalculateNativeWinOcclusion`: atrás dos ícones, o Chromium acha que a janela está
/// coberta e para de desenhar.
#[cfg(windows)]
const BROWSER_ARGS: &str =
    "--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection,CalculateNativeWinOcclusion";

#[derive(Clone, Debug, PartialEq)]
struct Screen {
    name: String,
    area: Area,
    scale: f64,
}

struct Placed {
    window: WebviewWindow,
    screen: Screen,
    index: usize,
}

pub struct Stage {
    app: AppHandle,
    log: Arc<Log>,
    engine: Arc<Engine>,
    placed: Mutex<Vec<Placed>>,
}

impl Stage {
    pub fn new(app: AppHandle, log: Arc<Log>, engine: Arc<Engine>) -> Arc<Self> {
        Arc::new(Self { app, log, engine, placed: Mutex::default() })
    }

    /// Leva às páginas abertas o que mudou, sem recarregar.
    pub fn refresh_pages(&self) {
        if self.engine.take_changes() {
            self.run_in_pages(|placed| self.page_context(&placed.screen, placed.index).map(|c| bridge::update(&c)));
        }
        if let Some(snapshot) = self.engine.sample_if_due() {
            self.run_in_pages(|_| bridge::system(&snapshot));
        }
    }

    fn run_in_pages(&self, script: impl Fn(&Placed) -> serde_json::Result<String>) {
        for placed in self.placed.lock().unwrap().iter() {
            let result = script(placed)
                .map_err(|e| e.to_string())
                .and_then(|script| placed.window.eval(script).map_err(|e| e.to_string()));
            if let Err(error) = result {
                self.log.write(&format!("tela {}: não atualizou: {error}", placed.index));
            }
        }
    }

    fn page_context(&self, screen: &Screen, index: usize) -> serde_json::Result<serde_json::Value> {
        self.engine.context(PageScreen { id: screen.name.clone(), name: screen.name.clone(), index })
    }

    /// Vigia numa thread própria: criar janela na thread principal, dentro de um evento, trava no Windows.
    pub fn watch(self: &Arc<Self>) {
        let stage = Arc::clone(self);
        std::thread::spawn(move || {
            let mut host: Option<Host> = None;
            let mut waiting: Option<Vec<Screen>> = None;
            let mut generation = 0;
            let mut last_error = String::new();
            loop {
                let outcome = stage.tick(&mut host, &mut waiting, &mut generation);
                let error = outcome.err().unwrap_or_default();
                // O mesmo erro a cada segundo encheria o registro.
                if !error.is_empty() && error != last_error {
                    stage.log.write(&format!("erro: {error}"));
                }
                last_error = error;
                stage.engine.fetch_weather_if_due();
                stage.refresh_pages();
                std::thread::sleep(TICK);
            }
        });
    }

    fn tick(
        &self,
        host: &mut Option<Host>,
        waiting: &mut Option<Vec<Screen>>,
        generation: &mut usize,
    ) -> Result<(), String> {
        let screens = self.screens()?;
        if screens.is_empty() {
            return Ok(()); // todos os monitores desligados: espera voltar
        }
        let host_lost = host.as_ref().is_some_and(|h| !h.is_alive());
        let current: Vec<Screen> = self.placed.lock().unwrap().iter().map(|p| p.screen.clone()).collect();

        if host.is_some() && !host_lost && screens == current {
            *waiting = None;
            return self.keep_in_place(host.as_ref().unwrap());
        }
        // Ao ligar um monitor o Windows muda a lista várias vezes: só age quando ela se repete.
        if host.is_some() && !host_lost && waiting.as_ref() != Some(&screens) {
            *waiting = Some(screens);
            return Ok(());
        }
        if host_lost {
            self.log.write("o Explorer reiniciou ou trocou a área de trabalho");
        }
        *waiting = None;
        *host = None;
        self.clear();
        let found = Host::find()?;
        self.log.write(&format!("camada: {}", found.describe()));
        *generation += 1;
        self.build(&found, screens, *generation)?;
        *host = Some(found);
        Ok(())
    }

    fn screens(&self) -> Result<Vec<Screen>, String> {
        let monitors = self.app.available_monitors().map_err(|e| e.to_string())?;
        Ok(monitors
            .iter()
            .enumerate()
            .map(|(i, m)| Screen {
                name: m.name().cloned().unwrap_or_else(|| format!("Tela {}", i + 1)),
                area: Area {
                    x: m.position().x,
                    y: m.position().y,
                    width: m.size().width as i32,
                    height: m.size().height as i32,
                },
                scale: m.scale_factor(),
            })
            .collect())
    }

    fn keep_in_place(&self, host: &Host) -> Result<(), String> {
        for placed in self.placed.lock().unwrap().iter() {
            if !host.holds(&placed.window) {
                self.log.write(&format!("tela {}: saiu do lugar, recolocando", placed.index));
                host.attach(&placed.window, placed.screen.area)?;
            }
        }
        Ok(())
    }

    fn clear(&self) {
        let old = std::mem::take(&mut *self.placed.lock().unwrap());
        for placed in old {
            // Quando o Explorer cai, o Windows já destruiu as filhas dele: falhar aqui é esperado.
            if let Err(error) = placed.window.destroy() {
                self.log.write(&format!("tela {}: já estava fechada ({error})", placed.index));
            }
        }
    }

    fn build(&self, host: &Host, screens: Vec<Screen>, generation: usize) -> Result<(), String> {
        for (i, screen) in screens.into_iter().enumerate() {
            let index = i + 1;
            self.log.write(&format!("tela {index}: {} {:?} escala {}", screen.name, screen.area, screen.scale));
            let window = self.open(&screen, index, generation).map_err(|e| e.to_string())?;
            let attached = host.attach(&window, screen.area);
            // Guarda antes de conferir o erro, para a próxima tentativa fechar esta janela.
            self.placed.lock().unwrap().push(Placed { window, screen, index });
            attached?;
        }
        Ok(())
    }

    fn open(&self, screen: &Screen, index: usize, generation: usize) -> Result<WebviewWindow, Box<dyn std::error::Error>> {
        let context = self.page_context(screen, index)?;
        let log = Arc::clone(&self.log);
        let builder = WebviewWindowBuilder::new(
            &self.app,
            format!("tela-{index}-{generation}"),
            WebviewUrl::App("index.html".into()),
        )
        .title("DeskWeb")
        .inner_size(1200.0, 700.0)
        .decorations(false)
        .shadow(false)
        .resizable(false)
        .skip_taskbar(true)
        .focused(false)
        .visible(false)
        .initialization_script(bridge::install(&context, &self.engine.snapshot())?)
        .initialization_script(include_str!("diagnostics.js"))
        .on_document_title_changed(move |_, title| {
            if let Some(report) = title.strip_prefix("deskweb: ") {
                log.write(&format!("tela {index}: {report}"));
            }
        });
        #[cfg(windows)]
        let builder = builder.additional_browser_args(BROWSER_ARGS);
        Ok(builder.build()?)
    }
}
