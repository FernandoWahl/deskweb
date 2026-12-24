//! Liga o núcleo ao app: ajustes, clima e métricas. Uma leitura só, para todas as telas.

use crate::log::Log;
use deskweb_core::catalog::{Catalog, Wallpaper};
use deskweb_core::context::{Context, Screen};
use deskweb_core::format::SystemFormat;
use deskweb_core::http::Http;
use deskweb_core::metrics::{Sampler, Snapshot};
use deskweb_core::open_meteo;
use deskweb_core::platform::Platform;
use deskweb_core::settings::{MetricGroup, Settings, SettingsFile};
use deskweb_core::time::{Seconds, now};
use deskweb_core::weather::{Cache, Coordinate, WeatherService};
use serde_json::Value;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

const WALLPAPERS: &str = include_str!("../ui/wallpapers.json");
/// O que aparece antes de a pessoa escolher.
const FIRST_WALLPAPER: &str = "ceu-montanhas";
/// Segundos entre as leituras das métricas, o padrão do Mac.
const METRICS_INTERVAL: Seconds = 2;

struct State {
    settings: Settings,
    weather: WeatherService,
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
    /// `DESKWEB_TEMPO=65`: troca a condição do tempo por um código WMO, para medir a CPU das cenas.
    forced_code: Option<i64>,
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
        let settings = file.load()?;
        let system = (platform.format(), platform.reduced_motion());
        let engine = Arc::new(Self {
            catalog: Catalog::parse(WALLPAPERS)?,
            state: Mutex::new(State { settings, weather: WeatherService::new(Cache::new(cache.join("weather.json"))), system }),
            metrics: Mutex::new(Metrics { sampler: Sampler::default(), latest: Snapshot::default(), next: 0 }),
            dirty: AtomicBool::new(false),
            forced_code: std::env::var("DESKWEB_TEMPO").ok().and_then(|c| c.parse().ok()),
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

    pub fn weather_is_on(&self) -> bool {
        let state = self.state.lock().unwrap();
        self.active(&state.settings).is_some_and(|w| w.weather_place(&state.settings.page).is_some())
    }

    /// Muda e grava os ajustes. As páginas recebem na próxima passada de `tick`.
    pub fn change(&self, edit: impl FnOnce(&mut Settings)) {
        let mut state = self.state.lock().unwrap();
        edit(&mut state.settings);
        if let Err(error) = self.file.save(&state.settings) {
            self.log.write(&format!("ajustes não gravados: {error}"));
        }
        self.follow_settings(&mut state);
        self.dirty.store(true, Ordering::Release);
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
        let system = (self.platform.format(), self.platform.reduced_motion());
        let mut state = self.state.lock().unwrap();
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

    /// Leitura nova das métricas, quando for hora e o papel de parede usar.
    pub fn sample_if_due(&self) -> Option<Snapshot> {
        if !self.active(&self.state.lock().unwrap().settings).is_some_and(Wallpaper::uses_system) {
            return None;
        }
        let mut metrics = self.metrics.lock().unwrap();
        let time = now();
        // A segunda condição é o relógio que voltou: a hora marcada não vale mais.
        if time < metrics.next && metrics.next - time <= METRICS_INTERVAL {
            return None;
        }
        metrics.next = time + METRICS_INTERVAL;
        metrics.latest = metrics.sampler.sample(&MetricGroup::ALL, &*self.platform, time);
        Some(metrics.latest.clone())
    }
}
