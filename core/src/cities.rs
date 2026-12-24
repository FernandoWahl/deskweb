//! Busca de cidade pelo nome, na geocodificação da Open-Meteo. O nome sai como em `PlaceName.swift`.

use crate::http::FetchError;
use serde::{Deserialize, Serialize};

const MAX_RESULTS: u32 = 8;

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct City {
    /// "Curitiba, Paraná, Brasil": o que aparece na lista.
    pub label: String,
    /// "Curitiba": o que é gravado e aparece no céu.
    pub name: String,
    pub latitude: f64,
    pub longitude: f64,
}

pub fn url(name: &str, language: &str) -> String {
    let name = encode(name.trim());
    let language = encode(language);
    format!("https://geocoding-api.open-meteo.com/v1/search?name={name}&count={MAX_RESULTS}&language={language}&format=json")
}

fn encode(text: &str) -> String {
    text.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => char::from(b).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect()
}

#[derive(Deserialize)]
struct Response {
    /// Sem resultado, a Open-Meteo não manda a lista.
    #[serde(default)]
    results: Vec<Place>,
    #[serde(default)]
    error: bool,
}

#[derive(Deserialize)]
struct Place {
    name: String,
    latitude: f64,
    longitude: f64,
    admin1: Option<String>,
    country: Option<String>,
}

pub fn parse(body: &[u8]) -> Result<Vec<City>, FetchError> {
    let response: Response = serde_json::from_slice(body).map_err(|_| FetchError::InvalidResponse)?;
    if response.error {
        return Err(FetchError::InvalidResponse);
    }
    let mut cities: Vec<City> = Vec::new();
    for place in response.results {
        let mut parts: Vec<&str> = Vec::new();
        for part in [Some(&place.name), place.admin1.as_ref(), place.country.as_ref()].into_iter().flatten() {
            let part = part.trim();
            if !part.is_empty() && !parts.contains(&part) {
                parts.push(part);
            }
        }
        let Some(name) = parts.first() else { continue };
        let label = parts.join(", ");
        // Dois resultados com o mesmo texto não se distinguem na lista: fica o primeiro, o mais relevante.
        if !cities.iter().any(|c| c.label == label) {
            cities.push(City { name: (*name).to_owned(), label, latitude: place.latitude, longitude: place.longitude });
        }
    }
    Ok(cities)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encodes_the_typed_name() {
        assert_eq!(
            url(" São Paulo&x=1 ", "pt"),
            "https://geocoding-api.open-meteo.com/v1/search?name=S%C3%A3o%20Paulo%26x%3D1&count=8&language=pt&format=json"
        );
    }

    #[test]
    fn builds_labels_without_repeating_parts() {
        let body = r#"{"results":[
            {"name":"Curitiba","latitude":-25.4,"longitude":-49.3,"admin1":"Paraná","country":"Brasil"},
            {"name":"Curitiba","latitude":-25.5,"longitude":-49.2,"admin1":"Paraná","country":"Brasil"},
            {"name":"Singapura","latitude":1.3,"longitude":103.8,"country":"Singapura"}]}"#;
        let cities = parse(body.as_bytes()).unwrap();
        let labels: Vec<_> = cities.iter().map(|c| c.label.as_str()).collect();
        assert_eq!(labels, ["Curitiba, Paraná, Brasil", "Singapura"]);
        assert_eq!((cities[0].name.as_str(), cities[0].latitude), ("Curitiba", -25.4));
    }

    #[test]
    fn no_results_is_an_empty_list() {
        assert_eq!(parse(br#"{"generationtime_ms":0.1}"#), Ok(vec![]));
        assert_eq!(parse(br#"{"error":true,"reason":"x"}"#), Err(FetchError::InvalidResponse));
    }
}
