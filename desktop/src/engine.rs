//! Liga o núcleo ao app: ajustes, clima e métricas. Uma leitura só, para todas as telas.

mod widgets;
pub use widgets::GridChoice;

use crate::log::Log;
use crate::shortcuts::Shortcut;
use crate::texts::t;
use deskweb_core::accounts::web_links;
use deskweb_core::agenda::{AgendaEvent, CalendarFeed, CalendarSource};
use deskweb_core::agents::AgentSession;
use deskweb_core::backup::{Backup, BackupScreen};
use deskweb_core::catalog::{self, Catalog, Wallpaper};
use deskweb_core::cities::{self, City};
use deskweb_core::context::{Context, Screen};
use deskweb_core::energy::{EnergyGate, PauseReason};
use deskweb_core::gallery::{self, Gallery};
use deskweb_core::format::{FormatSettings, ResolvedFormat, SystemFormat};
use deskweb_core::http::Http;
use deskweb_core::inbox::Card;
use deskweb_core::library::Library;
use deskweb_core::location::Location;
use deskweb_core::media_files;
use deskweb_core::metrics::{Sampler, Snapshot};
use deskweb_core::now_playing::NowPlaying;
use deskweb_core::open_meteo::{self, Weather};
use deskweb_core::platform::{Denied, Platform, Power, Space};
use deskweb_core::profile_automation::{Decision, Manual, Moment, Plan, Reason, Switch, decide, plan};
use deskweb_core::profile_feed::{Command as ProfileCommand, ProfileFeed};
use deskweb_core::profiles::{ContentKind, Profile};
use deskweb_core::satellite::{self, IssService};
use deskweb_core::settings::{Settings, SettingsFile};
use deskweb_core::time::{Seconds, now};
use deskweb_core::url_input;
use deskweb_core::weather::{Cache, Coordinate, WeatherService};
use deskweb_core::widget_library::Shelf;
use deskweb_core::widgets::{Bounds, Frame, Placement};
use jiff::ZonedDateTime;
use serde_json::{Value, json};
use std::borrow::Cow;
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Condvar, Mutex};
use std::time::{Duration, SystemTime};
use tauri::Url;

const COMPILER: &str = include_str!("../ui/widget-compiler.js");
const WALLPAPERS: &str = include_str!("../ui/wallpapers.json");
const WALLPAPER_TEXTS: &str = include_str!("../ui/wallpaper-texts.json");
/// O que aparece antes de a pessoa escolher.
const FIRST_WALLPAPER: &str = "ceu-montanhas";

/// Pedido de recarregar páginas.
#[derive(Debug, PartialEq, Eq)]
pub enum Reload {
    All,
    /// Pelo id da tela.
    Screen(String),
}

struct State {
    settings: Settings,
    /// O tempo em cada cidade em uso. O primeiro é o do perfil ativo; os outros, de telas com perfil fixo.
    weather: Vec<WeatherService>,
    iss: IssService,
    gate: EnergyGate,
    /// Preferências do sistema já enviadas às páginas.
    system: SystemView,
    /// Modo interação ligado pelo menu ou pelo atalho; vale até fechar o app.
    interactive: bool,
    /// "Editar widgets": a página mostra a grade. Liga junto o modo interação.
    editing: bool,
    carrying: Option<Carry>,
    automation: Automation,
}

/// Widget arrastado para fora da tela dele, com o ponteiro sobre outra.
#[derive(PartialEq)]
struct Carry {
    instance: String,
    from: String,
    to: String,
    spot: (i64, i64),
    landing: Option<Placement>,
}

#[derive(PartialEq)]
struct SystemView {
    format: SystemFormat,
    reduced_motion: bool,
    space: Option<Space>,
    desktop_icons: bool,
}

/// Troca de perfil sozinha e reuniões (ProfileAutomationController.swift).
struct Automation {
    /// A escolha da pessoa, enquanto vale por cima das regras.
    manual: Option<Manual>,
    decision: Decision,
    /// Próximas trocas e o dia de hoje, para os widgets de perfil.
    plan: Plan,
    /// Trocas desde que o app abriu, da mais antiga para a mais nova.
    history: Vec<Switch>,
    wifi: Result<Option<String>, Denied>,
    events: Vec<AgendaEvent>,
    last: Seconds,
}

impl Automation {
    fn remember(&mut self, profile: &str, from: &str, kind: &'static str) {
        let excess = self.history.len().saturating_sub(19);
        self.history.drain(..excess);
        let at = jiff::Timestamp::now().as_millisecond() as f64;
        self.history.push(Switch { at, profile: profile.to_owned(), from: from.to_owned(), kind });
    }
}

struct Metrics {
    sampler: Sampler,
    latest: Snapshot,
    next: Seconds,
}

pub struct Engine {
    log: Arc<Log>,
    pub catalog: Catalog,
    platform: Box<dyn Platform>,
    pub http: Arc<dyn Http>,
    file: SettingsFile,
    cache: PathBuf,
    pub widgets: Shelf,
    pub gallery: Gallery,
    /// Papéis de parede da pessoa.
    pub scenes: Shelf<Wallpaper>,
    pub scene_gallery: Gallery,
    state: Mutex<State>,
    metrics: Mutex<Metrics>,
    location: Mutex<Location>,
    /// O erro é o motivo de o Windows não deixar ler.
    now_playing: Mutex<Result<Option<NowPlaying>, String>>,
    /// Sessões de agentes e avisos (agents.rs).
    board: Mutex<(Vec<AgentSession>, Vec<Card>)>,
    /// O contexto mudou e as páginas ainda não sabem.
    dirty: AtomicBool,
    reload: Mutex<Vec<Reload>>,
    /// Acorda quem espera em `wait`, para uma ação da pessoa aparecer na hora.
    wake: (Mutex<bool>, Condvar),
    /// Telas ligadas agora, a principal primeiro.
    connected: Mutex<Vec<Screen>>,
    /// A área de cada tela em que os widgets ficam, pelo id dela.
    areas: Mutex<BTreeMap<String, Bounds>>,
    /// Onde cada monitor está na mesa, em pixels, para o mapa em Telas.
    frames: Mutex<BTreeMap<String, Frame>>,
    /// Quadro clicado em "Adicionar widget aqui…": o próximo widget daquela tela tenta ir para ele.
    spot: Mutex<Option<(String, (i64, i64))>>,
    /// Próxima olhada nas pastas de fotos e as datas delas na última.
    media: Mutex<(Seconds, Vec<SystemTime>)>,
    /// Ícones dos atalhos já desenhados, pelo caminho.
    icons: Mutex<HashMap<String, Option<String>>>,
    /// `DESKWEB_TEMPO=65`: troca a condição do tempo por um código WMO, para medir a CPU das cenas.
    forced_code: Option<i64>,
    pub first_run: bool,
}

impl Engine {
    pub fn open(
        log: Arc<Log>,
        platform: Box<dyn Platform>,
        http: Arc<dyn Http>,
        config: &Path,
        cache: &Path,
    ) -> Result<Arc<Self>, Box<dyn std::error::Error>> {
        let file = SettingsFile::new(config.join("settings.json"));
        let first_run = file.is_missing();
        let settings = file.load()?;
        let system = system_view(&*platform, &settings);
        let library = Library::widgets(config);
        let catalog = Catalog::parse(WALLPAPERS)?;
        let scenes = catalog::shelf(Library::wallpapers(config), COMPILER, serde_json::from_str(WALLPAPER_TEXTS)?);
        // Antes da primeira página: senão o papel de parede da pessoa entraria depois de outro. Sem a pasta, não faz nada.
        if let Err(error) = scenes.reload() {
            log.write(&format!("papéis de parede: pasta não lida: {error}"));
        }
        let version = |w: &Arc<Wallpaper>| (w.id.clone(), w.manifest.document()["version"].as_str().unwrap_or_default().to_owned());
        let scene_gallery = Gallery::new(gallery::WALLPAPERS, &scenes.library, config.join("wallpapers-index.json"));
        let engine = Arc::new(Self {
            scene_gallery: scene_gallery.with_bundled(catalog.iter().map(version).collect()),
            scenes,
            catalog,
            state: Mutex::new(State {
                settings,
                weather: Vec::new(),
                iss: IssService::default(),
                gate: EnergyGate::default(),
                system,
                interactive: false,
                editing: false,
                carrying: None,
                automation: Automation { manual: None, decision: Decision::default(), plan: Plan::default(), history: Vec::new(), wifi: Ok(None), events: Vec::new(), last: 0 },
            }),
            metrics: Mutex::new(Metrics { sampler: Sampler::default(), latest: Snapshot::default(), next: 0 }),
            location: Mutex::default(),
            now_playing: Mutex::new(Ok(None)),
            board: Mutex::default(),
            dirty: AtomicBool::new(false),
            reload: Mutex::default(),
            wake: Default::default(),
            connected: Mutex::default(),
            areas: Mutex::default(),
            frames: Mutex::default(),
            spot: Mutex::default(),
            media: Mutex::new((0, Vec::new())),
            icons: Mutex::default(),
            forced_code: std::env::var("DESKWEB_TEMPO").ok().and_then(|c| c.parse().ok()),
            first_run,
            log,
            platform,
            http,
            file,
            cache: cache.to_owned(),
            gallery: Gallery::new(gallery::WIDGETS, &library, config.join("gallery-index.json")),
            widgets: Shelf::widgets(library, COMPILER),
        });
        engine.follow_settings(&mut engine.state.lock().unwrap());
        engine.follow_library();
        Ok(engine)
    }

    /// Os que dá para usar: os que vêm com o app e os da pessoa.
    pub fn wallpapers(&self) -> Vec<Arc<Wallpaper>> {
        self.catalog.with(&self.scenes.items())
    }

    fn active(&self, settings: &Settings) -> Option<Arc<Wallpaper>> {
        let (local, chosen) = (self.scenes.items(), settings.page.wallpaper_id.as_deref());
        let found = self.catalog.find(chosen, &local).filter(|w| Some(w.id.as_str()) == chosen);
        found.or_else(|| self.catalog.find(Some(FIRST_WALLPAPER), &local))
    }

    /// Os ajustes com a cidade onde o computador está, quando a pessoa pediu e o lugar já é conhecido.
    fn live<'a>(&self, settings: &'a Settings) -> Cow<'a, Settings> {
        let place = self.location.lock().unwrap().place.clone().filter(|_| settings.follows_location);
        let Some(place) = place else { return Cow::Borrowed(settings) };
        let mut live = settings.clone();
        let language = settings.formats.resolve(&self.platform.format()).language;
        place.apply(&mut live.page, self.active(settings).as_deref(), t(&language, "Local atual"));
        Cow::Owned(live)
    }

    pub fn set_location(&self, location: Location) {
        if std::mem::replace(&mut *self.location.lock().unwrap(), location.clone()) != location {
            self.follow_settings(&mut self.state.lock().unwrap());
            self.notify();
        }
    }

    /// Papel de parede do perfil ativo ou, com `screen`, o que vale nela.
    pub fn active_id(&self, screen: Option<&str>) -> Option<String> {
        let settings = self.with_settings(|s| screen.map_or_else(|| s.clone(), |id| s.for_screen(id)));
        self.active(&settings).map(|w| w.id.clone())
    }

    /// Os ajustes do perfil ativo e os que valem em cada tela ligada.
    fn in_use(&self, settings: &Settings) -> Vec<Settings> {
        let screens = self.connected();
        std::iter::once(settings.clone()).chain(screens.iter().map(|s| settings.for_screen(&s.id))).collect()
    }

    /// Escolhido num menu: vai para o perfil que vale na tela ou, sem ela, para o ativo.
    pub fn choose_wallpaper(&self, id: &str, screen: Option<&str>) -> Result<(), String> {
        self.change(|settings| match screen {
            None => settings.page.wallpaper_id = Some(id.to_owned()),
            Some(screen) => {
                let profile = settings.profile_on(screen).to_owned();
                settings.edit_profile(&profile, |p| {
                    p.page.wallpaper_id = Some(id.to_owned());
                    if let Some(content) = p.contents.get_mut(screen).filter(|c| c.kind == ContentKind::Media) {
                        content.kind = ContentKind::Wallpaper;
                    }
                });
            }
        })
    }

    /// Perfil fixo da tela; nada volta a seguir o ativo.
    pub fn set_screen_profile(&self, screen: &str, profile: Option<&str>) -> Result<(), String> {
        self.change(|settings| match profile {
            Some(profile) => _ = settings.pages.profiles.insert(screen.to_owned(), profile.to_owned()),
            None => _ = settings.pages.profiles.remove(screen),
        })
    }

    /// Id do perfil fixo da tela, se ela tem um.
    pub fn screen_profile(&self, screen: &str) -> Option<String> {
        self.with_settings(|s| s.fixed_profile(screen).map(|p| p.id.clone()))
    }

    /// O apelido da tela ou, sem ele, o nome do monitor.
    pub fn title(&self, screen: &Screen) -> String {
        self.with_settings(|s| s.pages.aliases.get(&screen.id).unwrap_or(&screen.name).clone())
    }

    /// O DeskWeb aparece nesta tela?
    pub fn is_shown(&self, screen: &str) -> bool {
        self.with_settings(|s| !s.for_screen(screen).pages.is_empty(screen))
    }

    pub fn frames(&self) -> BTreeMap<String, Bounds> {
        self.frames.lock().unwrap().iter().map(|(id, frame)| (id.clone(), frame.bounds)).collect()
    }

    pub fn set_frames(&self, frames: BTreeMap<String, Frame>) {
        *self.frames.lock().unwrap() = frames;
    }

    /// Muda e grava os ajustes. As páginas e a bandeja recebem na próxima passada de `Stage::watch`.
    pub fn change(&self, edit: impl FnOnce(&mut Settings)) -> Result<(), String> {
        let mut state = self.state.lock().unwrap();
        edit(&mut state.settings);
        state.interactive &= state.settings.enabled;
        state.editing &= state.settings.enabled;
        self.follow_settings(&mut state);
        state.automation.last = 0;
        self.notify();
        self.file.save(&state.settings).map_err(|error| {
            self.log.write(&format!("ajustes não gravados: {error}"));
            error.to_string()
        })
    }

    /// Tudo o que um backup pode levar.
    pub fn backup(&self) -> Result<Backup, String> {
        let connected: Vec<_> = self.connected().into_iter().map(|s| BackupScreen { id: s.id, name: s.name }).collect();
        let mut backup = Backup::new(env!("CARGO_PKG_VERSION"), now());
        backup.widgets = Some(self.widgets.library.backup().map_err(|e| e.to_string())?);
        backup.wallpapers = Some(self.scenes.library.backup().map_err(|e| e.to_string())?);
        self.with_settings(|settings| {
            backup.profiles = Some(settings.backup_profiles(&connected));
            backup.settings = Some(settings.backup());
            backup.accounts = Some(settings.accounts.clone());
            backup.calendars = Some(settings.calendars.clone());
        });
        Ok(backup)
    }

    /// Troca o que há aqui pelas partes que o backup trouxer.
    pub fn restore(&self, backup: Backup) -> Result<(), String> {
        for (library, files) in [(&self.widgets.library, &backup.widgets), (&self.scenes.library, &backup.wallpapers)] {
            files.as_ref().map_or(Ok(()), |files| library.restore(files)).map_err(|e| e.to_string())?;
        }
        self.widgets.reload().and_then(|_| self.scenes.reload()).map_err(|e| e.to_string())?;
        let connected: Vec<_> = self.connected().into_iter().map(|s| s.id).collect();
        self.change(|settings| {
            if let Some(profiles) = backup.profiles {
                settings.restore_profiles(profiles, &connected);
            }
            if let Some(accounts) = backup.accounts {
                settings.accounts = accounts;
            }
            if let Some(calendars) = backup.calendars {
                settings.calendars = calendars;
            }
            if let Some(values) = &backup.settings {
                settings.restore(values);
            }
        })
    }

    /// Lê os ajustes em uso.
    pub fn with_settings<T>(&self, read: impl FnOnce(&Settings) -> T) -> T {
        read(&self.state.lock().unwrap().settings)
    }

    /// Leva a mudança às páginas e à bandeja agora, sem esperar o próximo segundo.
    fn notify(&self) {
        self.dirty.store(true, Ordering::Release);
        self.wake_up();
    }

    fn wake_up(&self) {
        *self.wake.0.lock().unwrap() = true;
        self.wake.1.notify_all();
    }

    /// Espera `time` ou até alguém mudar algo.
    pub fn wait(&self, time: Duration) {
        let (asked, signal) = &self.wake;
        let (mut asked, _) = signal.wait_timeout_while(asked.lock().unwrap(), time, |asked| !*asked).unwrap();
        *asked = false;
    }

    /// A página está na frente dos ícones e recebe mouse e teclado.
    pub fn is_interactive(&self) -> bool {
        let State { settings, interactive, editing, .. } = &*self.state.lock().unwrap();
        settings.enabled && (*interactive || *editing || settings.interaction_pinned)
    }

    pub fn is_interaction_pinned(&self) -> bool {
        self.state.lock().unwrap().settings.interaction_pinned
    }

    /// Menu e atalho. Desativado ou sempre ligado, não há o que alternar.
    pub fn toggle_interactive(&self) {
        let mut state = self.state.lock().unwrap();
        if state.settings.enabled && !state.settings.interaction_pinned {
            state.interactive = !(state.interactive || state.editing);
            state.editing = false;
            drop(state);
            self.notify();
        }
    }

    /// Ligado pela pessoa, nada pausa enquanto ela usa a página; sempre ligado, as pausas continuam valendo.
    pub fn never_pauses(&self) -> bool {
        let state = self.state.lock().unwrap();
        state.interactive || state.editing
    }

    pub fn is_enabled(&self) -> bool {
        self.state.lock().unwrap().settings.enabled
    }

    /// Idioma em uso ("pt", "en", "es").
    pub fn language(&self) -> String {
        self.state.lock().unwrap().settings.formats.resolve(&self.platform.format()).language
    }

    /// Decide o perfil e o que muda numa reunião. Chamada a cada segundo; só trabalha a cada 30 s ou quando algo mudou.
    pub fn follow_profiles(&self) {
        const PERIOD: Seconds = 30;
        let (wants_wifi, time) = {
            let mut state = self.state.lock().unwrap();
            let time = now();
            if time.abs_diff(state.automation.last) < PERIOD {
                return;
            }
            state.automation.last = time;
            (state.settings.schedule.wants_wifi(), ZonedDateTime::now())
        };
        // Fora da trava: pergunta ao sistema.
        let wifi = if wants_wifi { self.platform.wifi_name() } else { Ok(None) };

        let mut state = self.state.lock().unwrap();
        let State { settings, automation, gate, .. } = &mut *state;
        automation.wifi = wifi;
        let Automation { manual, wifi, events, .. } = automation;
        let moment = Moment { now: &time, ssid: wifi.as_ref().ok().and_then(Option::as_deref), events };
        manual.take_if(|m| m.stretch != settings.schedule.stretch(moment.now, moment.ssid, moment.events));
        let decision = decide(&settings.schedule, &settings.profiles(), settings.active_profile(), manual.as_ref(), &moment);
        let ahead = plan(&settings.schedule, &settings.profiles(), &decision.profile, manual.as_ref(), &moment);
        if decision == automation.decision && decision.profile == settings.active_profile() && ahead == automation.plan {
            return;
        }
        automation.plan = ahead;
        gate.meeting = decision.pause;
        let profile = (decision.profile != settings.active_profile()).then(|| decision.profile.clone());
        if let Some(profile) = &profile {
            automation.remember(profile, settings.active_profile(), decision.reason.kind());
        }
        automation.decision = decision;
        drop(state);
        if let Some(profile) = profile {
            self.log.write("perfil trocado pelas regras");
            // Se não gravar, `change` já anota no registro.
            let _ = self.change(|settings| _ = settings.activate(&profile));
        }
        self.notify();
    }

    /// A pessoa (ou um agente) escolheu: vale até o trecho mudar e, numa reunião, desliga os efeitos dela.
    pub fn activate_profile(&self, id: &str) -> Result<(), String> {
        {
            let State { settings, automation, .. } = &mut *self.state.lock().unwrap();
            let ssid = automation.wifi.as_ref().ok().and_then(Option::as_deref);
            let stretch = settings.schedule.stretch(&ZonedDateTime::now(), ssid, &automation.events);
            let meeting_until = match automation.decision.reason {
                Reason::Meeting { until } => Some(until),
                _ => None,
            };
            automation.manual = Some(Manual { profile: id.to_owned(), stretch, meeting_until });
            if settings.active_profile() != id {
                automation.remember(id, settings.active_profile(), Reason::Manual.kind());
            }
        }
        self.change(|settings| _ = settings.activate(id))?;
        self.follow_profiles();
        Ok(())
    }

    /// Pedido de um widget de perfil na tela.
    pub fn follow_widget(&self, command: ProfileCommand, screen: &str) -> Result<(), String> {
        match command {
            ProfileCommand::Settings => {} // a janela é de quem recebe o pedido
            ProfileCommand::Resume => self.resume_profiles(),
            ProfileCommand::Follow => self.set_screen_profile(screen, None)?,
            ProfileCommand::Activate { id, everywhere, widget } => {
                let there = self.with_settings(|s| s.profile(&id).map(|_| s.screen_widgets(&id, screen).widgets));
                let Some(there) = there else { return Err("o perfil não existe".into()) };
                if let Some(widget) = widget.filter(|widget| there.iter().all(|w| w.widget != *widget)) {
                    self.add_widget(&widget, screen, Some(&id))?;
                }
                // Quem clicou quer ver a troca aqui: com todas as telas, o perfil fixo desta deixa de valer.
                self.set_screen_profile(screen, (!everywhere).then_some(id.as_str()))?;
                if everywhere {
                    self.activate_profile(&id)?;
                }
            }
        }
        Ok(())
    }

    /// Hora e minuto, no formato em uso, de um instante em milissegundos.
    pub fn clock(&self, milliseconds: f64) -> String {
        let format = self.with_settings(|s| self.preview_format(&s.formats));
        let pattern = if format.hour_cycle == "h12" { "%-I:%M %p" } else { "%H:%M" };
        let time = jiff::Timestamp::from_millisecond(milliseconds as i64).unwrap_or_default();
        time.to_zoned_datetime(jiff::tz::TimeZone::system()).strftime(pattern).to_string()
    }

    /// Volta a seguir as regras.
    pub fn resume_profiles(&self) {
        let automation = &mut self.state.lock().unwrap().automation;
        (automation.manual, automation.last) = (None, 0);
        self.wake_up();
    }

    /// Id e nome de cada perfil, o ativo, por que ele e se há uma escolha da pessoa por cima das regras.
    pub fn profile_menu(&self) -> (Vec<(String, String)>, String, Reason, bool) {
        let State { settings, automation, .. } = &*self.state.lock().unwrap();
        let profiles = settings.profiles().into_iter().map(|p| (p.id, p.name)).collect();
        let chosen = automation.manual.is_some() && settings.schedule.enabled;
        (profiles, settings.active_profile().to_owned(), automation.decision.reason.clone(), chosen)
    }

    /// O que a tela Perfis mostra.
    pub fn profiles_view(&self) -> serde_json::Result<Value> {
        let State { settings, automation, .. } = &*self.state.lock().unwrap();
        let profiles: Vec<Value> = settings.profiles().iter().map(Profile::to_value).collect::<Result<_, _>>()?;
        Ok(json!({
            "profiles": profiles,
            "active": settings.active_profile(),
            "schedule": settings.schedule,
            "overlaps": settings.schedule.overlaps(),
            "reason": automation.decision.reason,
            "chosen": automation.manual.is_some() && settings.schedule.enabled,
            "calendars": settings.calendars.iter().map(|c| &c.name).collect::<Vec<_>>(),
            "wifi": match &automation.wifi {
                Ok(name) => json!({ "name": name }),
                Err(Denied) => json!({ "denied": true }),
            },
        }))
    }

    /// O que a janela de ajustes mostra e edita: `profile`, ou o ativo quando ele não existe (mais).
    pub fn overview(&self, profile: Option<&str>) -> serde_json::Result<Value> {
        let profiles = self.profiles_view()?;
        let mut settings = self.state.lock().unwrap().settings.clone();
        if let Some(id) = profile {
            settings.activate(id);
        }
        let mut edited = settings.to_value()?;
        // Mudam por outros comandos; aqui, atrapalhariam a conta de "há algo para salvar".
        for key in ["profiles", "activeProfile", "profileSchedule", "agents", "accounts", "calendars", "updates"] {
            edited.as_object_mut().map(|object| object.remove(key));
        }
        let frames = self.frames();
        let connected: Vec<Value> = self
            .connected()
            .into_iter()
            .map(|s| json!({ "id": s.id, "name": s.name, "index": s.index, "frame": frames.get(&s.id) }))
            .collect();
        let wallpapers: Vec<Value> =
            self.wallpapers().iter().map(|w| json!({ "id": w.id, "manifest": w.manifest.document() })).collect();
        Ok(json!({
            "version": env!("CARGO_PKG_VERSION"),
            "settings": edited,
            "profiles": profiles,
            "editing": settings.active_profile(),
            "wallpaperId": self.active(&settings).map(|w| w.id.clone()),
            "format": self.preview_format(&settings.formats),
            "systemFormat": self.preview_format(&FormatSettings::default()),
            "wallpapers": wallpapers,
            "interactionPinned": settings.interaction_pinned,
            "shortcuts": {
                "interactive": Shortcut::Interactive.display(),
                "settings": Shortcut::Settings.display(),
            },
            "connected": connected,
        }))
    }

    pub fn preview_format(&self, formats: &FormatSettings) -> ResolvedFormat {
        formats.resolve(&self.platform.format())
    }

    /// O que muda sozinho enquanto a janela de ajustes está aberta.
    pub fn status(&self) -> Value {
        let reason = self.pause_reason().map(|r| json!({ "title": r.title(), "detail": r.detail() }));
        self.sample_if_due();
        json!({ "enabled": self.is_enabled(), "reason": reason, "system": self.snapshot(), "nowPlaying": self.now_playing_summary(), "location": *self.location.lock().unwrap() })
    }

    pub fn wants_now_playing(&self) -> bool {
        let settings = &self.state.lock().unwrap().settings;
        settings.enabled && settings.metrics.now_playing
    }

    pub fn set_now_playing(&self, playing: Result<Option<NowPlaying>, String>) {
        let mut current = self.now_playing.lock().unwrap();
        let same = match (&*current, &playing) {
            (Ok(Some(before)), Ok(Some(after))) => before.continues_in(after),
            (before, after) => before == after,
        };
        if !same {
            *current = playing;
            drop(current);
            self.notify();
        }
    }

    /// Os calendários a ler agora: para os widgets ou para as reuniões e os feriados dos perfis.
    pub fn wanted_calendars(&self) -> Vec<CalendarSource> {
        self.with_settings(|s| {
            let wanted = s.enabled && (s.metrics.calendar || s.schedule.wants_calendar(&s.profiles()));
            if wanted { s.calendars.clone() } else { Vec::new() }
        })
    }

    pub fn set_events(&self, events: Vec<AgendaEvent>) {
        let automation = &mut self.state.lock().unwrap().automation;
        if automation.events != events {
            (automation.events, automation.last) = (events, 0);
            self.notify();
        }
    }

    pub fn set_board(&self, sessions: Vec<AgentSession>, cards: Vec<Card>) {
        *self.board.lock().unwrap() = (sessions, cards);
        self.notify();
    }

    /// Telas ligadas agora, a principal primeiro.
    pub fn connected(&self) -> Vec<Screen> {
        self.connected.lock().unwrap().clone()
    }

    /// Sem a capa, que a janela de ajustes não mostra.
    fn now_playing_summary(&self) -> Value {
        match &*self.now_playing.lock().unwrap() {
            Ok(playing) => json!({ "latest": playing.clone().map(|p| NowPlaying { artwork: None, ..p }) }),
            Err(error) => json!({ "error": error }),
        }
    }

    pub fn pause_reason(&self) -> Option<PauseReason> {
        let power = self.platform.power();
        let State { gate, settings, interactive, editing, .. } = &mut *self.state.lock().unwrap();
        gate.reason(&settings.energy, power.as_ref()).filter(|_| !*interactive && !*editing)
    }

    /// "Pausar agora" e "Retomar agora": valem até fechar o app.
    pub fn set_paused(&self, paused: bool) {
        let power = self.platform.power();
        let State { gate, settings, .. } = &mut *self.state.lock().unwrap();
        if paused { gate.pause() } else { gate.resume(&settings.energy, power.as_ref()) }
        self.notify();
    }

    pub fn page_and_energy(&self) -> (f64, bool) {
        let state = self.state.lock().unwrap();
        (state.settings.page.opacity, state.settings.energy.pause_when_covered)
    }

    pub fn request_reload(&self, reload: Reload) {
        self.reload.lock().unwrap().push(reload);
        self.wake_up();
    }

    pub fn take_reloads(&self) -> Vec<Reload> {
        std::mem::take(&mut *self.reload.lock().unwrap())
    }

    /// Guarda as telas ligadas agora, a área útil delas e o nome das que ainda não conhecia, para Telas.
    pub fn set_connected(&self, screens: Vec<Screen>, areas: BTreeMap<String, Bounds>) {
        let before = std::mem::replace(&mut *self.areas.lock().unwrap(), areas.clone());
        if before != areas {
            self.notify();
        }
        let names = self.state.lock().unwrap().settings.pages.names.clone();
        let new: Vec<_> = screens.iter().filter(|s| names.get(&s.id) != Some(&s.name)).cloned().collect();
        let ids = |list: &[Screen]| list.iter().map(|s| s.id.clone()).collect::<Vec<_>>();
        let changed = {
            let mut connected = self.connected.lock().unwrap();
            let changed = ids(&connected) != ids(&screens);
            *connected = screens;
            changed
        };
        if changed {
            // Uma tela com perfil fixo pode pedir o tempo de outra cidade.
            self.follow_settings(&mut self.state.lock().unwrap());
        }
        if !new.is_empty() {
            // Se não gravar, `change` já anota no registro.
            let _ = self.change(|s| s.pages.names.extend(new.into_iter().map(|s| (s.id, s.name))));
        }
    }

    /// O site ou arquivo que a tela mostra no lugar da página padrão.
    pub fn page_url(&self, screen: &str) -> Option<Url> {
        self.with_settings(|s| s.for_screen(screen).pages.url(screen).and_then(parse_url))
    }

    pub fn find_city(&self, name: &str) -> Result<Vec<City>, String> {
        let url = cities::url(name, &self.language());
        self.http.get(&url).and_then(|body| cities::parse(&body)).map_err(|error| {
            self.log.write(&format!("busca de cidade: {error:?}"));
            format!("{error:?}")
        })
    }

    fn follow_settings(&self, state: &mut State) {
        let in_use = self.in_use(&state.settings);
        let mut places: Vec<_> = in_use.iter().take(1).map(|s| self.weather_place(s)).collect();
        for place in in_use.iter().skip(1).filter_map(|s| self.weather_place(s)) {
            if !places.contains(&Some(place)) {
                places.push(Some(place));
            }
        }
        while state.weather.len() < places.len() {
            let name = if state.weather.is_empty() { "weather.json".into() } else { format!("weather-{}.json", state.weather.len() + 1) };
            state.weather.push(WeatherService::new(Cache::new(self.cache.join(name))));
        }
        places.resize(state.weather.len(), None);
        for (service, place) in state.weather.iter_mut().zip(places) {
            service.apply(place, now());
        }
        let sky = state.settings.enabled && in_use.iter().any(|s| self.active(s).is_some_and(|w| w.is_sky()));
        state.iss.apply(sky);
    }

    /// Onde o papel de parede quer saber o tempo.
    fn weather_place(&self, settings: &Settings) -> Option<Coordinate> {
        self.active(settings).and_then(|w| w.weather_place(&self.live(settings).page))
    }

    /// O tempo na cidade da tela.
    fn weather_for(&self, state: &State, settings: &Settings) -> Option<Weather> {
        let place = self.weather_place(settings);
        let service = state.weather.iter().find(|w| place.is_some_and(|p| w.is_at(p)));
        service.or(state.weather.first())?.latest().cloned()
    }

    /// Fotos e vídeos (arquivos e pastas) que as telas podem ler.
    pub fn media_sources(&self) -> Vec<String> {
        let settings = self.with_settings(|s| s.clone());
        let of = |s: &Settings| self.active(s).map(|w| w.media_sources(s.page.wallpaper_options.as_ref())).unwrap_or_default();
        self.in_use(&settings).iter().flat_map(of).collect::<BTreeSet<_>>().into_iter().collect()
    }

    /// Entrou ou saiu um arquivo de uma pasta acompanhada desde a última vez? Olha de tempos em tempos.
    fn media_changed(&self) -> bool {
        const EVERY: Seconds = 10;
        let mut media = self.media.lock().unwrap();
        if now() < media.0 {
            return false;
        }
        let date = |path: &String| std::fs::metadata(path).ok().filter(|m| m.is_dir()).and_then(|m| m.modified().ok());
        let dates: Vec<_> = self.media_sources().iter().filter_map(date).collect();
        let changed = media.1 != dates;
        *media = (now() + EVERY, dates);
        changed
    }

    /// Põe em uso as fotos de `paths`, somadas às que a tela já mostrava: só nela, se ela tem fotos próprias, senão no
    /// perfil dela.
    pub fn use_as_background(&self, paths: &[PathBuf], screen: &str) -> Result<(), String> {
        fn add(list: &mut Vec<String>, paths: &[PathBuf]) {
            for path in paths.iter().map(|p| p.to_string_lossy().into_owned()) {
                if !list.contains(&path) {
                    list.push(path);
                }
            }
        }
        let (id, key) = media_files::WALLPAPER;
        self.change(|settings| {
            let profile = settings.profile_on(screen).to_owned();
            settings.edit_profile(&profile, |p| {
                if let Some(content) = p.contents.get_mut(screen).filter(|c| c.kind == ContentKind::Media) {
                    return add(&mut content.media, paths);
                }
                let page = &mut p.page;
                let in_use = page.wallpaper_id.as_deref() == Some(id);
                let options = page.wallpaper_options.get_or_insert_default();
                let current = options.get(key).filter(|_| in_use).cloned();
                let mut list = current.and_then(|v| serde_json::from_value(v).ok()).unwrap_or_default();
                add(&mut list, paths);
                options.insert(key.to_owned(), json!(list));
                page.wallpaper_id = Some(id.to_owned());
            });
        })
    }

    pub fn context(&self, screen: Screen) -> serde_json::Result<Value> {
        let interactive = self.is_interactive();
        let screen_id = screen.id.clone();
        let state = self.state.lock().unwrap();
        let settings = state.settings.for_screen(&screen.id);
        let widgets = self.widget_layer(&state, &settings, &screen.id);
        // Dado pessoal: uma página por URL não recebe.
        let own_page = settings.pages.url(&screen.id).is_none();
        let wallpaper = self.active(&settings).filter(|_| own_page);
        let mut weather = self.weather_for(&state, &settings);
        if let (Some(weather), Some(code)) = (&mut weather, self.forced_code) {
            weather.code = code;
        }
        let calm = state.automation.decision.calm;
        let context = Context::new(screen, &self.live(&settings), wallpaper.as_deref(), weather.as_ref(), &*self.platform);
        let (agents, inbox) = self.board.lock().unwrap().clone();
        let now_playing = self.now_playing.lock().unwrap().clone().ok().flatten().filter(|_| own_page);
        // Lida só para os perfis, a agenda não vai para a página.
        let shows_calendar = state.settings.metrics.calendar && !state.settings.calendars.is_empty();
        let calendar = widgets.is_some().then(|| CalendarFeed::new(shows_calendar, &state.automation.events));
        let accounts = widgets.is_some().then(|| web_links(&state.settings.accounts));
        let automation = &state.automation;
        let profiles = widgets.is_some().then(|| {
            let chosen = automation.manual.is_some() && state.settings.schedule.enabled;
            ProfileFeed::new(&state.settings, &screen_id, chosen, &automation.decision.reason, &automation.history, &automation.plan)
        });
        serde_json::to_value(Context { interactive, accounts, calendar, calm, iss: state.iss.latest().cloned(), now_playing, agents, inbox, widgets, profiles, ..context })
    }

    /// O papel de parede como sai na foto da tela de bloqueio; nada quando a tela mostra uma URL ou ele não serve.
    pub fn lock_screen_context(&self, screen: Screen) -> Option<Value> {
        let state = self.state.lock().unwrap();
        let own = state.settings.for_screen(&screen.id);
        if own.pages.url(&screen.id).is_some() {
            return None;
        }
        let weather = self.weather_for(&state, &own);
        let settings = self.live(&own);
        let wallpaper = self.active(&settings)?.for_lock_screen(settings.page.wallpaper_options.as_ref())?;
        let context = Context::new(screen, &settings, None, weather.as_ref(), &*self.platform);
        serde_json::to_value(Context { reduced_motion: true, wallpaper: Some(wallpaper), ..context }).ok()
    }

    pub fn power(&self) -> Option<Power> {
        self.platform.power()
    }

    pub fn snapshot(&self) -> Snapshot {
        self.metrics.lock().unwrap().latest.clone()
    }

    /// O contexto mudou desde a última pergunta? Também percebe idioma, hora, animação e mesa trocados no sistema.
    pub fn take_changes(&self) -> bool {
        let media_changed = self.media_changed();
        let mut state = self.state.lock().unwrap();
        let system = system_view(&*self.platform, &state.settings);
        let system_changed = state.system != system;
        state.system = system;
        let mut expired = false;
        for weather in &mut state.weather {
            expired |= weather.expire(now());
        }
        self.dirty.swap(false, Ordering::AcqRel) || system_changed || expired || media_changed
    }

    /// Busca o tempo numa thread própria, quando for hora.
    pub fn fetch_weather_if_due(self: &Arc<Self>) {
        let due: Vec<_> = self.state.lock().unwrap().weather.iter_mut().filter_map(|w| w.due(now())).collect();
        for place in due {
            let engine = Arc::clone(self);
            std::thread::spawn(move || engine.fetch_weather(place));
        }
    }

    fn fetch_weather(&self, place: Coordinate) {
        let url = open_meteo::url(place.latitude, place.longitude);
        let result = self.http.get(&url).and_then(|body| open_meteo::parse(&body));
        self.log.write(&match &result {
            Ok(w) => format!("clima: {}°, código {}", w.temperature, w.code),
            Err(error) => format!("clima indisponível: {error:?}"),
        });
        let mut state = self.state.lock().unwrap();
        // Trocado o lugar durante a busca, não serve mais para ninguém.
        let Some(service) = state.weather.iter_mut().find(|w| w.is_at(place)) else { return };
        let (changed, saved) = service.finish(place, result, now());
        drop(state);
        if let Err(error) = saved {
            self.log.write(&format!("clima não guardado: {error}"));
        }
        if changed {
            self.dirty.store(true, Ordering::Release);
        }
    }

    /// Busca a órbita da ISS numa thread própria, quando for hora.
    pub fn fetch_iss_if_due(self: &Arc<Self>) {
        if !self.state.lock().unwrap().iss.is_due(now()) {
            return;
        }
        let engine = Arc::clone(self);
        std::thread::spawn(move || {
            let result = engine.http.get(satellite::ISS_URL).and_then(|body| satellite::parse(&body, now()));
            engine.log.write(&match &result {
                Ok(_) => "órbita da ISS atualizada".into(),
                Err(error) => format!("órbita da ISS indisponível: {error:?}"),
            });
            if engine.state.lock().unwrap().iss.finish(result, now()) {
                engine.dirty.store(true, Ordering::Release);
            }
        });
    }

    /// O papel de parede ou algum widget mostra dados do computador?
    pub fn wants_metrics(&self) -> bool {
        let settings = self.with_settings(Settings::clone);
        if self.has_widgets(&settings) {
            return true;
        }
        // Uma página da pessoa pode ler `window.deskweb.system`.
        self.in_use(&settings).iter().any(|s| s.pages.all().next().is_some() || self.active(s).is_some_and(|w| w.uses_system()))
    }

    /// Leitura nova das métricas, quando for hora.
    pub fn sample_if_due(&self) {
        let settings = self.state.lock().unwrap().settings.metrics.clone();
        let mut metrics = self.metrics.lock().unwrap();
        let time = now();
        // A segunda condição é o relógio que voltou, ou um intervalo que ficou menor.
        if time < metrics.next && metrics.next - time <= settings.interval {
            return;
        }
        metrics.next = time + settings.interval;
        metrics.latest = metrics.sampler.sample(&settings.groups, &*self.platform, time);
    }
}

pub fn parse_url(text: &str) -> Option<Url> {
    let home = std::env::var(if cfg!(windows) { "USERPROFILE" } else { "HOME" }).ok();
    url_input::normalize(text, home.as_deref())
}

fn system_view(platform: &dyn Platform, settings: &Settings) -> SystemView {
    SystemView {
        format: platform.format(),
        reduced_motion: reduces_motion(platform, settings),
        space: platform.space(),
        desktop_icons: platform.desktop_icons(),
    }
}

fn reduces_motion(platform: &dyn Platform, settings: &Settings) -> bool {
    platform.reduced_motion() || settings.energy.reduces_motion(platform.power().as_ref())
}
