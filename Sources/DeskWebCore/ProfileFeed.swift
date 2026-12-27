import Foundation

/// A partir de `at` (ms), vale `profile`. `kind` é o motivo, com os nomes de `AutomationReason.kind`.
public struct ProfileStep: Codable, Equatable {
    public var at: Double
    public var profile: String
    public var kind: String

    public init(at: Date, profile: String, kind: String) {
        self.at = at.milliseconds
        self.profile = profile
        self.kind = kind
    }
}

/// Uma troca que aconteceu com o app aberto.
public struct ProfileSwitch: Codable, Equatable {
    public var at: Double
    public var profile: String
    public var from: String
    public var kind: String

    public init(at: Date, profile: String, from: String, kind: String) {
        self.at = at.milliseconds
        self.profile = profile
        self.from = from
        self.kind = kind
    }
}

/// O que as regras vão fazer (`ProfileAutomation.plan`).
public struct ProfilePlan: Equatable {
    public var next: [ProfileStep] = []
    /// O dia de hoje pelas regras, desde 00:00, sem a escolha da pessoa.
    public var day: [ProfileStep] = []
    /// Até quando vale a escolha da pessoa, se alguma regra a termina.
    public var chosenUntil: Double?

    public init() {}
}

/// `window.deskweb.profiles`: o que os widgets de perfil mostram.
public struct ProfileFeed: Codable, Equatable {
    public struct Item: Codable, Equatable {
        public var id: String
        public var name: String
        public var symbol: String
        public var color: String
        /// Widgets do perfil nesta tela; nil quando ele não mostra widgets nela (site ou nada).
        public var widgets: [String]?

        public init(_ profile: Profile, widgets: [String]?) {
            id = profile.id
            name = profile.name
            symbol = profile.symbol.rawValue
            color = profile.color.rawValue
            self.widgets = widgets
        }
    }

    public struct Reason: Codable, Equatable {
        public var kind: String
        public var ssid: String?
        public var until: Double?
        /// Da regra de horário: minutos desde 00:00 e dias (1 = domingo … 7 = sábado).
        public var start: Int?
        public var end: Int?
        public var weekdays: [Int]?

        public init(_ reason: AutomationReason) {
            kind = reason.kind
            switch reason {
            case .manual, .fallback: break
            case .wifi(let rule): ssid = rule.ssid
            case .rule(let rule, let until):
                self.until = until.milliseconds
                (start, end, weekdays) = (rule.start, rule.end, rule.weekdays)
            case .meeting(let span): until = span.end.milliseconds
            }
        }
    }

    public var list: [Item]
    /// O que vale nesta tela (ou mesa) e o ativo, que as telas sem perfil fixo seguem.
    public var current: String
    public var active: String
    /// Perfil fixo: "screen" ou "desk".
    public var fixed: String?
    /// Dá para fixar um perfil só nesta mesa.
    public var desks: Bool
    /// As regras de Wi-Fi e horário estão ligadas.
    public var automatic: Bool
    /// A escolha da pessoa está valendo por cima das regras, e até quando.
    public var chosen: Bool
    public var chosenUntil: Double?
    public var reason: Reason
    /// Da mais antiga para a mais nova.
    public var history: [ProfileSwitch]
    public var next: [ProfileStep]
    public var day: [ProfileStep]

    public init(list: [Item], current: String, active: String, fixed: String?, desks: Bool, automatic: Bool, chosen: Bool,
                reason: AutomationReason, history: [ProfileSwitch], plan: ProfilePlan) {
        self.list = list
        self.current = current
        self.active = active
        self.fixed = fixed
        self.desks = desks
        self.automatic = automatic
        self.chosen = chosen
        chosenUntil = plan.chosenUntil
        self.reason = Reason(reason)
        self.history = history
        next = plan.next
        day = plan.day
    }
}

/// O que um widget pode pedir sobre perfis. Nada aqui apaga ou edita um perfil.
public enum ProfileCommand: Equatable {
    public enum Place: String {
        case all, screen, desk
    }

    /// `widget`: põe este widget no perfil de destino antes de trocar, para a pessoa ter como voltar.
    case activate(String, on: Place, widget: String?)
    /// Volta a seguir as regras.
    case resume
    /// Solta o perfil fixo da mesa ou, sem ele, o da tela.
    case follow
    /// Abre Ajustes › Perfis.
    case settings

    init?(_ body: [String: Any]) {
        let text = { (key: String) in (body[key] as? String).flatMap { $0.isEmpty || $0.count > 200 ? nil : $0 } }
        switch text("action") {
        case "switch":
            guard let id = text("id"), let place = Place(rawValue: text("where") ?? "all") else { return nil }
            self = .activate(id, on: place, widget: text("widget"))
        case "resume": self = .resume
        case "follow": self = .follow
        case "settings": self = .settings
        default: return nil
        }
    }
}

extension AutomationReason {
    public var kind: String {
        switch self {
        case .manual: return "manual"
        case .wifi: return "wifi"
        case .rule: return "rule"
        case .fallback: return "fallback"
        case .meeting: return "meeting"
        }
    }
}

extension Date {
    /// Como a página conta o tempo.
    var milliseconds: Double { (timeIntervalSince1970 * 1000).rounded() }
}
