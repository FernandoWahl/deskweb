//! "Usar a localização do computador" (LocationMonitor.swift). A posição fica só na memória e só vai para a Open-Meteo
//! (o clima) e para a página.

use crate::engine::Engine;
use crate::log::Log;
use crate::native;
use deskweb_core::location::{Access, Location, Place};
use deskweb_core::time::{Seconds, now};
use std::sync::Arc;
use std::time::Duration;

const REFRESH: Seconds = 15 * 60;
/// Ainda sem posição, ou sem permissão: a pessoa pode ter acabado de dar.
const RETRY: Seconds = 30;

pub fn watch(engine: Arc<Engine>, log: Arc<Log>) {
    std::thread::spawn(move || {
        let mut next = 0;
        let mut before = Location::default();
        loop {
            if !engine.with_settings(|s| s.enabled && s.follows_location) {
                (next, before) = (0, Location::default());
                engine.set_location(before.clone());
            } else if now() >= next {
                let location = read(&log, &before);
                next = now() + if location.place.is_some() { REFRESH } else { RETRY };
                if location.access != before.access || location.place.is_some() != before.place.is_some() {
                    // Sem dizer onde: o registro pode ser enviado a outra pessoa.
                    log.write(&format!("localização: {:?}, posição {}", location.access, if location.place.is_some() { "lida" } else { "desconhecida" }));
                }
                engine.set_location(location.clone());
                before = location;
            }
            std::thread::sleep(Duration::from_secs(1));
        }
    });
}

fn read(log: &Log, before: &Location) -> Location {
    if let Some(place) = forced() {
        return Location { access: Access::Granted, place: Some(place) };
    }
    match native::locate() {
        Ok(Some(place)) => {
            let same = before.place.clone().filter(|known| !place.is_far_from(known) && known.city == place.city);
            Location { access: Access::Granted, place: Some(same.unwrap_or(place)) }
        }
        // Passageiro: continua no último lugar.
        Ok(None) => Location { access: Access::Granted, place: before.place.clone() },
        Err(native::LocationError::Denied) => Location { access: Access::Denied, place: None },
        Err(native::LocationError::Failed(error)) => {
            if before.access != Access::Granted {
                log.write(&format!("localização: {error}"));
            }
            Location { access: Access::Granted, ..before.clone() }
        }
    }
}

/// Lugar para os testes e para medir as cenas: `DESKWEB_LOCAL=-8.05,-34.9`.
fn forced() -> Option<Place> {
    let text = std::env::var("DESKWEB_LOCAL").ok()?;
    let (latitude, longitude) = text.split_once(',')?;
    let position = deskweb_core::weather::Coordinate { latitude: latitude.trim().parse().ok()?, longitude: longitude.trim().parse().ok()? };
    Some(Place { city: None, position })
}
