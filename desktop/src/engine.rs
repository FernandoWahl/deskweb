//! Liga o núcleo ao app: ajustes, clima e métricas. Uma leitura só, para todas as telas.

use crate::log::Log;
use deskweb_core::catalog::{Catalog, Wallpaper};
use deskweb_core::cities::{self, City};
use deskweb_core::context::{Context, Screen};
use deskweb_core::energy::{EnergyGate, PauseReason};
use deskweb_core::format::{FormatSettings, ResolvedFormat, SystemFormat};
use deskweb_core::http::Http;
use deskweb_core::metrics::{Sampler, Snapshot};
use deskweb_core::open_meteo;
use deskweb_core::platform::Platform;
use deskweb_core::settings::{Settings, SettingsFile};
use deskweb_core::time::{Seconds, now};
use deskweb_core::weather::{Cache, Coordinate, WeatherService};
use serde_json::{Value, json};
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

const WALLPAPERS: &str = include_str!("../ui/wallpapers.json");
/// O que aparece antes de a pessoa escolher.
const FIRST_WALLPAPER: &str = "ceu-montanhas";

struct State {
    settings: Settings,
    weather: WeatherService,
    gate: EnergyGate,
    /// Preferências do sistema já enviadas às páginas.
    system: (SystemFormat, bool),
}

struct Metrics {
    sampler: Sampler,
    latest: Snapshot,
    next: Seconds,
}

pub struct Engine {
    log: Arc<Log>,
    catalog: Catalog,
    platform: Box<dyn Platform>,
    http: Arc<dyn Http>,
    file: SettingsFile,
    state: Mutex<State>,
    metrics: Mutex<Metrics>,
    /// O contexto mudou e as páginas ainda não sabem.
    dirty: AtomicBool,
    /// Pedido de "Recarregar páginas".
    reload: AtomicBool,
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
        let system = (platform.format(), reduces_motion(&*platform, &settings));
        let engine = Arc::new(Self {
            catalog: Catalog::parse(WALLPAPERS)?,
            state: Mutex::new(State {
                settings,
                weather: WeatherService::new(Cache::new(cache.join("weather.json"))),
                gate: EnergyGate::default(),
                system,
            }),
            metrics: Mutex::new(Metrics { sampler: Sampler::default(), latest: Snapshot::default(), next: 0 }),
            dirty: AtomicBool::new(false),
            reload: AtomicBool::new(false),
            forced_code: std::env::var("DESKWEB_TEMPO").ok().and_then(|c| c.parse().ok()),
            first_run,
            log,
            platform,
            http,
            file,
        });
        engine.follow_settings(&mut engine.state.lock().unwrap());
        Ok(engine)
    }

    pub fn wallpapers(&self) -> impl Iterator<Item = (&str, &str)> {
        self.catalog.iter().map(|w| (w.id.as_str(), w.manifest.name.as_str()))
    }

    fn active(&self, settings: &Settings) -> Option<&Wallpaper> {
        self.catalog.find(Some(settings.page.wallpaper_id.as_deref().unwrap_or(FIRST_WALLPAPER)))
    }

    pub fn active_id(&self) -> Option<&str> {
        self.active(&self.state.lock().unwrap().settings).map(|w| w.id.as_str())
    }

    /// Muda e grava os ajustes. As páginas e a bandeja recebem na próxima passada de `Stage::watch`.
    pub fn change(&self, edit: impl FnOnce(&mut Settings)) -> Result<(), String> {
        let mut state = self.state.lock().unwrap();
        edit(&mut state.settings);
        self.follow_settings(&mut state);
        self.dirty.store(true, Ordering::Release);
        self.file.save(&state.settings).map_err(|error| {
            self.log.write(&format!("ajustes não gravados: {error}"));
            error.to_string()
        })
    }

    pub fn is_enabled(&self) -> bool {
        self.state.lock().unwrap().settings.enabled
    }

    /// Idioma em uso ("pt", "en", "es").
    pub fn language(&self) -> String {
        self.state.lock().unwrap().settings.formats.resolve(&self.platform.format()).language
    }

    /// O que a janela de ajustes mostra e edita.
    pub fn overview(&self) -> serde_json::Result<Value> {
        let settings = self.state.lock().unwrap().settings.clone();
        let wallpapers: Vec<Value> =
            self.catalog.iter().map(|w| json!({ "id": w.id, "manifest": w.manifest.document() })).collect();
        Ok(json!({
            "version": env!("CARGO_PKG_VERSION"),
            "settings": settings.to_value()?,
            "wallpaperId": self.active(&settings).map(|w| &w.id),
            "format": self.preview_format(&settings.formats),
            "systemFormat": self.preview_format(&FormatSettings::default()),
            "wallpapers": wallpapers,
        }))
    }

    pub fn preview_format(&self, formats: &FormatSettings) -> ResolvedFormat {
        formats.resolve(&self.platform.format())
    }

    /// O que muda sozinho enquanto a janela de ajustes está aberta.
    pub fn status(&self) -> Value {
        let reason = self.pause_reason().map(|r| json!({ "title": r.title(), "detail": r.detail() }));
        self.sample_if_due();
        json!({ "enabled": self.is_enabled(), "reason": reason, "system": self.snapshot() })
    }

    pub fn pause_reason(&self) -> Option<PauseReason> {
        let power = self.platform.power();
        let State { gate, settings, .. } = &mut *self.state.lock().unwrap();
        gate.reason(&settings.energy, power.as_ref())
    }

    /// "Pausar agora" e "Retomar agora": valem até fechar o app.
    pub fn set_paused(&self, paused: bool) {
        let power = self.platform.power();
        let State { gate, settings, .. } = &mut *self.state.lock().unwrap();
        if paused { gate.pause() } else { gate.resume(&settings.energy, power.as_ref()) }
        self.dirty.store(true, Ordering::Release);
    }

    pub fn page_and_energy(&self) -> (f64, bool) {
        let state = self.state.lock().unwrap();
        (state.settings.page.opacity, state.settings.energy.pause_when_covered)
    }

    pub fn request_reload(&self) {
        self.reload.store(true, Ordering::Release);
    }

    pub fn take_reload(&self) -> bool {
        self.reload.swap(false, Ordering::AcqRel)
    }

    pub fn find_city(&self, name: &str) -> Result<Vec<City>, String> {
        let url = cities::url(name, &self.language());
        self.http.get(&url).and_then(|body| cities::parse(&body)).map_err(|error| {
            self.log.write(&format!("busca de cidade: {error:?}"));
            format!("{error:?}")
        })
    }

    fn follow_settings(&self, state: &mut State) {
        let place = self.active(&state.settings).and_then(|w| w.weather_place(&state.settings.page));
        state.weather.apply(place, now());
    }

    pub fn context(&self, screen: Screen) -> serde_json::Result<Value> {
        let state = self.state.lock().unwrap();
        let wallpaper = self.active(&state.settings);
        let mut weather = state.weather.latest().cloned();
        if let (Some(weather), Some(code)) = (&mut weather, self.forced_code) {
            weather.code = code;
        }
        serde_json::to_value(Context::new(screen, &state.settings, wallpaper, weather.as_ref(), &*self.platform))
    }

    pub fn snapshot(&self) -> Snapshot {
        self.metrics.lock().unwrap().latest.clone()
    }

    /// O contexto mudou desde a última pergunta? Também percebe idioma, hora e animação trocados no sistema.
    pub fn take_changes(&self) -> bool {
        let mut state = self.state.lock().unwrap();
        let system = (self.platform.format(), reduces_motion(&*self.platform, &state.settings));
        let system_changed = state.system != system;
        state.system = system;
        let expired = state.weather.expire(now());
        self.dirty.swap(false, Ordering::AcqRel) || system_changed || expired
    }

    /// Busca o tempo numa thread própria, quando for hora.
    pub fn fetch_weather_if_due(self: &Arc<Self>) {
        let Some(place) = self.state.lock().unwrap().weather.due(now()) else { return };
        let engine = Arc::clone(self);
        std::thread::spawn(move || engine.fetch_weather(place));
    }

    fn fetch_weather(&self, place: Coordinate) {
        let url = open_meteo::url(place.latitude, place.longitude);
        let result = self.http.get(&url).and_then(|body| open_meteo::parse(&body));
        self.log.write(&match &result {
            Ok(w) => format!("clima: {}°, código {}", w.temperature, w.code),
            Err(error) => format!("clima indisponível: {error:?}"),
        });
        let (changed, saved) = self.state.lock().unwrap().weather.finish(place, result, now());
        if let Err(error) = saved {
            self.log.write(&format!("clima não guardado: {error}"));
        }
        if changed {
            self.dirty.store(true, Ordering::Release);
        }
    }

    /// O papel de parede em uso mostra dados do computador?
    pub fn wants_metrics(&self) -> bool {
        self.active(&self.state.lock().unwrap().settings).is_some_and(Wallpaper::uses_system)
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

fn reduces_motion(platform: &dyn Platform, settings: &Settings) -> bool {
    platform.reduced_motion() || settings.energy.reduces_motion(platform.power().as_ref())
}
