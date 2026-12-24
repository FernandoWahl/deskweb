//! Horas como segundos desde 1970: entram por parâmetro nas regras, para os testes não dependerem do relógio.

use std::time::{SystemTime, UNIX_EPOCH};

pub type Seconds = u64;

pub fn now() -> Seconds {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
}

/// "2026-12-23T15:00:00Z"
pub fn iso(seconds: Seconds) -> String {
    i64::try_from(seconds)
        .ok()
        .and_then(|s| jiff::Timestamp::from_second(s).ok())
        .map(|t| t.to_string())
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    #[test]
    fn writes_iso_8601_in_utc() {
        assert_eq!(super::iso(1_798_038_000), "2026-12-23T15:00:00Z");
        assert_eq!(super::iso(u64::MAX), "");
    }
}
