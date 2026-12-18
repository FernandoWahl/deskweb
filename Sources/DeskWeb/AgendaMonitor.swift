import AppKit
import DeskWebCore
import EventKit
import os

/// Lê Calendários e Lembretes do Mac (EventKit) para `context.calendar` e `context.reminders`.
/// Só pede permissão quando a pessoa liga em Ajustes › Monitoramento; desligado, não toca no EventKit.
final class AgendaMonitor: ObservableObject {
    @Published private(set) var calendar = CalendarFeed()
    @Published private(set) var reminders = RemindersFeed()
    /// Nomes dos calendários do Mac (para escolher quais contam como reunião e o de feriados).
    @Published private(set) var calendarNames: [String] = []
    var onUpdate: (() -> Void)?

    private static let log = Logger(subsystem: "me.fwahl.deskweb", category: "agenda")
    private let store = EKEventStore()
    private var wantsCalendar = false
    private var wantsReminders = false
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var pendingReload: DispatchWorkItem?

    deinit {
        stopObserving()
    }

    /// Liga, desliga ou mantém cada fonte conforme os ajustes e o estado do app.
    func apply(calendar: Bool, reminders: Bool, running: Bool) {
        wantsCalendar = calendar && running
        wantsReminders = reminders && running
        if wantsCalendar || wantsReminders { startObserving() } else { stopObserving() }
        prepare(.event, wanted: wantsCalendar)
        prepare(.reminder, wanted: wantsReminders)
    }

    /// Ajustes do Sistema › Privacidade › Calendários ou Lembretes, para quem negou.
    static func openPrivacySettings(for type: EKEntityType) {
        let pane = type == .event ? "Privacy_Calendars" : "Privacy_Reminders"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Permissão

    private func prepare(_ type: EKEntityType, wanted: Bool) {
        guard wanted else {
            publish(type, access: .off)
            return
        }
        switch Self.access(for: type) {
        case .granted:
            reload(type)
        case .pending:
            publish(type, access: .pending)
            request(type)
        case .denied, .off:
            publish(type, access: .denied)
        }
    }

    /// `.pending` aqui quer dizer "ainda não perguntado".
    static func access(for type: EKEntityType) -> AgendaAccess {
        let status = EKEventStore.authorizationStatus(for: type)
        if #available(macOS 14, *) {
            switch status {
            case .fullAccess: return .granted
            case .notDetermined: return .pending
            case .writeOnly, .denied, .restricted: return .denied
            @unknown default: return .denied
            }
        }
        switch status {
        case .notDetermined: return .pending
        case .denied, .restricted: return .denied
        default: return status.rawValue == 3 ? .granted : .denied // 3 = .authorized antes do macOS 14
        }
    }

    private func request(_ type: EKEntityType) {
        let done: (Bool, Error?) -> Void = { [weak self] granted, error in
            if let error { Self.log.error("pedido de acesso falhou: \(error.localizedDescription, privacy: .public)") }
            DispatchQueue.main.async {
                guard let self else { return }
                let wanted = type == .event ? self.wantsCalendar : self.wantsReminders
                guard wanted else { return }
                if granted { self.reload(type) } else { self.publish(type, access: .denied) }
            }
        }
        if #available(macOS 14, *) {
            if type == .event { store.requestFullAccessToEvents(completion: done) } else { store.requestFullAccessToReminders(completion: done) }
        } else {
            store.requestAccess(to: type, completion: done)
        }
    }

    // MARK: - Leitura

    private func reloadAll() {
        if wantsCalendar, Self.access(for: .event) == .granted { reload(.event) }
        if wantsReminders, Self.access(for: .reminder) == .granted { reload(.reminder) }
    }

    private func reload(_ type: EKEntityType) {
        if type == .event { reloadEvents() } else { reloadReminders() }
    }

    private func reloadEvents() {
        let window = Agenda.window(now: Date())
        let store = self.store
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let predicate = store.predicateForEvents(withStart: window.start, end: window.end, calendars: nil)
            let events = Agenda.sortedEvents(store.events(matching: predicate).compactMap(Self.event))
            let names = Array(Set(store.calendars(for: .event).map(\.title))).sorted { $0.localizedCompare($1) == .orderedAscending }
            DispatchQueue.main.async {
                guard let self, self.wantsCalendar else { return }
                if names != self.calendarNames { self.calendarNames = names }
                self.calendar = CalendarFeed(access: .granted, events: events)
                self.onUpdate?()
            }
        }
    }

    private func reloadReminders() {
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        store.fetchReminders(matching: predicate) { [weak self] found in
            let items = Agenda.sortedReminders((found ?? []).map(Self.reminder))
            DispatchQueue.main.async {
                guard let self, self.wantsReminders else { return }
                self.reminders = RemindersFeed(access: .granted, items: items)
                self.onUpdate?()
            }
        }
    }

    private func publish(_ type: EKEntityType, access: AgendaAccess) {
        if type == .event {
            let feed = CalendarFeed(access: access)
            guard feed != calendar else { return }
            calendar = feed
        } else {
            let feed = RemindersFeed(access: access)
            guard feed != reminders else { return }
            reminders = feed
        }
        onUpdate?()
    }

    // MARK: - Conversão

    /// Tira os cancelados e os que a própria pessoa recusou.
    private static func event(_ e: EKEvent) -> AgendaEvent? {
        if e.status == .canceled { return nil }
        if e.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined { return nil }
        guard let start = e.startDate, let end = e.endDate else { return nil }
        let location = e.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        return AgendaEvent(
            id: e.eventIdentifier ?? e.calendarItemIdentifier,
            title: Agenda.title(e.title, fallback: String(localized: "Novo evento", bundle: .ui)),
            start: start.timeIntervalSince1970 * 1000,
            end: end.timeIntervalSince1970 * 1000,
            allDay: e.isAllDay,
            calendar: e.calendar?.title ?? "",
            color: hex(e.calendar?.color),
            location: location?.isEmpty == false ? location : nil,
            busy: e.availability != .free,
            meeting: Agenda.meetingLink(url: e.url, location: e.location, notes: e.notes)
        )
    }

    private static func reminder(_ r: EKReminder) -> AgendaReminder {
        let components = r.dueDateComponents
        let due = components.flatMap { c -> Date? in
            var c = c
            if c.calendar == nil { c.calendar = .current }
            return c.date
        }
        return AgendaReminder(
            id: r.calendarItemIdentifier,
            title: Agenda.title(r.title, fallback: String(localized: "Novo lembrete", bundle: .ui)),
            due: due.map { $0.timeIntervalSince1970 * 1000 },
            dueTime: components?.hour != nil,
            priority: r.priority,
            list: r.calendar?.title ?? "",
            color: hex(r.calendar?.color)
        )
    }

    private static func hex(_ color: NSColor?) -> String? {
        guard let c = color?.usingColorSpace(.sRGB) else { return nil }
        return Agenda.hex(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent)
    }

    // MARK: - Mudanças

    private func startObserving() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.scheduleReload()
        })
        // Virou o dia: a janela de 7 dias anda.
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleReload()
        })
        let timer = Timer(timeInterval: Agenda.refreshInterval, repeats: true) { [weak self] _ in self?.reloadAll() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopObserving() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        timer?.invalidate()
        timer = nil
        pendingReload?.cancel()
    }

    /// O EventKit avisa várias vezes seguidas numa sincronização: junta em uma releitura.
    private func scheduleReload() {
        pendingReload?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reloadAll() }
        pendingReload = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }
}
