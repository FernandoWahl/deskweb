import AppKit
import CoreLocation
import DeskWebCore
import os

/// Estado da permissão de Localização do macOS para a cidade seguir o Mac.
enum LocationAccess: Equatable {
    case notAsked
    case granted
    case denied

    init(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notAsked
        case .authorizedAlways, .authorizedWhenInUse: self = .granted
        case .denied, .restricted: self = .denied
        @unknown default: self = .denied
        }
    }
}

/// Lugar atual do Mac, para "Usar a localização do Mac" (Ajustes › Página padrão › Localização).
/// Só pede a permissão quando o ajuste é ligado. Precisão de cerca de 100 m (Wi-Fi basta) e só avisa
/// quando o Mac anda mais que `CurrentLocation.minimumMove`; o nome vem da busca reversa do próprio macOS.
/// A posição fica só na memória e só vai para a Open-Meteo (o clima) e para a página.
final class LocationMonitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var place: WallpaperCityValue?
    @Published private(set) var access: LocationAccess
    /// O lugar (ou a permissão) mudou.
    var onChange: (() -> Void)?

    private static let log = Logger(subsystem: "me.fwahl.deskweb", category: "location")
    private lazy var manager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters // o bastante para acertar o bairro
        manager.distanceFilter = CurrentLocation.minimumMove
        return manager
    }()
    private let geocoder = CLGeocoder()
    private var running = false
    /// Sem posição ainda: reinicia a leitura de tempos em tempos (o CoreLocation às vezes não volta sozinho).
    private var retry: Timer?
    private static let retryInterval: TimeInterval = 60
    /// Posição do último nome buscado, para não repetir a busca reversa sem o Mac ter andado.
    private var lastResolved: CLLocation?

    override init() {
        access = LocationAccess(CLLocationManager().authorizationStatus)
        super.init()
    }

    /// Liga ou desliga. Ligar com a permissão ainda não pedida mostra o pedido do macOS.
    func apply(wanted: Bool) {
        guard wanted != running else { return }
        running = wanted
        if wanted {
            // Sem permissão ainda, começa só quando ela chegar: antes disso o macOS responde "negado" e
            // um novo `startUpdatingLocation` depois da permissão pode ser ignorado.
            if access == .notAsked { manager.requestWhenInUseAuthorization() }
            if access == .granted { restart() }
        } else {
            stopRetry()
            manager.stopUpdatingLocation()
            geocoder.cancelGeocode()
            lastResolved = nil
            update(nil)
        }
    }

    // MARK: - Privado

    /// Para e recomeça a leitura (garante um pedido novo) e usa já a última posição que o macOS tiver.
    private func restart() {
        manager.stopUpdatingLocation()
        manager.startUpdatingLocation()
        if let known = manager.location { resolve(known) }
        scheduleRetry()
    }

    private func scheduleRetry() {
        guard retry == nil else { return }
        let timer = Timer(timeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
            guard let self, self.running, self.access == .granted, self.place == nil else { return }
            Self.log.info("Ainda sem posição; recomeçando a leitura")
            self.manager.stopUpdatingLocation()
            self.manager.startUpdatingLocation()
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        retry = timer
    }

    private func stopRetry() {
        retry?.invalidate()
        retry = nil
    }

    private func update(_ next: WallpaperCityValue?) {
        guard next != place else { return }
        place = next
        onChange?()
    }

    private func resolve(_ location: CLLocation) {
        if let lastResolved, location.distance(from: lastResolved) < CurrentLocation.minimumMove { return }
        lastResolved = location
        let coordinate = location.coordinate
        geocoder.cancelGeocode()
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, error in
            DispatchQueue.main.async {
                guard let self, self.running else { return }
                if let error, (error as? CLError)?.code != .geocodeCanceled {
                    // Sem rede: usa a posição com o último nome (ou "Local atual"), e tenta de novo no próximo aviso.
                    Self.log.error("Busca reversa do lugar falhou: \(error.localizedDescription, privacy: .public)")
                    self.lastResolved = nil
                } else if error != nil {
                    return // cancelada por um aviso mais novo
                }
                let placemark = placemarks?.first
                let fallback = self.place?.city ?? String(localized: "Local atual", bundle: .ui)
                let name = CurrentLocation.name(neighborhood: placemark?.subLocality, city: placemark?.locality,
                                                region: placemark?.administrativeArea ?? placemark?.name,
                                                fallback: fallback)
                self.update(WallpaperCityValue(city: name, lat: coordinate.latitude, lon: coordinate.longitude))
            }
        }
    }

    // MARK: - Avisos do CoreLocation

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.running else { return }
            self.resolve(location)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // `locationUnknown` é passageiro (o CoreLocation continua tentando); negação chega pela mudança de permissão.
        guard (error as? CLError)?.code != .locationUnknown else { return }
        Self.log.error("Localização falhou: \(error.localizedDescription, privacy: .public)")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let next = LocationAccess(manager.authorizationStatus)
        DispatchQueue.main.async { [weak self] in
            guard let self, next != self.access else { return }
            self.access = next
            if next == .denied {
                self.stopRetry()
                self.lastResolved = nil
                self.place = nil
            } else if next == .granted, self.running {
                self.restart()
            }
            self.onChange?()
        }
    }
}
