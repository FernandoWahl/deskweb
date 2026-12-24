//! Órbita da ISS, para os Céus mostrarem as passagens (Satellite.swift e SatelliteMonitor.swift).
//! Vem do Celestrak: pública, sem chave, e a requisição não leva nada da pessoa.

use crate::http::FetchError;
use crate::time::{Seconds, iso};
use serde::{Deserialize, Serialize};

pub const ISS_URL: &str = "https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=tle";
/// A órbita muda pouco de um dia para o outro.
const REFRESH: Seconds = 12 * 60 * 60;
/// Depois de uma falha: ao ligar o PC, a rede costuma chegar depois do app.
const RETRY: Seconds = 15 * 60;
/// Depois disso a posição prevista erra demais: melhor não mostrar.
const STALE_AFTER: Seconds = 5 * 24 * 60 * 60;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Orbit {
    pub name: String,
    pub line1: String,
    pub line2: String,
    pub fetched: String,
}

/// Lê o formato TLE: nome (opcional), linha 1 e linha 2.
pub fn parse(body: &[u8], now: Seconds) -> Result<Orbit, FetchError> {
    let text = std::str::from_utf8(body).map_err(|_| FetchError::InvalidResponse)?;
    let lines: Vec<&str> = text.lines().map(str::trim).filter(|l| !l.is_empty()).collect();
    let first = lines.iter().position(|l| l.starts_with("1 ")).ok_or(FetchError::InvalidResponse)?;
    let (line1, line2) = (lines[first], *lines.get(first + 1).ok_or(FetchError::InvalidResponse)?);
    if !line2.starts_with("2 ") || line1.len() < 69 || line2.len() < 69 {
        return Err(FetchError::InvalidResponse);
    }
    let name = if first > 0 { lines[first - 1] } else { "ISS" };
    Ok(Orbit { name: name.into(), line1: line1.into(), line2: line2.into(), fetched: iso(now) })
}

/// Quando buscar e até quando vale. Quem busca é o app.
#[derive(Default)]
pub struct IssService {
    on: bool,
    latest: Option<(Orbit, Seconds)>,
    next: Seconds,
}

impl IssService {
    /// Só com um Céu ativo.
    pub fn apply(&mut self, on: bool) {
        self.on = on;
    }

    pub fn latest(&self) -> Option<&Orbit> {
        self.latest.as_ref().map(|(orbit, _)| orbit)
    }

    pub fn is_due(&mut self, now: Seconds) -> bool {
        // Espera maior que a máxima: o relógio voltou.
        let due = self.on && (now >= self.next || self.next > now + REFRESH);
        if due {
            self.next = now + REFRESH;
        }
        due
    }

    /// Devolve se a órbita mostrada mudou.
    pub fn finish(&mut self, result: Result<Orbit, FetchError>, now: Seconds) -> bool {
        match result {
            Ok(orbit) => {
                self.latest = Some((orbit, now));
                true
            }
            Err(_) => {
                self.next = now + RETRY;
                self.latest.take_if(|(_, fetched)| now.saturating_sub(*fetched) > STALE_AFTER).is_some()
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const TLE: &str = "ISS (ZARYA)\r\n\
        1 25544U 98067A   26357.50000000  .00016717  00000-0  10270-3 0  9000\r\n\
        2 25544  51.6400 208.9163 0006317  69.9862  25.2906 15.49560000000000\r\n";

    #[test]
    fn reads_the_three_lines() {
        let orbit = parse(TLE.as_bytes(), 1_798_038_000).unwrap();
        assert_eq!((orbit.name.as_str(), orbit.fetched.as_str()), ("ISS (ZARYA)", "2026-12-23T15:00:00Z"));
        assert!(orbit.line1.starts_with("1 25544U") && orbit.line2.starts_with("2 25544"));
        for bad in ["", "No GP data found", "1 25544U\n2 25544"] {
            assert!(parse(bad.as_bytes(), 0).is_err(), "{bad}");
        }
    }

    #[test]
    fn fetches_twice_a_day_and_keeps_the_last_one_for_some_days() {
        let mut iss = IssService::default();
        assert!(!iss.is_due(1000));
        iss.apply(true);
        assert!(iss.is_due(1000) && !iss.is_due(1001));
        assert!(iss.finish(parse(TLE.as_bytes(), 1000), 1000));
        assert!(iss.is_due(1000 + REFRESH));
        assert!(!iss.finish(Err(FetchError::InvalidResponse), 1000 + REFRESH));
        assert!(iss.latest().is_some());
        assert!(iss.is_due(1000 + REFRESH + RETRY), "tenta de novo antes das 12 h");
        assert!(iss.finish(Err(FetchError::InvalidResponse), 1001 + STALE_AFTER));
        assert!(iss.latest().is_none());
    }
}
