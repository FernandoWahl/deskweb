//! Pedido e resposta da Open-Meteo (https://open-meteo.com/en/docs). Mesmas regras de `Weather.swift`:
//! os dois lados leem os casos de `contract/cases/open-meteo.json`.

use crate::http::FetchError;
use serde::{Deserialize, Serialize};

/// Dias de previsão pedidos (diária e hora a hora).
const FORECAST_DAYS: u32 = 7;

/// O tempo como a página recebe em `window.deskweb.weather`. Temperaturas em °C, ventos em km/h, chuva em mm.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Weather {
    pub temperature: f64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub apparent: Option<f64>,
    /// Código WMO.
    pub code: i64,
    pub wind_speed: f64,
    pub wind_gusts: f64,
    pub is_day: bool,
    /// Choveu nas duas horas anteriores e parou (para o arco-íris).
    pub rain_recently: bool,
    /// Hora local da leitura.
    pub updated_at: String,
    /// Da hora em curso em diante.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hourly: Option<Vec<Hour>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub daily: Option<Vec<Day>>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Hour {
    /// Hora local, "aaaa-mm-ddThh:mm".
    pub time: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub temperature: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub apparent: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub code: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub precipitation_probability: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub precipitation: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub wind_speed: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub is_day: Option<bool>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Day {
    /// Data local, "aaaa-mm-dd".
    pub date: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub code: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub precipitation_probability: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub precipitation: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sunrise: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sunset: Option<String>,
}

pub fn url(latitude: f64, longitude: f64) -> String {
    let hours = FORECAST_DAYS * 24;
    // past_hours=3: as horas passadas servem para o arco-íris.
    format!(
        "https://api.open-meteo.com/v1/forecast?latitude={latitude:.4}&longitude={longitude:.4}\
         &current=temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_gusts_10m,is_day,precipitation\
         &hourly=temperature_2m,apparent_temperature,weather_code,precipitation_probability,precipitation,wind_speed_10m,is_day\
         &daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,sunrise,sunset\
         &past_hours=3&forecast_hours={hours}&forecast_days={FORECAST_DAYS}&timezone=auto"
    )
}

#[derive(Deserialize)]
struct Response {
    current: Current,
    hourly: Option<Hourly>,
    daily: Option<Daily>,
}

#[derive(Deserialize)]
struct Current {
    time: String,
    temperature_2m: f64,
    apparent_temperature: Option<f64>,
    weather_code: i64,
    wind_speed_10m: Option<f64>,
    wind_gusts_10m: Option<f64>,
    is_day: Option<i64>,
    precipitation: Option<f64>,
}

/// Uma coluna da resposta: pode faltar, ser mais curta que `time` ou ter buracos.
type Column<T> = Option<Vec<Option<T>>>;

#[derive(Deserialize)]
struct Hourly {
    time: Vec<String>,
    temperature_2m: Column<f64>,
    apparent_temperature: Column<f64>,
    weather_code: Column<i64>,
    precipitation_probability: Column<f64>,
    precipitation: Column<f64>,
    wind_speed_10m: Column<f64>,
    is_day: Column<i64>,
}

#[derive(Deserialize)]
struct Daily {
    time: Vec<String>,
    weather_code: Column<i64>,
    temperature_2m_max: Column<f64>,
    temperature_2m_min: Column<f64>,
    precipitation_probability_max: Column<f64>,
    precipitation_sum: Column<f64>,
    sunrise: Column<String>,
    sunset: Column<String>,
}

fn at<T: Clone>(column: &Column<T>, i: usize) -> Option<T> {
    column.as_ref()?.get(i)?.clone()
}

pub fn parse(body: &[u8]) -> Result<Weather, FetchError> {
    let Response { current, hourly, daily } = serde_json::from_slice(body).map_err(|_| FetchError::InvalidResponse)?;
    let raining = current.precipitation.unwrap_or(0.0) > 0.0 || is_wet(current.weather_code);
    let hour = hour_of(&current.time).to_owned();
    let wind_speed = current.wind_speed_10m.unwrap_or(0.0);
    Ok(Weather {
        temperature: current.temperature_2m,
        apparent: current.apparent_temperature,
        code: current.weather_code,
        wind_speed,
        wind_gusts: current.wind_gusts_10m.unwrap_or(wind_speed),
        is_day: current.is_day.unwrap_or(1) == 1,
        rain_recently: !raining && hourly.as_ref().is_some_and(|h| rained_before(&hour, h)),
        updated_at: current.time,
        hourly: hourly.map(|h| hours_from(&hour, &h)),
        daily: daily.map(|d| days(&d)),
    })
}

/// "2026-12-11T14" de "2026-12-11T14:15"
fn hour_of(time: &str) -> &str {
    time.get(..13).unwrap_or(time)
}

fn hours_from(hour: &str, h: &Hourly) -> Vec<Hour> {
    h.time
        .iter()
        .enumerate()
        .filter(|(_, time)| hour_of(time) >= hour)
        .map(|(i, time)| Hour {
            time: time.clone(),
            temperature: at(&h.temperature_2m, i),
            apparent: at(&h.apparent_temperature, i),
            code: at(&h.weather_code, i),
            precipitation_probability: at(&h.precipitation_probability, i),
            precipitation: at(&h.precipitation, i),
            wind_speed: at(&h.wind_speed_10m, i),
            is_day: at(&h.is_day, i).map(|v| v == 1),
        })
        .collect()
}

fn days(d: &Daily) -> Vec<Day> {
    d.time
        .iter()
        .enumerate()
        .map(|(i, date)| Day {
            date: date.clone(),
            code: at(&d.weather_code, i),
            max: at(&d.temperature_2m_max, i),
            min: at(&d.temperature_2m_min, i),
            precipitation_probability: at(&d.precipitation_probability_max, i),
            precipitation: at(&d.precipitation_sum, i),
            sunrise: at(&d.sunrise, i),
            sunset: at(&d.sunset, i),
        })
        .collect()
}

/// Garoa, chuva, pancadas e tempestade. Neve não conta.
fn is_wet(code: i64) -> bool {
    matches!(code, 51..=67 | 80..=82 | 95..=99)
}

/// Chuva (≥ 0,1 mm) em alguma das duas horas cheias antes de `hour`.
fn rained_before(hour: &str, h: &Hourly) -> bool {
    let Some(precipitation) = &h.precipitation else { return false };
    let past: Vec<f64> = h
        .time
        .iter()
        .zip(precipitation)
        .filter(|(time, _)| hour_of(time) < hour)
        .map(|(_, mm)| mm.unwrap_or(0.0))
        .collect();
    past.iter().rev().take(2).any(|mm| *mm >= 0.1)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::{cases, normalized};

    #[test]
    fn matches_the_cases_shared_with_swift() {
        for case in cases("open-meteo") {
            let name = &case["name"];
            let parsed = parse(case["response"].to_string().as_bytes());
            if case["expected"].is_null() {
                assert_eq!(parsed, Err(FetchError::InvalidResponse), "{name}");
            } else {
                let value = serde_json::to_value(parsed.unwrap()).unwrap();
                assert_eq!(normalized(value), normalized(case["expected"].clone()), "{name}");
            }
        }
    }

    #[test]
    fn garbage_is_an_invalid_response() {
        assert_eq!(parse(b"<html>"), Err(FetchError::InvalidResponse));
        assert_eq!(parse(b""), Err(FetchError::InvalidResponse));
    }

    #[test]
    fn url_rounds_the_coordinate() {
        let url = url(-23.55051, -46.63331);
        assert!(url.starts_with("https://api.open-meteo.com/v1/forecast?latitude=-23.5505&longitude=-46.6333&current=temperature_2m,"));
        assert!(url.ends_with("&past_hours=3&forecast_hours=168&forecast_days=7&timezone=auto"));
        assert!(!url.contains(' '));
    }
}
