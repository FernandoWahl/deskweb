//! Uma janela por monitor, refeita quando os monitores mudam ou quando o Explorer reinicia.

use crate::agents::Agents;
use crate::bridge;
use crate::desk_menu;
use crate::engine::{Engine, Reload};
use crate::interaction;
use crate::layer::{self, Area, Host};
use crate::lock_screen::LockScreen;
use crate::log::Log;
use crate::messages::{self, Desk};
use crate::navigation;
use crate::photos;
use crate::texts::t;
use deskweb_core::media_files;
use deskweb_core::context::Screen as PageScreen;
use deskweb_core::query;
use deskweb_core::energy::PauseReason;
use deskweb_core::widgets::{Bounds, Frame};
use serde_json::json;
use std::collections::BTreeMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tauri::webview::NewWindowResponse;
use tauri::{AppHandle, DragDropEvent, Manager, Url, WebviewUrl, WebviewWindow, WebviewWindowBuilder, WindowEvent};

const TICK: Duration = Duration::from_secs(1);
/// Uma URL que não abriu é tentada de novo: ao ligar o PC, a rede costuma chegar depois do app.
const RETRY: Duration = Duration::from_secs(60);

/// O padrão do wry mais `CalculateNativeWinOcclusion`: atrás dos ícones, o Chromium acha que a janela está
/// coberta e para de desenhar.
/// Todas as janelas do app precisam dos mesmos argumentos: o WebView2 recusa abrir uma diferente.
#[cfg(windows)]
pub const BROWSER_ARGS: &str =
    "--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection,CalculateNativeWinOcclusion";

#[derive(Clone, Debug, PartialEq)]
struct Screen {
    id: String,
    name: String,
    /// 1 = principal
    index: usize,
    area: Area,
    scale: f64,
}

impl From<Area> for Bounds {
    fn from(area: Area) -> Self {
        Self { x: area.x.into(), y: area.y.into(), width: area.width.into(), height: area.height.into() }
    }
}

impl Screen {
    /// Ponto da página sob um ponto da área de trabalho, em pixels físicos.
    fn point(&self, (x, y): (i32, i32)) -> (f64, f64) {
        (f64::from(x - self.area.x) / self.scale, f64::from(y - self.area.y) / self.scale)
    }
}

/// O que uma tela mostra.
enum Page {
    Default,
    Url(Url),
    /// Aviso no lugar da URL que não abriu.
    Failed(Url, Instant),
}

impl Page {
    fn new(url: Option<Url>) -> Self {
        url.map_or(Self::Default, Self::Url)
    }

    fn url(&self) -> Option<&Url> {
        match self {
            Self::Default => None,
            Self::Url(url) | Self::Failed(url, _) => Some(url),
        }
    }
}

struct Placed {
    page: Page,
    /// A URL não abriu e a tela ainda não mostra o aviso.
    failed: Arc<AtomicBool>,
    window: WebviewWindow,
    screen: Screen,
    index: usize,
    paused: bool,
    opacity: f64,
    interactive: bool,
}

type Builder<'a> = WebviewWindowBuilder<'a, tauri::Wry, AppHandle>;

pub struct Stage {
    app: AppHandle,
    log: Arc<Log>,
    engine: Arc<Engine>,
    lock_screen: Arc<LockScreen>,
    placed: Mutex<Vec<Placed>>,
    /// Hora da última leitura das métricas enviada às páginas.
    sent: Mutex<Option<String>>,
}

impl Stage {
    pub fn new(app: AppHandle, log: Arc<Log>, engine: Arc<Engine>, lock_screen: Arc<LockScreen>) -> Arc<Self> {
        Arc::new(Self { app, log, engine, lock_screen, placed: Mutex::default(), sent: Mutex::default() })
    }

    /// Leva às páginas abertas o que mudou, sem recarregar.
    pub fn refresh_pages(&self) {
        if self.engine.take_changes() {
            crate::tray::refresh(&self.app);
            self.run_in_pages(|placed| self.page_context(&placed.screen, placed.index).map(|c| bridge::update(&c)));
        }
        if !self.engine.is_enabled() {
            return;
        }
        self.engine.fetch_weather_if_due();
        self.engine.fetch_iss_if_due();
        if !self.engine.wants_metrics() {
            return;
        }
        self.engine.sample_if_due();
        let snapshot = self.engine.snapshot();
        // A janela de ajustes também pede leituras: envia toda leitura nova, não só as pedidas aqui.
        let last = std::mem::replace(&mut *self.sent.lock().unwrap(), snapshot.updated_at.clone());
        if last != snapshot.updated_at {
            self.run_in_pages(|_| bridge::system(&snapshot));
        }
    }

    fn follow_lock_screen(&self, just_locked: bool) {
        let main = self.placed.lock().unwrap().iter().find(|p| p.index == 1).map(|p| {
            let screen = PageScreen { id: p.screen.id.clone(), name: p.screen.name.clone(), index: p.index };
            (screen, (p.screen.area.width as u32, p.screen.area.height as u32))
        });
        self.lock_screen.follow(main, just_locked);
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
        self.engine.context(PageScreen { id: screen.id.clone(), name: screen.name.clone(), index })
    }

    /// Vigia numa thread própria: criar janela na thread principal, dentro de um evento, trava no Windows.
    pub fn watch(self: &Arc<Self>) {
        let stage = Arc::clone(self);
        std::thread::spawn(move || {
            let mut host: Option<Host> = None;
            let mut waiting: Option<Vec<Screen>> = None;
            let mut generation = 0;
            let mut last_error = String::new();
            let mut asleep = false;
            let mut reason = None;
            loop {
                if layer::open_requested() {
                    crate::open_requested(&stage.app);
                }
                let locked = layer::session_is_locked();
                if locked != asleep {
                    asleep = locked;
                    stage.sleep(locked);
                    if locked {
                        stage.follow_lock_screen(true);
                    }
                }
                if locked {
                    stage.engine.wait(TICK);
                    continue;
                }
                stage.engine.follow_profiles();
                let outcome = stage.tick(&mut host, &mut waiting, &mut generation);
                let error = outcome.err().unwrap_or_default();
                // O mesmo erro a cada segundo encheria o registro.
                if !error.is_empty() && error != last_error {
                    stage.log.write(&format!("erro: {error}"));
                }
                last_error = error;
                let current = stage.engine.pause_reason();
                if current != reason {
                    stage.log.write(current.map_or("animando", PauseReason::title));
                    reason = current;
                    crate::tray::refresh(&stage.app);
                }
                stage.pause_pages(current.is_some());
                stage.refresh_pages();
                stage.follow_lock_screen(false);
                stage.engine.wait(TICK);
            }
        });
    }

    fn tick(
        &self,
        host: &mut Option<Host>,
        waiting: &mut Option<Vec<Screen>>,
        generation: &mut usize,
    ) -> Result<(), String> {
        let (screens, areas) = self.screens()?;
        self.engine.set_connected(
            screens.iter().map(|s| PageScreen { id: s.id.clone(), name: s.name.clone(), index: s.index }).collect(),
            areas,
        );
        self.engine.set_frames(screens.iter().map(|s| (s.id.clone(), Frame { bounds: s.area.into(), scale: s.scale })).collect());
        // "Nada" numa tela: sem janela, aparece o papel de parede do Windows.
        let connected = screens.len();
        let screens: Vec<Screen> = screens.into_iter().filter(|s| self.engine.is_shown(&s.id)).collect();
        let some_empty = screens.len() < connected;
        let reloads = self.engine.take_reloads();
        if !self.engine.is_enabled() || (screens.is_empty() && some_empty) {
            // Desligado ou sem nada em tela nenhuma: fecha as janelas, e volta a aparecer o papel de parede do Windows.
            if host.take().is_some() {
                self.clear();
                layer::restore_wallpaper();
                self.log.write("papel de parede desligado");
            }
            return Ok(());
        }
        if screens.is_empty() {
            return Ok(()); // todos os monitores desligados: espera voltar
        }
        let host_lost = host.as_ref().is_some_and(|h| !h.is_alive());
        let current: Vec<Screen> = self.placed.lock().unwrap().iter().map(|p| p.screen.clone()).collect();

        if host.is_some() && !host_lost && screens == current {
            *waiting = None;
            let host = host.as_ref().unwrap();
            self.follow_pages(host, &reloads, generation)?;
            return self.keep_in_place(host);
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
        if some_empty {
            layer::restore_wallpaper();
        }
        let found = Host::find()?;
        self.log.write(&format!("camada: {}", found.describe()));
        *generation += 1;
        self.build(&found, screens, *generation)?;
        *host = Some(found);
        Ok(())
    }

    /// As telas ligadas e a parte de cada página que a barra de tarefas não cobre.
    fn screens(&self) -> Result<(Vec<Screen>, BTreeMap<String, Bounds>), String> {
        let monitors = self.app.available_monitors().map_err(|e| e.to_string())?;
        let mut areas = BTreeMap::new();
        let mut screens: Vec<Screen> = monitors
            .iter()
            .map(|m| {
                let system_name = m.name().cloned().unwrap_or_default();
                let (id, name) = layer::monitor_identity(&system_name).unwrap_or((system_name, String::new()));
                let (work, scale) = (m.work_area(), m.scale_factor());
                let bounds = Bounds {
                    x: f64::from(work.position.x - m.position().x) / scale,
                    y: f64::from(work.position.y - m.position().y) / scale,
                    width: f64::from(work.size.width) / scale,
                    height: f64::from(work.size.height) / scale,
                };
                areas.insert(id.clone(), bounds);
                Screen {
                    id,
                    name,
                    index: 0,
                    area: Area {
                        x: m.position().x,
                        y: m.position().y,
                        width: m.size().width as i32,
                        height: m.size().height as i32,
                    },
                    scale,
                }
            })
            .collect();
        // A principal é a que começa em 0,0.
        screens.sort_by_key(|s| (s.area.x, s.area.y) != (0, 0));
        for (i, screen) in screens.iter_mut().enumerate() {
            screen.index = i + 1;
            if screen.name.is_empty() {
                screen.name = format!("{} {}", t(&self.engine.language(), "Tela"), i + 1);
            }
        }
        Ok((screens, areas))
    }

    /// Pausa todas as telas, ou só as cobertas por uma janela.
    fn pause_pages(&self, all: bool) {
        let (_, when_covered) = self.engine.page_and_energy();
        let when_covered = when_covered && !self.engine.never_pauses();
        for placed in self.placed.lock().unwrap().iter_mut() {
            let paused = all || (when_covered && layer::is_covered(placed.screen.area));
            if !all && paused != placed.paused {
                let state = if paused { "coberta, pausada" } else { "animando" };
                self.log.write(&format!("tela {}: {state}", placed.index));
            }
            // Enquanto pausada, repete: a página pode ainda estar abrindo quando chega o primeiro pedido.
            if (paused || placed.paused)
                && let Err(error) = placed.window.eval(bridge::pause(paused))
            {
                self.log.write(&format!("tela {}: não pausou: {error}", placed.index));
            }
            placed.paused = paused;
        }
    }

    /// Com a tela bloqueada ninguém vê a cena: a página escondida para de desenhar e não gasta CPU.
    fn sleep(&self, asleep: bool) {
        self.log.write(if asleep { "tela bloqueada: cena parada" } else { "tela desbloqueada" });
        for placed in self.placed.lock().unwrap().iter() {
            let webview: &tauri::Webview = placed.window.as_ref();
            if let Err(error) = if asleep { webview.hide() } else { webview.show() } {
                self.log.write(&format!("tela {}: {error}", placed.index));
            }
        }
    }

    fn keep_in_place(&self, host: &Host) -> Result<(), String> {
        let (opacity, _) = self.engine.page_and_energy();
        let interactive = self.engine.is_interactive();
        for placed in self.placed.lock().unwrap().iter_mut() {
            let switched = placed.interactive != interactive;
            let moved = !switched && !host.holds(&placed.window, interactive);
            if moved {
                self.log.write(&format!("tela {}: saiu do lugar, recolocando", placed.index));
            }
            if moved || switched || placed.opacity != opacity {
                host.attach(&placed.window, placed.screen.area, opacity, interactive)?;
                placed.opacity = opacity;
                placed.interactive = interactive;
            }
            if switched {
                self.log.write(&format!("tela {}: modo interação {}", placed.index, if interactive { "ligado" } else { "desligado" }));
                if !interactive {
                    host.release_keyboard(&placed.window)?;
                    // Texto selecionado ficaria marcado na mesa. Só falha com a janela fechando.
                    let _ = placed.window.eval("getSelection()?.removeAllRanges()");
                }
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
        for screen in screens {
            let index = screen.index;
            self.log.write(&format!("tela {index}: {} {:?} escala {}", screen.name, screen.area, screen.scale));
            let page = Page::new(self.engine.page_url(&screen.id));
            self.place(host, screen, index, page, generation, |all, placed| all.push(placed))?;
        }
        Ok(())
    }

    /// Troca só a tela cuja página mudou: outra URL, um "Recarregar", uma que não abriu ou uma nova tentativa.
    fn follow_pages(&self, host: &Host, reloads: &[Reload], generation: &mut usize) -> Result<(), String> {
        let count = self.placed.lock().unwrap().len();
        for i in 0..count {
            let (screen, index, page) = {
                let placed = &self.placed.lock().unwrap()[i];
                let url = self.engine.page_url(&placed.screen.id);
                let asked = reloads.iter().any(|r| match r {
                    Reload::All => true,
                    Reload::Screen(id) => *id == placed.screen.id,
                });
                let retry = matches!(&placed.page, Page::Failed(_, since) if since.elapsed() >= RETRY);
                let page = if asked || retry || url.as_ref() != placed.page.url() {
                    Page::new(url)
                } else if let (true, Some(url)) = (placed.failed.load(Ordering::Acquire), url) {
                    // Só o host: o resto do endereço pode ter dados da pessoa.
                    self.log.write(&format!("tela {}: {} não abriu", placed.index, url.host_str().unwrap_or("o arquivo")));
                    Page::Failed(url, Instant::now())
                } else {
                    continue;
                };
                (placed.screen.clone(), placed.index, page)
            };
            *generation += 1;
            self.place(host, screen, index, page, *generation, |all, placed| {
                let old = std::mem::replace(&mut all[i], placed);
                if let Err(error) = old.window.destroy() {
                    self.log.write(&format!("tela {index}: já estava fechada ({error})"));
                }
            })?;
        }
        Ok(())
    }

    /// Abre a página e a põe atrás dos ícones. `keep` guarda a janela.
    fn place(
        &self,
        host: &Host,
        screen: Screen,
        index: usize,
        page: Page,
        generation: usize,
        keep: impl FnOnce(&mut Vec<Placed>, Placed),
    ) -> Result<(), String> {
        let failed = Arc::new(AtomicBool::new(false));
        let window = self.open(&screen, index, &page, generation).map_err(|e| e.to_string())?;
        let (opacity, _) = self.engine.page_and_energy();
        let interactive = self.engine.is_interactive();
        let app = self.app.clone();
        let menu_window = window.clone();
        let menu_screen = screen.clone();
        let menu = move || {
            let point = layer::cursor().map_or((0.0, 0.0), |at| menu_screen.point(at));
            crate::desk_menu::popup(&app, &menu_window, &menu_screen.id, point);
        };
        let prepared = interaction::install(&window, menu).map_err(|e| e.to_string());
        let listening = if matches!(page, Page::Default) {
            let desk = Desk { app: self.app.clone(), engine: Arc::clone(&self.engine), log: Arc::clone(&self.log), screen: screen.id.clone(), window: window.clone() };
            self.follow_drops(&window, &screen);
            self.app.state::<Arc<Agents>>().windows.lock().unwrap().insert(screen.id.clone(), window.clone());
            messages::install(&window, desk).map_err(|e| e.to_string())
        } else {
            Ok(())
        };
        let attached = host.attach(&window, screen.area, opacity, interactive);
        let opened = match &page {
            Page::Url(url) => self
                .for_page(url, &screen, index)
                .map_err(tauri::Error::from)
                .and_then(|target| navigation::open(&window, &target, Arc::clone(&failed))),
            Page::Default | Page::Failed(..) => Ok(()),
        };
        // Guarda antes de conferir os erros, para a próxima tentativa fechar esta janela.
        let placed = Placed { page, failed, window, screen, index, paused: false, opacity, interactive };
        keep(&mut self.placed.lock().unwrap(), placed);
        attached?;
        prepared?;
        listening?;
        opened.map_err(|e| e.to_string())
    }

    /// Arquivos soltos na mesa viram atalhos.
    fn follow_drops(&self, window: &WebviewWindow, screen: &Screen) {
        let (engine, screen) = (Arc::clone(&self.engine), screen.clone());
        let (app, target) = (self.app.clone(), window.clone());
        window.on_window_event(move |event| {
            let WindowEvent::DragDrop(DragDropEvent::Drop { paths, position }) = event else { return };
            if engine.layout(&screen.id).is_some() && paths.iter().all(|p| media_files::is_media(&p.to_string_lossy())) {
                return desk_menu::ask_about(&app, &target, &screen.id, paths, (position.x / screen.scale, position.y / screen.scale));
            }
            if !engine.drop_files(paths, &screen.id, (position.x / screen.scale, position.y / screen.scale)) {
                crate::native::beep();
            }
        });
    }

    /// O endereço com os parâmetros `deskweb_*` de docs/API.md, no lugar dos que ele já tiver.
    fn for_page(&self, url: &Url, screen: &Screen, index: usize) -> serde_json::Result<Url> {
        self.engine.sample_if_due();
        let system = serde_json::to_value(self.engine.snapshot())?;
        let parameters = query::parameters(&self.page_context(screen, index)?, &system);
        let mut target = url.clone();
        let kept = url.query_pairs().filter(|(name, _)| !name.starts_with("deskweb_"));
        target.query_pairs_mut().clear().extend_pairs(kept).extend_pairs(parameters);
        // Espaço como no Mac: `decodeURIComponent` não entende o `+`.
        let query = target.query().unwrap_or_default().replace('+', "%20");
        target.set_query(Some(&query));
        Ok(target)
    }

    fn open(
        &self,
        screen: &Screen,
        index: usize,
        page: &Page,
        generation: usize,
    ) -> Result<WebviewWindow, Box<dyn std::error::Error>> {
        let start = match page {
            Page::Default => WebviewUrl::App("index.html".into()),
            // Em branco até `navigation` começar a vigiar: um arquivo que não existe falha na hora.
            Page::Url(_) => WebviewUrl::External(Url::parse("about:blank")?),
            Page::Failed(..) => WebviewUrl::App("error.html".into()),
        };
        let kind = if matches!(page, Page::Default) { photos::PAGE } else { "site-" };
        let builder = WebviewWindowBuilder::new(&self.app, format!("{kind}{index}-{generation}"), start)
            .title("DeskWeb")
            .inner_size(1200.0, 700.0)
            .decorations(false)
            .shadow(false)
            .resizable(false)
            .skip_taskbar(true)
            .focused(false)
            .visible(false);
        let builder = match page {
            Page::Default => {
                let log = Arc::clone(&self.log);
                self.with_bridge(builder, screen, index)?
                    .initialization_script(include_str!("diagnostics.js"))
                    // Um link clicado na página padrão abre no navegador em vez de trocar o papel de parede.
                    .on_navigation(|url| {
                        let stays = interaction::is_app_page(url);
                        if !stays {
                            interaction::open_externally(url);
                        }
                        stays
                    })
                    .on_document_title_changed(move |_, title| {
                        if let Some(report) = title.strip_prefix("deskweb: ") {
                            log.write(&format!("tela {index}: {report}"));
                        }
                    })
            }
            // Janelas novas só vão para o navegador, e com clique (interaction.rs); downloads, nunca.
            Page::Url(_) => self
                .with_bridge(builder, screen, index)?
                .on_new_window(|_, _| NewWindowResponse::Deny)
                .on_download(|_, _| false)
                // Quem decide o que fazer com um arquivo solto é o site.
                .disable_drag_drop_handler(),
            Page::Failed(url, _) => {
                let language = self.engine.language();
                let mut address = url.clone();
                address.set_query(None);
                address.set_fragment(None);
                let texts = json!({
                    "title": t(&language, "Não foi possível carregar"),
                    "address": address.as_str(),
                    "help": t(&language, "O DeskWeb tenta de novo a cada minuto. Para trocar o endereço: Ajustes › Telas."),
                });
                builder.initialization_script(format!("window.deskwebError = {texts};"))
            }
        };
        #[cfg(windows)]
        let builder = builder.additional_browser_args(BROWSER_ARGS);
        Ok(builder.build()?)
    }

    fn with_bridge<'a>(&self, builder: Builder<'a>, screen: &Screen, index: usize) -> serde_json::Result<Builder<'a>> {
        let context = self.page_context(screen, index)?;
        Ok(builder.initialization_script(bridge::install(&context, &self.engine.snapshot())?))
    }
}
