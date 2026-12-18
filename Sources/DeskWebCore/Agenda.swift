import Foundation

/// Estado do acesso a Calendários ou Lembretes do Mac, como os widgets recebem.
public enum AgendaAccess: String, Codable, Equatable {
    case off        // desligado em Ajustes › Monitoramento
    case pending    // ligado, esperando a resposta do pedido de permissão do macOS
    case denied     // o macOS negou (ou a permissão é só de escrita / restrita)
    case granted
}

/// Um evento dos calendários do Mac. Datas em ms desde 1970, como o resto do contexto.
public struct AgendaEvent: Codable, Equatable {
    public var id: String
    public var title: String
    public var start: Double
    public var end: Double
    public var allDay: Bool
    public var calendar: String
    public var color: String?
    public var location: String?
    /// Marca você como ocupado (no Calendário, "Mostrar como: Ocupado"). Eventos "livres" não contam como reunião.
    public var busy: Bool
    /// Link da chamada (Meet, Zoom, Teams, Webex...) achado na URL, no local ou nas notas do evento.
    public var meeting: String?

    public init(id: String, title: String, start: Double, end: Double, allDay: Bool,
                calendar: String, color: String? = nil, location: String? = nil, busy: Bool = true, meeting: String? = nil) {
        self.meeting = meeting
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.allDay = allDay
        self.calendar = calendar
        self.color = color
        self.location = location
        self.busy = busy
    }

    /// Chaves ausentes (contexto gravado antes) ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            title: try c.decode(String.self, forKey: .title),
            start: try c.decode(Double.self, forKey: .start),
            end: try c.decode(Double.self, forKey: .end),
            allDay: (try? c.decodeIfPresent(Bool.self, forKey: .allDay)) ?? false,
            calendar: (try? c.decodeIfPresent(String.self, forKey: .calendar)) ?? "",
            color: try? c.decodeIfPresent(String.self, forKey: .color),
            location: try? c.decodeIfPresent(String.self, forKey: .location),
            busy: (try? c.decodeIfPresent(Bool.self, forKey: .busy)) ?? true,
            meeting: try? c.decodeIfPresent(String.self, forKey: .meeting)
        )
    }
}

/// Um lembrete por fazer. `due` em ms; `dueTime` diz se o prazo tem hora ou é só o dia.
/// `priority` segue o macOS: 0 sem prioridade, 1–4 alta, 5 média, 6–9 baixa.
public struct AgendaReminder: Codable, Equatable {
    public var id: String
    public var title: String
    public var due: Double?
    public var dueTime: Bool
    public var priority: Int
    public var list: String
    public var color: String?

    public init(id: String, title: String, due: Double? = nil, dueTime: Bool = false, priority: Int = 0,
                list: String, color: String? = nil) {
        self.id = id
        self.title = title
        self.due = due
        self.dueTime = dueTime
        self.priority = priority
        self.list = list
        self.color = color
    }
}

/// `context.calendar`: acesso e os eventos de hoje até `Agenda.days` dias à frente.
public struct CalendarFeed: Codable, Equatable {
    public var access: AgendaAccess
    public var events: [AgendaEvent]

    public init(access: AgendaAccess = .off, events: [AgendaEvent] = []) {
        self.access = access
        self.events = access == .granted ? events : []
    }
}

/// `context.reminders`: acesso e os lembretes por fazer.
public struct RemindersFeed: Codable, Equatable {
    public var access: AgendaAccess
    public var items: [AgendaReminder]

    public init(access: AgendaAccess = .off, items: [AgendaReminder] = []) {
        self.access = access
        self.items = access == .granted ? items : []
    }
}

/// Regras puras da agenda (janela, ordem e limites), separadas do EventKit para teste.
public enum Agenda {
    /// Serviços de chamada reconhecidos (host termina com um destes).
    static let meetingHosts = ["meet.google.com", "zoom.us", "zoom.com", "teams.microsoft.com", "teams.live.com", "webex.com",
                               "whereby.com", "meet.jit.si", "chime.aws", "around.co", "facetime.apple.com"]

    /// Primeiro link de chamada em `url`, `location` e `notes`, nessa ordem; nil se não houver.
    public static func meetingLink(url: URL?, location: String?, notes: String?) -> String? {
        if let url, isMeeting(url) { return url.absoluteString }
        for text in [location, notes].compactMap({ $0 }) where !text.isEmpty {
            guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
            let range = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, range: range) {
                if let found = match.url, isMeeting(found) { return found.absoluteString }
            }
        }
        return nil
    }

    private static func isMeeting(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else { return false }
        return meetingHosts.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    /// Dias à frente, contando hoje.
    public static let days = 7
    public static let maxEvents = 100
    public static let maxReminders = 100
    /// Releitura periódica, além da notificação de mudança do EventKit.
    public static let refreshInterval: TimeInterval = 15 * 60

    /// Do começo de hoje ao começo do dia `days` à frente.
    public static func window(now: Date, calendar: Calendar = .current) -> DateInterval {
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: days, to: start) ?? start.addingTimeInterval(Double(days) * 86_400)
        return DateInterval(start: start, end: end)
    }

    /// Por início; no mesmo horário, os de dia inteiro primeiro e depois por título. Sem repetidos.
    public static func sortedEvents(_ events: [AgendaEvent]) -> [AgendaEvent] {
        var seen = Set<String>()
        let unique = events.filter { seen.insert("\($0.id)|\($0.start)").inserted }
        let sorted = unique.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.allDay != $1.allDay { return $0.allDay }
            return $0.title.localizedCompare($1.title) == .orderedAscending
        }
        return Array(sorted.prefix(maxEvents))
    }

    /// Com prazo primeiro (o mais antigo antes); sem prazo depois, por prioridade (alta antes) e título.
    public static func sortedReminders(_ items: [AgendaReminder]) -> [AgendaReminder] {
        let rank = { (p: Int) in p == 0 ? 10 : p }
        let sorted = items.sorted {
            switch ($0.due, $1.due) {
            case let (a?, b?) where a != b: return a < b
            case (.some, nil): return true
            case (nil, .some): return false
            default:
                if rank($0.priority) != rank($1.priority) { return rank($0.priority) < rank($1.priority) }
                return $0.title.localizedCompare($1.title) == .orderedAscending
            }
        }
        return Array(sorted.prefix(maxReminders))
    }

    /// `#rrggbb` a partir de componentes 0…1.
    public static func hex(red: Double, green: Double, blue: Double) -> String {
        let byte = { (v: Double) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(red), byte(green), byte(blue))
    }

    /// Título vazio vira o texto padrão, como no Calendário.
    public static func title(_ raw: String?, fallback: String) -> String {
        let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? fallback : text
    }
}
