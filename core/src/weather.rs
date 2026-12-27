//! Quando buscar o tempo e até quando ele vale. Mesmas regras de `WeatherMonitor.swift` e `WeatherCache.swift`.
//! Aqui não há rede nem relógio: o app pergunta `due`, busca numa thread e devolve em `finish`.

use crate::http::FetchError;
use crate::open_meteo::Weather;
use crate::time::Seconds;
use serde::{Deserialize, Serialize};
use std::path::PathBuf;
use std::{fs, io};

/// A Open-Meteo atualiza o tempo atual nesse intervalo.
const REFRESH: Seconds = 15 * 60;
/// Espera depois de um 429.
const RATE_LIMIT_DELAY: Seconds = 60 * 60;
/// Sem atualizar por mais que isso, o tempo antigo é descartado (a cena volta ao céu limpo).
const STALE_AFTER: Seconds = 3 * 60 * 60;
/// Cerca de 1 km.
const CACHE_TOLERANCE: f64 = 0.01;

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct Coordinate {
    pub latitude: f64,
    pub longitude: f64,
}

impl Coordinate {
    fn within(self, other: Self, tolerance: f64) -> bool {
        (self.latitude - other.latitude).abs() <= tolerance && (self.longitude - other.longitude).abs() <= tolerance
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Status {
    Off,
    Loading,
    Updated(Seconds),
    Failed(FetchError),
}

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Cached {
    snapshot: Weather,
    #[serde(flatten)]
    coordinate: Coordinate,
    saved_at: Seconds,
}

/// Última leitura em disco, para o app reaberto não ficar sem clima se a Open-Meteo falhar.
pub struct Cache {
    file: PathBuf,
}

impl Cache {
    pub fn new(file: PathBuf) -> Self {
        Self { file }
    }

    /// Nada sem arquivo, com arquivo ilegível, de outro lugar, vencido ou com data no futuro (relógio alterado).
    fn load(&self, coordinate: Coordinate, now: Seconds) -> Option<Cached> {
        let cached: Cached = serde_json::from_slice(&fs::read(&self.file).ok()?).ok()?;
        let age = now.checked_sub(cached.saved_at)?;
        (age <= STALE_AFTER && cached.coordinate.within(coordinate, CACHE_TOLERANCE)).then_some(cached)
    }

    fn save(&self, cached: &Cached) -> io::Result<()> {
        crate::settings::write_atomically(&self.file, &serde_json::to_vec(cached)?)
    }
}

pub struct WeatherService {
    cache: Cache,
    target: Option<Coordinate>,
    latest: Option<Weather>,
    last_success: Seconds,
    next_fetch: Seconds,
    status: Status,
}

impl WeatherService {
    pub fn new(cache: Cache) -> Self {
        Self { cache, target: None, latest: None, last_success: 0, next_fetch: 0, status: Status::Off }
    }

    pub fn latest(&self) -> Option<&Weather> {
        self.latest.as_ref()
    }

    /// Está neste lugar?
    pub fn is_at(&self, place: Coordinate) -> bool {
        self.target.is_some_and(|t| t.within(place, 0.0001))
    }

    pub fn status(&self) -> &Status {
        &self.status
    }

    /// Liga (com o lugar), troca de lugar ou desliga (`None`). Devolve se o tempo mostrado mudou.
    pub fn apply(&mut self, target: Option<Coordinate>, now: Seconds) -> bool {
        let same = match (self.target, target) {
            (Some(old), Some(new)) => old.within(new, 0.0001),
            (None, None) => true,
            _ => false,
        };
        self.target = target;
        if same {
            return false;
        }
        let before = self.latest.take();
        let cached = target.and_then(|t| self.cache.load(t, now));
        self.last_success = cached.as_ref().map_or(0, |c| c.saved_at);
        self.latest = cached.map(|c| c.snapshot);
        self.next_fetch = now;
        self.status = if target.is_some() { Status::Loading } else { Status::Off };
        self.latest != before
    }

    /// "Atualizar agora": não espera nem o intervalo nem o 429.
    pub fn refresh_now(&mut self, now: Seconds) {
        self.next_fetch = now;
    }

    /// Lugar a buscar agora, se já for hora. Conta como busca feita: a próxima só depois do intervalo.
    pub fn due(&mut self, now: Seconds) -> Option<Coordinate> {
        let target = self.target?;
        // Espera maior que a máxima: o relógio voltou, e a hora marcada não vale mais.
        let clock_went_back = self.next_fetch > now + RATE_LIMIT_DELAY;
        if now < self.next_fetch && !clock_went_back {
            return None;
        }
        self.next_fetch = now + REFRESH;
        self.status = Status::Loading;
        Some(target)
    }

    /// Descarta a leitura vencida. Devolve se o tempo mostrado mudou.
    pub fn expire(&mut self, now: Seconds) -> bool {
        self.latest.is_some() && now.saturating_sub(self.last_success) > STALE_AFTER && self.latest.take().is_some()
    }

    /// Resultado de uma busca de `due`. Ignora a de um lugar que já foi trocado. O erro é só de gravar o cache.
    pub fn finish(
        &mut self,
        asked: Coordinate,
        result: Result<Weather, FetchError>,
        now: Seconds,
    ) -> (bool, io::Result<()>) {
        if self.target != Some(asked) {
            return (false, Ok(()));
        }
        match result {
            Ok(snapshot) => {
                let cached = Cached { snapshot, coordinate: asked, saved_at: now };
                let saved = self.cache.save(&cached);
                let changed = self.latest.as_ref() != Some(&cached.snapshot);
                self.latest = Some(cached.snapshot);
                self.last_success = now;
                self.status = Status::Updated(now);
                (changed, saved)
            }
            Err(error) => {
                if error == FetchError::RateLimited {
                    self.next_fetch = now + RATE_LIMIT_DELAY;
                }
                self.status = Status::Failed(error);
                (self.expire(now), Ok(()))
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::{TempFolder, cases};

    const SP: Coordinate = Coordinate { latitude: -23.55, longitude: -46.63 };
    const RIO: Coordinate = Coordinate { latitude: -22.91, longitude: -43.17 };
    const T0: Seconds = 1_798_000_000;

    fn sample() -> Weather {
        crate::open_meteo::parse(cases("open-meteo")[0]["response"].to_string().as_bytes()).unwrap()
    }

    fn service(folder: &TempFolder) -> WeatherService {
        WeatherService::new(Cache::new(folder.path().join("cache/weather.json")))
    }

    /// Serviço com São Paulo já lida em T0.
    fn updated(folder: &TempFolder) -> WeatherService {
        let mut s = service(folder);
        assert!(!s.apply(Some(SP), T0));
        assert_eq!(s.due(T0), Some(SP));
        let (changed, saved) = s.finish(SP, Ok(sample()), T0);
        assert!(changed);
        saved.unwrap();
        s
    }

    #[test]
    fn off_never_fetches() {
        let folder = TempFolder::new();
        let mut s = service(&folder);
        assert_eq!(s.due(T0), None);
        assert_eq!(s.status(), &Status::Off);
    }

    #[test]
    fn fetches_every_fifteen_minutes() {
        let folder = TempFolder::new();
        let mut s = updated(&folder);
        assert_eq!(s.status(), &Status::Updated(T0));
        assert_eq!(s.due(T0 + REFRESH - 1), None);
        assert_eq!(s.due(T0 + REFRESH), Some(SP));
        assert_eq!(s.due(T0 + REFRESH + 1), None, "uma busca por vez");
    }

    #[test]
    fn rate_limit_waits_an_hour_unless_asked() {
        let folder = TempFolder::new();
        let mut s = updated(&folder);
        let t = T0 + REFRESH;
        s.due(t);
        assert!(!s.finish(SP, Err(FetchError::RateLimited), t).0, "mantém a última leitura");
        assert!(s.latest().is_some());
        assert_eq!(s.due(t + REFRESH), None);
        s.refresh_now(t + REFRESH);
        assert_eq!(s.due(t + REFRESH), Some(SP));
        s.finish(SP, Err(FetchError::RateLimited), t + REFRESH).1.unwrap();
        assert_eq!(s.due(t + REFRESH + RATE_LIMIT_DELAY), Some(SP));
    }

    #[test]
    fn changing_the_city_does_not_wait_for_the_rate_limit() {
        let folder = TempFolder::new();
        let mut s = updated(&folder);
        s.finish(SP, Err(FetchError::RateLimited), T0 + 1).1.unwrap();
        assert!(s.apply(Some(RIO), T0 + 2), "o tempo de São Paulo sai da tela");
        assert_eq!(s.due(T0 + 2), Some(RIO));
    }

    #[test]
    fn old_weather_expires_after_three_hours() {
        let folder = TempFolder::new();
        let mut s = updated(&folder);
        assert!(!s.expire(T0 + STALE_AFTER));
        assert!(s.expire(T0 + STALE_AFTER + 1));
        assert!(s.latest().is_none());
        assert!(!s.expire(T0 + STALE_AFTER + 2), "só avisa uma vez");
    }

    #[test]
    fn late_answer_for_another_city_is_ignored() {
        let folder = TempFolder::new();
        let mut s = service(&folder);
        s.apply(Some(SP), T0);
        s.due(T0);
        s.apply(Some(RIO), T0);
        assert!(!s.finish(SP, Ok(sample()), T0).0);
        assert!(s.latest().is_none());
        s.apply(None, T0);
        assert!(!s.finish(RIO, Ok(sample()), T0).0);
    }

    #[test]
    fn reopening_uses_the_saved_reading() {
        let folder = TempFolder::new();
        updated(&folder);
        let mut s = service(&folder);
        assert!(s.apply(Some(SP), T0 + 60));
        assert_eq!(s.latest(), Some(&sample()));
        assert_eq!(s.due(T0 + 60), Some(SP), "busca mesmo assim");
        assert!(s.expire(T0 + STALE_AFTER + 1), "vence pela hora da leitura, não pela da abertura");
    }

    #[test]
    fn saved_reading_must_be_recent_and_from_the_same_place() {
        let folder = TempFolder::new();
        updated(&folder);
        for (place, now) in [(RIO, T0), (SP, T0 + STALE_AFTER + 1), (SP, T0 - 1)] {
            assert!(!service(&folder).apply(Some(place), now));
        }
        std::fs::write(folder.path().join("cache/weather.json"), "{").unwrap();
        assert!(!service(&folder).apply(Some(SP), T0));
    }

    #[test]
    fn clock_going_back_does_not_stop_the_updates() {
        let folder = TempFolder::new();
        let mut s = updated(&folder);
        assert_eq!(s.due(T0 - 24 * 60 * 60), Some(SP));
    }
}
