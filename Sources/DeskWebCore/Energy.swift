import Foundation

/// Quando pausar por bateria.
public enum BatteryPause: String, Codable, CaseIterable, Identifiable {
    case never, low, always

    public var id: String { rawValue }
}

/// Movimento das páginas padrão: completo ou reduzido (sem chuva, estrelas piscando, ondas, bichos...).
public enum MotionMode: String, Codable, CaseIterable, Identifiable {
    case full, reduced

    public var id: String { rawValue }
}

/// Ajustes › Energia. Cada regra pode ser desligada; tela bloqueada e monitor apagado pausam sempre.
public struct EnergySettings: Codable, Equatable {
    /// "Abaixo de 20%".
    public static let lowBattery = 20

    public var pauseWhenCovered: Bool
    public var battery: BatteryPause
    public var pauseOnLowPower: Bool
    public var pauseWhenHot: Bool
    public var motion: MotionMode
    /// Movimento enquanto estiver na bateria (`full` = igual ao da tomada).
    public var batteryMotion: MotionMode

    public init(pauseWhenCovered: Bool = true, battery: BatteryPause = .low, pauseOnLowPower: Bool = true,
                pauseWhenHot: Bool = true, motion: MotionMode = .full, batteryMotion: MotionMode = .reduced) {
        self.pauseWhenCovered = pauseWhenCovered
        self.battery = battery
        self.pauseOnLowPower = pauseOnLowPower
        self.pauseWhenHot = pauseWhenHot
        self.motion = motion
        self.batteryMotion = batteryMotion
    }

    /// Chaves ausentes ou inválidas ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = EnergySettings()
        self.init(
            pauseWhenCovered: (try? c.decodeIfPresent(Bool.self, forKey: .pauseWhenCovered)) ?? base.pauseWhenCovered,
            battery: (try? c.decodeIfPresent(String.self, forKey: .battery)).flatMap { $0.flatMap(BatteryPause.init(rawValue:)) } ?? base.battery,
            pauseOnLowPower: (try? c.decodeIfPresent(Bool.self, forKey: .pauseOnLowPower)) ?? base.pauseOnLowPower,
            pauseWhenHot: (try? c.decodeIfPresent(Bool.self, forKey: .pauseWhenHot)) ?? base.pauseWhenHot,
            motion: (try? c.decodeIfPresent(String.self, forKey: .motion)).flatMap { $0.flatMap(MotionMode.init(rawValue:)) } ?? base.motion,
            batteryMotion: (try? c.decodeIfPresent(String.self, forKey: .batteryMotion)).flatMap { $0.flatMap(MotionMode.init(rawValue:)) } ?? base.batteryMotion
        )
    }
}

/// Temperatura do Mac como o macOS a informa (`ProcessInfo.ThermalState`).
public enum ThermalLevel: Int, Codable, Comparable {
    case nominal, fair, serious, critical

    public static func < (a: ThermalLevel, b: ThermalLevel) -> Bool { a.rawValue < b.rawValue }

    /// O macOS já está reduzindo o desempenho.
    public var isHot: Bool { self >= .serious }
}

/// O que o app sabe do Mac agora, para decidir se pausa.
public struct EnergyConditions: Equatable {
    public var hasBattery: Bool
    /// Fora da tomada.
    public var onBattery: Bool
    public var percent: Int?
    public var lowPowerMode: Bool
    public var thermal: ThermalLevel
    /// Tela bloqueada, protetor de tela ou monitores apagados.
    public var away: Bool
    /// Em reunião, com um perfil que pede "Pausar" (Ajustes › Perfis › Durante reuniões).
    public var meeting: Bool

    public init(hasBattery: Bool = false, onBattery: Bool = false, percent: Int? = nil, lowPowerMode: Bool = false,
                thermal: ThermalLevel = .nominal, away: Bool = false, meeting: Bool = false) {
        self.hasBattery = hasBattery
        self.onBattery = onBattery
        self.percent = percent
        self.lowPowerMode = lowPowerMode
        self.thermal = thermal
        self.away = away
        self.meeting = meeting
    }
}

/// Por que a página está pausada.
public enum PauseReason: Equatable {
    case away
    case manual
    case lowPower
    case hot
    case battery(percent: Int?)
    /// Só por tela: a mesa dela está coberta.
    case covered
    /// Reunião na agenda, com o perfil pedindo "Pausar".
    case meeting

    /// Mesmo motivo, sem olhar o percentual da bateria (que muda sozinho).
    public func sameKind(as other: PauseReason) -> Bool {
        switch (self, other) {
        case (.battery, .battery): return true
        default: return self == other
        }
    }
}

public enum EnergyPolicy {
    /// Motivo que vale para todas as telas, na ordem de prioridade (nil = pode animar).
    public static func automaticReason(_ settings: EnergySettings, _ now: EnergyConditions) -> PauseReason? {
        if now.away { return .away }
        if now.meeting { return .meeting }
        if settings.pauseOnLowPower && now.lowPowerMode { return .lowPower }
        if settings.pauseWhenHot && now.thermal.isHot { return .hot }
        if now.hasBattery && now.onBattery {
            switch settings.battery {
            case .never: break
            case .always: return .battery(percent: now.percent)
            case .low:
                if let percent = now.percent, percent <= EnergySettings.lowBattery { return .battery(percent: percent) }
            }
        }
        return nil
    }

    /// Movimento reduzido nas páginas padrão (o "Reduzir movimento" do macOS vale por conta própria, no CSS).
    public static func reducedMotion(_ settings: EnergySettings, _ now: EnergyConditions) -> Bool {
        if settings.motion == .reduced { return true }
        return now.hasBattery && now.onBattery && settings.batteryMotion == .reduced
    }
}

/// Pausa manual ("Pausar agora") e "Retomar agora", que ignora o motivo atual até ele mudar.
public struct EnergyGate: Equatable {
    public private(set) var manual = false
    private var overridden: PauseReason?

    public init() {}

    /// Motivo que vale para todas as telas, já com a pausa manual e o "Retomar agora".
    public mutating func reason(_ settings: EnergySettings, _ now: EnergyConditions) -> PauseReason? {
        let automatic = EnergyPolicy.automaticReason(settings, now)
        if automatic == .away { return .away } // tela bloqueada sempre pausa, sem exceção
        if manual { return .manual }
        guard let automatic else {
            overridden = nil
            return nil
        }
        if let overridden, overridden.sameKind(as: automatic) { return nil }
        overridden = nil
        return automatic
    }

    public mutating func pause() {
        manual = true
        overridden = nil
    }

    /// Tira a pausa manual e ignora o motivo automático atual (se houver) até ele mudar.
    public mutating func resume(_ settings: EnergySettings, _ now: EnergyConditions) {
        manual = false
        let automatic = EnergyPolicy.automaticReason(settings, now)
        overridden = automatic == .away ? nil : automatic
    }
}
