import Foundation

// Perfis automáticos: regras de horário que trocam o perfil e o que cada perfil faz durante uma reunião
// da agenda. Tudo aqui é puro (sem relógio, EventKit nem UserDefaults) para dar para testar; quem aplica é
// o ProfileAutomationController do app.

/// O que um perfil faz enquanto houver um evento "ocupado" na agenda.
public enum MeetingAction: String, Codable, CaseIterable, Identifiable {
    /// Ignora a agenda (padrão: quem já usa o app não vê mudança).
    case none
    /// Menos movimento: sem eventos raros nem raios, vento brando.
    case calm
    /// Troca para outro perfil e volta quando a reunião acaba.
    case switchProfile
    /// Pausa o papel de parede, como a Energia faz.
    case pause

    public var id: String { rawValue }
}

/// "Durante reuniões", escolhido em cada perfil.
public struct MeetingSettings: Codable, Equatable {
    public var action: MeetingAction
    /// Perfil de destino de `switchProfile`.
    public var targetProfile: String?
    /// Calendários (pelo nome) que contam; vazio = todos.
    public var calendars: [String]

    public init(action: MeetingAction = .none, targetProfile: String? = nil, calendars: [String] = []) {
        self.action = action
        self.targetProfile = targetProfile
        self.calendars = calendars
    }

    /// Chaves ausentes ou inválidas ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            action: (try? c.decodeIfPresent(String.self, forKey: .action)).flatMap { $0.flatMap(MeetingAction.init(rawValue:)) } ?? .none,
            targetProfile: try? c.decodeIfPresent(String.self, forKey: .targetProfile),
            calendars: (try? c.decodeIfPresent([String].self, forKey: .calendars)) ?? []
        )
    }
}

/// Uma regra de horário: "seg a sex, 9h às 18h → Trabalho".
public struct ScheduleRule: Codable, Equatable, Identifiable {
    public var id: String
    public var profileID: String
    /// Dias da semana como no `Calendar` (1 = domingo … 7 = sábado). É o dia em que a regra começa.
    public var weekdays: [Int]
    /// Minutos desde 00:00. `end <= start` atravessa a meia-noite (22h às 6h).
    public var start: Int
    public var end: Int
    /// Não vale em feriados (do calendário de feriados escolhido).
    public var skipHolidays: Bool

    public init(id: String = UUID().uuidString, profileID: String, weekdays: [Int] = [2, 3, 4, 5, 6],
                start: Int = 9 * 60, end: Int = 18 * 60, skipHolidays: Bool = false) {
        self.id = id
        self.profileID = profileID
        self.weekdays = weekdays
        self.start = start
        self.end = end
        self.skipHolidays = skipHolidays
    }

    /// Duração em minutos (a regra mais curta vence numa sobreposição).
    public var length: Int {
        let raw = (end - start + 24 * 60) % (24 * 60)
        return raw == 0 ? 24 * 60 : raw
    }

    /// Chaves ausentes ou inválidas ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = ScheduleRule(profileID: Profile.defaultID)
        self.init(
            id: (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString,
            profileID: (try? c.decodeIfPresent(String.self, forKey: .profileID)) ?? Profile.defaultID,
            weekdays: ((try? c.decodeIfPresent([Int].self, forKey: .weekdays)) ?? base.weekdays).filter { (1...7).contains($0) },
            start: min(max((try? c.decodeIfPresent(Int.self, forKey: .start)) ?? base.start, 0), 24 * 60 - 1),
            end: min(max((try? c.decodeIfPresent(Int.self, forKey: .end)) ?? base.end, 0), 24 * 60),
            skipHolidays: (try? c.decodeIfPresent(Bool.self, forKey: .skipHolidays)) ?? false
        )
    }
}

/// Uma regra de rede: conectado a este Wi-Fi, vale este perfil (acima das regras de horário).
public struct WifiRule: Codable, Equatable, Identifiable {
    public var id: String
    /// Nome da rede (SSID), como o macOS mostra.
    public var ssid: String
    public var profileID: String

    public init(id: String = UUID().uuidString, ssid: String, profileID: String) {
        self.id = id
        self.ssid = ssid
        self.profileID = profileID
    }
}

/// Ajustes › Perfis › Trocar o perfil sozinho (regras de Wi-Fi e de horário).
public struct ProfileSchedule: Codable, Equatable {
    public var enabled: Bool
    /// Vêm antes das regras de horário; a primeira da lista com a rede conectada vale.
    public var wifiRules: [WifiRule]
    public var rules: [ScheduleRule]
    /// Perfil fora de toda regra.
    public var fallbackProfile: String
    /// Calendário (pelo nome) com os feriados, para "Pular feriados".
    public var holidayCalendar: String?

    public init(enabled: Bool = false, wifiRules: [WifiRule] = [], rules: [ScheduleRule] = [],
                fallbackProfile: String = Profile.defaultID, holidayCalendar: String? = nil) {
        self.enabled = enabled
        self.wifiRules = wifiRules
        self.rules = rules
        self.fallbackProfile = fallbackProfile
        self.holidayCalendar = holidayCalendar
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            enabled: (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? false,
            wifiRules: (try? c.decodeIfPresent([WifiRule].self, forKey: .wifiRules)) ?? [],
            rules: (try? c.decodeIfPresent([ScheduleRule].self, forKey: .rules)) ?? [],
            fallbackProfile: (try? c.decodeIfPresent(String.self, forKey: .fallbackProfile)) ?? Profile.defaultID,
            holidayCalendar: try? c.decodeIfPresent(String.self, forKey: .holidayCalendar)
        )
    }
}

/// Uma regra que perde para outra num trecho em comum (para a nota na lista de regras).
public struct ScheduleOverlap: Equatable {
    public var loser: String
    public var winner: String
}

/// A reunião que está valendo agora (eventos colados ou sobrepostos viram uma só, sem pisca-pisca).
public struct MeetingSpan: Equatable {
    /// Identifica a reunião (o primeiro evento da sequência), para lembrar uma troca manual feita durante ela.
    public var key: String
    public var title: String
    public var end: Date
}

/// Por que o perfil ativo é o que é (linha do menu).
public enum AutomationReason: Equatable {
    /// Escolha sua (ou sem automação).
    case manual
    /// Conectado a uma rede com regra.
    case wifi(WifiRule)
    case rule(ScheduleRule, until: Date)
    case fallback
    case meeting(MeetingSpan)
}

/// O que aplicar agora.
public struct AutomationResult: Equatable {
    public var profileID: String
    /// Menos movimento nas páginas (reunião com "Menos movimento").
    public var calm: Bool
    /// Pausar as páginas (reunião com "Pausar").
    public var pause: Bool
    public var reason: AutomationReason
}

/// Troca manual: vale até o trecho mudar (`scheduleKey`). Feita durante uma reunião, também desliga os
/// efeitos de reunião até ela acabar (`meetingUntil`), e depois não volta para o perfil de antes.
public struct ManualOverride: Equatable {
    public var profileID: String
    public var scheduleKey: String
    public var meetingUntil: Date?

    public init(profileID: String, scheduleKey: String, meetingUntil: Date? = nil) {
        self.profileID = profileID
        self.scheduleKey = scheduleKey
        self.meetingUntil = meetingUntil
    }
}

public enum ProfileAutomation {
    /// Eventos separados por até isto contam como a mesma reunião.
    public static let meetingGap: TimeInterval = 60

    // MARK: - Regras de horário

    /// Regras valendo em `now`, já sem as de feriado.
    public static func activeRules(_ schedule: ProfileSchedule, now: Date, holiday: (Date) -> Bool,
                                   calendar: Calendar = .current) -> [(rule: ScheduleRule, until: Date)] {
        guard schedule.enabled else { return [] }
        let today = calendar.startOfDay(for: now)
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        var found: [(ScheduleRule, Date)] = []
        for rule in schedule.rules {
            // A regra começa hoje, ou começou ontem e atravessa a meia-noite.
            for dayOffset in [0, -1] {
                guard let day = calendar.date(byAdding: .day, value: dayOffset, to: today) else { continue }
                guard rule.weekdays.contains(calendar.component(.weekday, from: day)) else { continue }
                let crosses = rule.end <= rule.start
                let inside: Bool
                if dayOffset == 0 {
                    inside = minute >= rule.start && (crosses || minute < rule.end)
                } else {
                    inside = crosses && minute < rule.end
                }
                guard inside else { continue }
                if rule.skipHolidays && holiday(day) { continue }
                guard let startDate = calendar.date(byAdding: .minute, value: rule.start, to: day),
                      let until = calendar.date(byAdding: .minute, value: rule.length, to: startDate) else { continue }
                found.append((rule, until))
                break
            }
        }
        return found
    }

    /// A que vale entre as ativas: a mais curta; empatando, a de cima da lista.
    public static func winner(_ active: [(rule: ScheduleRule, until: Date)], order: [ScheduleRule])
        -> (rule: ScheduleRule, until: Date)? {
        let position = { (r: ScheduleRule) in order.firstIndex { $0.id == r.id } ?? Int.max }
        return active.min { a, b in
            a.rule.length != b.rule.length ? a.rule.length < b.rule.length : position(a.rule) < position(b.rule)
        }
    }

    /// Regra de Wi-Fi da rede conectada (a primeira da lista).
    public static func wifiRule(_ schedule: ProfileSchedule, ssid: String?) -> WifiRule? {
        guard schedule.enabled, let ssid, !ssid.isEmpty else { return nil }
        return schedule.wifiRules.first { $0.ssid == ssid }
    }

    /// Identifica o trecho em que estamos: muda ao trocar de rede com regra, ou quando uma regra de
    /// horário começa ou termina. Uma troca manual vale até ele mudar.
    public static func scheduleKey(_ schedule: ProfileSchedule, now: Date, ssid: String? = nil, holiday: (Date) -> Bool,
                                   calendar: Calendar = .current) -> String {
        guard schedule.enabled else { return "off" }
        if let wifi = wifiRule(schedule, ssid: ssid) { return "wifi:\(wifi.id)" }
        let active = activeRules(schedule, now: now, holiday: holiday, calendar: calendar)
        guard let win = winner(active, order: schedule.rules) else { return "fallback" }
        return "\(win.rule.id)@\(Int(win.until.timeIntervalSince1970))"
    }

    /// Pares de regras com dia e horário em comum: a que perde e a que vence.
    public static func overlaps(_ rules: [ScheduleRule]) -> [ScheduleOverlap] {
        var out: [ScheduleOverlap] = []
        for (i, a) in rules.enumerated() {
            for b in rules[(i + 1)...] where intersects(a, b) {
                let bWins = b.length < a.length
                out.append(ScheduleOverlap(loser: bWins ? a.id : b.id, winner: bWins ? b.id : a.id))
            }
        }
        return out
    }

    /// Trechos da semana (em minutos desde domingo 00:00) que a regra ocupa.
    private static func spans(_ rule: ScheduleRule) -> [ClosedRange<Int>] {
        let week = 7 * 24 * 60
        return rule.weekdays.flatMap { day -> [ClosedRange<Int>] in
            let start = (day - 1) * 24 * 60 + rule.start
            let end = start + rule.length - 1
            return end < week ? [start...end] : [start...(week - 1), 0...(end - week)]
        }
    }

    private static func intersects(_ a: ScheduleRule, _ b: ScheduleRule) -> Bool {
        spans(a).contains { x in spans(b).contains { y in x.overlaps(y) } }
    }

    // MARK: - Feriados e reuniões

    /// Dia com evento de dia inteiro no calendário de feriados.
    public static func isHoliday(_ day: Date, events: [AgendaEvent], holidayCalendar: String?,
                                 calendar: Calendar = .current) -> Bool {
        guard let holidayCalendar, !holidayCalendar.isEmpty else { return false }
        let start = calendar.startOfDay(for: day)
        let middle = start.addingTimeInterval(12 * 3600).timeIntervalSince1970 * 1000
        return events.contains { $0.allDay && $0.calendar == holidayCalendar && $0.start <= middle && middle < $0.end }
    }

    /// Reunião valendo agora para estes calendários (vazio = todos). Dia inteiro e "livre" não contam.
    public static func meeting(at now: Date, events: [AgendaEvent], calendars: [String]) -> MeetingSpan? {
        let ms = now.timeIntervalSince1970 * 1000
        let busy = events
            .filter { !$0.allDay && $0.busy && (calendars.isEmpty || calendars.contains($0.calendar)) }
            .sorted { $0.start < $1.start }
        guard let first = busy.first(where: { $0.start <= ms && ms < $0.end }) else { return nil }
        // Começo da sequência (reuniões coladas antes) e fim (coladas depois).
        var startEvent = first
        var changed = true
        while changed {
            changed = false
            if let earlier = busy.first(where: { $0.start < startEvent.start && $0.end + meetingGap * 1000 >= startEvent.start }) {
                startEvent = earlier
                changed = true
            }
        }
        var end = busy.filter { $0.start <= ms && ms < $0.end }.map(\.end).max() ?? first.end
        changed = true
        while changed {
            changed = false
            let next = busy.filter { $0.start > ms && $0.start <= end + meetingGap * 1000 }.map(\.end).max()
            if let next, next > end {
                end = next
                changed = true
            }
        }
        return MeetingSpan(key: "\(startEvent.id)|\(Int(startEvent.start))", title: first.title,
                           end: Date(timeIntervalSince1970: end / 1000))
    }

    // MARK: - Decisão

    /// O perfil e os efeitos que valem agora.
    /// - `current`: perfil ativo agora (sem automação nenhuma, ele continua).
    /// - `ssid`: rede Wi-Fi conectada (nil sem Wi-Fi ou sem permissão para ler o nome).
    public static func resolve(now: Date, schedule: ProfileSchedule, profiles: [Profile], events: [AgendaEvent],
                               current: String, manual: ManualOverride?, ssid: String? = nil,
                               calendar: Calendar = .current) -> AutomationResult {
        let exists = { (id: String) in profiles.contains { $0.id == id } }
        let holiday = { (day: Date) in isHoliday(day, events: events, holidayCalendar: schedule.holidayCalendar, calendar: calendar) }
        let key = scheduleKey(schedule, now: now, ssid: ssid, holiday: holiday, calendar: calendar)

        // 1. Perfil de base: troca manual (enquanto o trecho não mudar), Wi-Fi, regra de horário ou o de fora das regras.
        var base = exists(current) ? current : Profile.defaultID
        var reason = AutomationReason.manual
        let manualValid = manual.map { $0.scheduleKey == key && exists($0.profileID) } ?? false
        if let manual, manualValid {
            base = manual.profileID
        } else if let wifi = wifiRule(schedule, ssid: ssid), exists(wifi.profileID) {
            base = wifi.profileID
            reason = .wifi(wifi)
        } else if schedule.enabled {
            let active = activeRules(schedule, now: now, holiday: holiday, calendar: calendar)
            if let win = winner(active, order: schedule.rules), exists(win.rule.profileID) {
                base = win.rule.profileID
                reason = .rule(win.rule, until: win.until)
            } else if exists(schedule.fallbackProfile) {
                base = schedule.fallbackProfile
                reason = .fallback
            }
        }

        // 2. Reunião, pelo que o perfil de base pede.
        guard let profile = profiles.first(where: { $0.id == base }), profile.meeting.action != .none,
              let span = meeting(at: now, events: events, calendars: profile.meeting.calendars),
              !(manualValid && (manual?.meetingUntil.map { now < $0 } ?? false)) else {
            return AutomationResult(profileID: base, calm: false, pause: false, reason: reason)
        }
        switch profile.meeting.action {
        case .none:
            return AutomationResult(profileID: base, calm: false, pause: false, reason: reason)
        case .calm:
            return AutomationResult(profileID: base, calm: true, pause: false, reason: .meeting(span))
        case .pause:
            return AutomationResult(profileID: base, calm: false, pause: true, reason: .meeting(span))
        case .switchProfile:
            // O modo de reunião do destino não vale aqui: nada de cadeia nem ciclo.
            guard let target = profile.meeting.targetProfile, target != base, exists(target) else {
                return AutomationResult(profileID: base, calm: false, pause: false, reason: reason)
            }
            return AutomationResult(profileID: target, calm: false, pause: false, reason: .meeting(span))
        }
    }

    // MARK: - Próximas trocas

    /// O que as regras e a agenda conhecida vão fazer: as próximas trocas (até 8 dias) e o dia de hoje inteiro.
    /// Repete a decisão em cada instante em que uma regra ou reunião começa ou termina, com o Wi-Fi de agora.
    public static func plan(now: Date, schedule: ProfileSchedule, profiles: [Profile], events: [AgendaEvent], current: String,
                            manual: ManualOverride?, ssid: String? = nil, calendar: Calendar = .current) -> ProfilePlan {
        let today = calendar.startOfDay(for: now)
        let day = { (offset: Int) in calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        var marks: Set<Date> = []
        if schedule.enabled {
            for rule in schedule.rules {
                for offset in -1...8 where rule.weekdays.contains(calendar.component(.weekday, from: day(offset))) {
                    guard let start = calendar.date(byAdding: .minute, value: rule.start, to: day(offset)),
                          let end = calendar.date(byAdding: .minute, value: rule.length, to: start) else { continue }
                    marks.formUnion([start, end])
                }
            }
        }
        if profiles.contains(where: { $0.meeting.action == .switchProfile }) {
            for event in events where event.busy && !event.allDay {
                marks.formUnion([event.start, event.end].map { Date(timeIntervalSince1970: $0 / 1000) })
            }
        }
        let holiday = { (day: Date) in isHoliday(day, events: events, holidayCalendar: schedule.holidayCalendar, calendar: calendar) }
        var plan = ProfilePlan()

        /// As trocas entre dois instantes, partindo do que vale no primeiro.
        func steps(from start: Date, to end: Date, manual: ManualOverride?, limit: Int = .max) -> [ProfileStep] {
            var manual = manual
            let decide = { (time: Date, current: String, manual: ManualOverride?) in
                resolve(now: time, schedule: schedule, profiles: profiles, events: events, current: current, manual: manual,
                        ssid: ssid, calendar: calendar)
            }
            let first = decide(start, current, manual)
            var found = [ProfileStep(at: start, profile: first.profileID, kind: first.reason.kind)]
            for time in marks.filter({ $0 > start && $0 < end }).sorted() where found.count <= limit {
                // Como no app: a escolha que deixou de valer é esquecida.
                if let choice = manual, choice.scheduleKey != scheduleKey(schedule, now: time, ssid: ssid, holiday: holiday, calendar: calendar) {
                    manual = nil
                    plan.chosenUntil = time.milliseconds
                }
                let result = decide(time, found[found.count - 1].profile, manual)
                if result.profileID != found[found.count - 1].profile {
                    found.append(ProfileStep(at: time, profile: result.profileID, kind: result.reason.kind))
                }
            }
            return found
        }
        plan.day = steps(from: today, to: day(1), manual: nil)
        plan.next = Array(steps(from: now, to: day(8), manual: manual, limit: 5).dropFirst())
        return plan
    }

    /// A agenda precisa ser lida (para reuniões ou feriados)?
    public static func needsCalendar(schedule: ProfileSchedule, profiles: [Profile]) -> Bool {
        profiles.contains { $0.meeting.action != .none }
            || (schedule.enabled && schedule.holidayCalendar != nil && schedule.rules.contains(where: \.skipHolidays))
    }
}
