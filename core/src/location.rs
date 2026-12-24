//! Lugar atual do computador por cima da cidade escolhida nos Ajustes, com "Usar a localização do computador" ligado
//! (CurrentLocation.swift). Nada é regravado: desligar volta à cidade escolhida.

use crate::catalog::Wallpaper;
use crate::settings::PageSettings;
use crate::weather::Coordinate;
use serde::Serialize;
use serde_json::json;

/// Em metros: a partir daí o lugar conta como outro.
const MINIMUM_MOVE: f64 = 500.0;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub enum Access {
    #[default]
    NotAsked,
    Granted,
    Denied,
}

#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Place {
    /// Nem sempre o sistema sabe.
    pub city: Option<String>,
    pub position: Coordinate,
}

#[derive(Clone, Debug, Default, PartialEq, Serialize)]
pub struct Location {
    pub access: Access,
    pub place: Option<Place>,
}

impl Place {
    /// Andou o bastante para buscar o clima de novo?
    pub fn is_far_from(&self, other: &Self) -> bool {
        distance(self.position, other.position) >= MINIMUM_MOVE
    }

    /// Troca a cidade da página e as opções do tipo cidade do papel de parede. `unnamed`: o nome quando não há um.
    pub fn apply(&self, page: &mut PageSettings, wallpaper: Option<&Wallpaper>, unnamed: &str) {
        let city = self.city.as_deref().unwrap_or(unnamed);
        let Coordinate { latitude, longitude } = self.position;
        (page.city, page.latitude, page.longitude) = (city.to_owned(), latitude, longitude);
        let options = wallpaper.into_iter().flat_map(|w| &w.manifest.options);
        for (key, _) in options.filter(|(_, option)| option["type"] == "city") {
            let place = json!({ "city": city, "lat": latitude, "lon": longitude });
            page.wallpaper_options.get_or_insert_default().insert(key.clone(), place);
        }
    }
}

/// Em metros, pela fórmula de haversine.
fn distance(a: Coordinate, b: Coordinate) -> f64 {
    const EARTH: f64 = 6_371_000.0;
    let half = |from: f64, to: f64| ((to - from).to_radians() / 2.0).sin().powi(2);
    let across = a.latitude.to_radians().cos() * b.latitude.to_radians().cos();
    2.0 * EARTH * (half(a.latitude, b.latitude) + across * half(a.longitude, b.longitude)).sqrt().asin()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::catalog::tests::sky;

    fn place(latitude: f64, longitude: f64) -> Place {
        Place { city: None, position: Coordinate { latitude, longitude } }
    }

    #[test]
    fn a_short_walk_is_the_same_place() {
        let here = place(-23.5505, -46.6333);
        assert!(!here.is_far_from(&here) && !here.is_far_from(&place(-23.5530, -46.6333)));
        assert!(here.is_far_from(&place(-23.5560, -46.6333)));
        let to_rio = distance(here.position, Coordinate { latitude: -22.9068, longitude: -43.1729 });
        assert!((350_000.0..370_000.0).contains(&to_rio), "{to_rio}");
    }

    #[test]
    fn the_place_wins_over_the_chosen_city() {
        let mut page = PageSettings::default();
        place(-8.05, -34.9).apply(&mut page, Some(&sky()), "Local atual");
        assert_eq!((page.city.as_str(), page.latitude), ("Local atual", -8.05));
        assert_eq!(page.wallpaper_options.as_ref().unwrap()["city"], json!({ "city": "Local atual", "lat": -8.05, "lon": -34.9 }));
        let mut page = PageSettings::default();
        Place { city: Some("Recife".into()), ..place(-8.05, -34.9) }.apply(&mut page, None, "Local atual");
        assert_eq!((page.city.as_str(), page.wallpaper_options), ("Recife", None));
    }
}
