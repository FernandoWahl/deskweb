import AppKit
import Combine
import DeskWebCore
import IOKit.ps

/// Bateria e Modo de Pouca Energia, lidos do IOKit (também usado pelo Monitoramento).
enum PowerSource {
    static func read() -> PowerMetrics {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return PowerMetrics(hasBattery: false, percent: nil, charging: false, pluggedIn: true, timeRemaining: nil, lowPowerMode: lowPower)
        }
        let battery = list
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }
        guard let battery else {
            return PowerMetrics(hasBattery: false, percent: nil, charging: false, pluggedIn: true, timeRemaining: nil, lowPowerMode: lowPower)
        }
        let current = battery[kIOPSCurrentCapacityKey] as? Int ?? 0
        let max = battery[kIOPSMaxCapacityKey] as? Int ?? 100
        let charging = battery[kIOPSIsChargingKey] as? Bool ?? false
        let plugged = battery[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        let minutes = (charging ? battery[kIOPSTimeToFullChargeKey] : battery[kIOPSTimeToEmptyKey]) as? Int
        return PowerMetrics(
            hasBattery: true, percent: max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : nil,
            charging: charging, pluggedIn: plugged,
            // na tomada sem carregar (bateria cheia ou carga pausada) não há tempo a estimar
            timeRemaining: (plugged && !charging) || (minutes ?? -1) < 0 ? nil : minutes, lowPowerMode: lowPower
        )
    }
}

/// Ajustes › Energia ao vivo: junta o estado do Mac (bateria, Pouca Energia, temperatura, tela bloqueada)
/// com os ajustes e diz se as páginas devem pausar. Quem aplica nas telas é o WallpaperManager (`onChange`).
final class EnergyController: ObservableObject {
    @Published private(set) var conditions = EnergyConditions()
    /// Motivo que vale para todas as telas (nil = animando, salvo telas com a mesa coberta).
    @Published private(set) var reason: PauseReason?
    @Published private(set) var reducedMotion = false
    /// Telas com a mesa coberta agora (por id).
    @Published private(set) var covered: Set<String> = []

    var settings = EnergySettings() {
        didSet { if settings != oldValue { evaluate() } }
    }
    /// Reunião com um perfil que pede "Pausar" (vem da troca automática de perfis).
    var meeting = false {
        didSet { if meeting != oldValue { refresh() } }
    }
    /// Algo mudou: reaplicar a pausa nas telas e o movimento nas páginas.
    var onChange: (() -> Void)?

    private var gate = EnergyGate()
    private var locked = false
    private var screensaver = false
    private var displaysAsleep = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var powerSource: CFRunLoopSource?

    init() {
        observe()
        refresh()
    }

    deinit {
        observers.forEach { $0.0.removeObserver($0.1) }
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .defaultMode) }
    }

    /// Pausa manual de todas as telas, até "Retomar agora".
    func pauseNow() {
        gate.pause()
        evaluate()
    }

    /// Volta a animar e ignora o motivo automático atual até ele mudar.
    func resumeNow() {
        gate.resume(settings, conditions)
        evaluate()
    }

    func setCovered(_ isCovered: Bool, screen id: String) {
        let next = isCovered ? covered.union([id]) : covered.subtracting([id])
        guard next != covered else { return }
        covered = next
        onChange?()
    }

    func forget(screen id: String) {
        covered.remove(id)
    }

    /// Pausa esta tela? (motivo geral, ou mesa coberta com a regra ligada)
    func shouldPause(screen id: String) -> Bool {
        reason != nil || (settings.pauseWhenCovered && covered.contains(id))
    }

    /// Pausa manual entra na hora; as automáticas esperam um pouco para não piscar.
    var pauseDelay: TimeInterval { reason == .manual || reason == .away ? 0 : 2 }

    // MARK: - Estado do Mac

    private func refresh() {
        let power = PowerSource.read()
        conditions = EnergyConditions(
            hasBattery: power.hasBattery,
            onBattery: power.hasBattery && !power.pluggedIn,
            percent: power.percent,
            lowPowerMode: power.lowPowerMode,
            thermal: ThermalLevel(rawValue: ProcessInfo.processInfo.thermalState.rawValue) ?? .nominal,
            away: locked || screensaver || displaysAsleep,
            meeting: meeting
        )
        evaluate()
    }

    private func evaluate() {
        let nextReason = gate.reason(settings, conditions)
        let nextMotion = EnergyPolicy.reducedMotion(settings, conditions)
        if nextReason != reason { reason = nextReason }
        if nextMotion != reducedMotion { reducedMotion = nextMotion }
        onChange?()
    }

    private func observe() {
        let distributed = DistributedNotificationCenter.default()
        let flags: [(String, (EnergyController) -> Void)] = [
            ("com.apple.screenIsLocked", { $0.locked = true }),
            ("com.apple.screenIsUnlocked", { $0.locked = false }),
            ("com.apple.screensaver.didstart", { $0.screensaver = true }),
            ("com.apple.screensaver.didstop", { $0.screensaver = false }),
        ]
        for (name, apply) in flags {
            add(distributed, NSNotification.Name(name)) { $0.update(apply) }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        add(workspace, NSWorkspace.screensDidSleepNotification) { $0.update { $0.displaysAsleep = true } }
        add(workspace, NSWorkspace.screensDidWakeNotification) { $0.update { $0.displaysAsleep = false } }
        add(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.update { $0.locked = true } }
        add(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { $0.update { $0.locked = false } }
        add(.default, .NSProcessInfoPowerStateDidChange) { $0.refresh() }
        add(.default, ProcessInfo.thermalStateDidChangeNotification) { $0.refresh() }

        // Bateria: o IOKit avisa a cada mudança (tomada, percentual).
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<EnergyController>.fromOpaque(context).takeUnretainedValue().refresh()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            powerSource = source
        }
    }

    private func update(_ change: (EnergyController) -> Void) {
        change(self)
        refresh()
    }

    /// Avisos de outras threads (temperatura, Pouca Energia) voltam para a principal.
    private func add(_ center: NotificationCenter, _ name: NSNotification.Name, _ handler: @escaping (EnergyController) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            handler(self)
        }
        observers.append((center, token))
    }
}

extension PauseReason {
    /// Linha do menu da barra e dos Ajustes.
    var title: String {
        switch self {
        case .manual: return String(localized: "Pausado por você", bundle: .ui)
        case .lowPower: return String(localized: "Pausado: Modo de Pouca Energia", bundle: .ui)
        case .hot: return String(localized: "Pausado: Mac quente", bundle: .ui)
        case .battery(let percent?): return String(localized: "Pausado: na bateria (\(percent)%)", bundle: .ui)
        case .battery(nil): return String(localized: "Pausado: na bateria", bundle: .ui)
        case .away: return String(localized: "Pausado: tela bloqueada", bundle: .ui)
        case .covered: return String(localized: "Pausado: mesa coberta", bundle: .ui)
        case .meeting: return String(localized: "Pausado: em reunião", bundle: .ui)
        }
    }

    /// Quando volta.
    var detail: String {
        switch self {
        case .manual: return String(localized: "Volta ao escolher Retomar agora", bundle: .ui)
        case .lowPower: return String(localized: "Volta sozinho quando o Modo de Pouca Energia desligar", bundle: .ui)
        case .hot: return String(localized: "Volta sozinho quando o Mac esfriar", bundle: .ui)
        case .battery: return String(localized: "Volta sozinho ao ligar na tomada", bundle: .ui)
        case .away: return String(localized: "Volta ao desbloquear a tela", bundle: .ui)
        case .covered: return String(localized: "Volta quando a mesa aparecer", bundle: .ui)
        case .meeting: return String(localized: "Volta sozinho quando a reunião acabar", bundle: .ui)
        }
    }
}
