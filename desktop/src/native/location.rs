//! Onde o computador está, pelo serviço de Localização do Windows.

use super::LocationError;
use deskweb_core::location::Place;
use deskweb_core::weather::Coordinate;
use windows::Devices::Geolocation::{GeolocationAccessStatus, Geolocator, PositionAccuracy};
use windows::Foundation::TimeSpan;

const fn seconds(count: i64) -> TimeSpan {
    TimeSpan { Duration: count * 10_000_000 }
}

/// Na primeira vez, o Windows pode perguntar à pessoa.
pub fn locate() -> Result<Option<Place>, LocationError> {
    let failed = |error: windows::core::Error| LocationError::Failed(error.message());
    let access = || Geolocator::RequestAccessAsync()?.join();
    if access().map_err(failed)? == GeolocationAccessStatus::Denied {
        return Err(LocationError::Denied);
    }
    let read = || -> windows::core::Result<Place> {
        let locator = Geolocator::new()?;
        // O bastante para acertar o bairro.
        locator.SetDesiredAccuracy(PositionAccuracy::Default)?;
        let found = locator.GetGeopositionAsyncWithAgeAndTimeout(seconds(10 * 60), seconds(20))?.join()?;
        let position = found.Coordinate()?.Point()?.Position()?;
        let city = found.CivicAddress().and_then(|address| address.City()).map(|city| city.to_string_lossy());
        let position = Coordinate { latitude: position.Latitude, longitude: position.Longitude };
        Ok(Place { city: city.ok().filter(|city| !city.trim().is_empty()), position })
    };
    match read() {
        Ok(place) => Ok(Some(place)),
        Err(error) if error.code() == windows::Win32::Foundation::E_ACCESSDENIED => Err(LocationError::Denied),
        Err(error) => Err(failed(error)),
    }
}
