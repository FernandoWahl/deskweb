import AppKit
import CoreLocation
import CoreWLAN
import os

/// Estado da permissão que o macOS exige para ler o nome da rede Wi-Fi (Localização).
enum WifiAccess: Equatable {
    case notAsked
    case granted
    case denied
}

/// Nome da rede Wi-Fi conectada, para as regras de Wi-Fi dos perfis. Desde o macOS 14 o sistema só
/// informa o nome a apps com permissão de Localização; o DeskWeb pede a permissão só quando existe
/// regra de Wi-Fi e nunca usa a localização em si.
final class WifiMonitor: NSObject, ObservableObject, CWEventDelegate, CLLocationManagerDelegate {
    @Published private(set) var ssid: String?
    @Published private(set) var access: WifiAccess = .notAsked
    /// A rede (ou a permissão) mudou.
    var onChange: (() -> Void)?

    private static let log = Logger(subsystem: "me.fwahl.deskweb", category: "wifi")
    private let client = CWWiFiClient.shared()
    private lazy var location: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        return manager
    }()
    private var watching = false

    override init() {
        super.init()
        access = Self.access(of: CLLocationManager().authorizationStatus)
    }

    /// Liga ou desliga a leitura. Ligar com a permissão ainda não pedida mostra o pedido do macOS.
    func apply(wanted: Bool) {
        if wanted {
            if access == .notAsked { location.requestWhenInUseAuthorization() }
            startWatching()
            refresh()
        } else {
            stopWatching()
            update(nil)
        }
    }

    /// Relê o nome da rede (também chamado pelo relógio da troca automática, por garantia).
    func refresh() {
        guard watching else { return }
        update(access == .granted ? client.interface()?.ssid() : nil)
    }

    /// Ajustes do Sistema › Privacidade › Serviços de Localização, para quem negou.
    static func openLocationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Privado

    private func startWatching() {
        guard !watching else { return }
        watching = true
        client.delegate = self
        do {
            try client.startMonitoringEvent(with: .ssidDidChange)
            try client.startMonitoringEvent(with: .linkDidChange)
        } catch {
            // Sem os avisos do sistema, o relógio da troca automática ainda relê a rede a cada 30 s.
            Self.log.error("Não deu para acompanhar o Wi-Fi: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func stopWatching() {
        guard watching else { return }
        watching = false
        do {
            try client.stopMonitoringAllEvents()
        } catch {
            Self.log.error("Não deu para parar de acompanhar o Wi-Fi: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func update(_ next: String?) {
        let clean = next?.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = clean?.isEmpty == false ? clean : nil
        guard value != ssid else { return }
        ssid = value
        onChange?()
    }

    private static func access(of status: CLAuthorizationStatus) -> WifiAccess {
        switch status {
        case .notDetermined: return .notAsked
        case .authorizedAlways, .authorizedWhenInUse: return .granted
        case .denied, .restricted: return .denied
        @unknown default: return .denied
        }
    }

    // MARK: - Avisos (chegam em outra thread)

    func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    func linkDidChangeForWiFiInterface(withName interfaceName: String) {
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let next = Self.access(of: manager.authorizationStatus)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let changed = next != self.access
            self.access = next
            self.refresh()
            if changed { self.onChange?() }
        }
    }
}
