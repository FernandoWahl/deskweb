import Foundation
import DeskWebCore

/// Troca de perfil sozinha (regras de Wi-Fi e de horário) e o que cada perfil faz durante reuniões.
/// A decisão é do `ProfileAutomation` (puro); aqui ficam o relógio, a troca manual e a aplicação.
final class ProfileAutomationController: ObservableObject {
    /// Por que o perfil ativo é o que é (linha do menu e dos Ajustes).
    @Published private(set) var reason: AutomationReason = .manual
    /// Menos movimento por reunião ("Durante reuniões › Menos movimento").
    @Published private(set) var calm = false
    /// Existe uma troca manual valendo por cima das regras.
    @Published private(set) var hasManualChoice = false
    /// Próximas trocas e o dia de hoje, para os widgets de perfil.
    private(set) var plan = ProfilePlan()
    /// Trocas desde que o app abriu, da mais antiga para a mais nova.
    private(set) var history: [ProfileSwitch] = []

    let wifi = WifiMonitor()

    private let store: ScreenStore
    private weak var manager: WallpaperManager?
    private var manual: ManualOverride?
    private var timer: Timer?
    private var events: () -> [AgendaEvent]

    init(store: ScreenStore, manager: WallpaperManager, events: @escaping () -> [AgendaEvent]) {
        self.store = store
        self.manager = manager
        self.events = events
        wifi.onChange = { [weak self] in self?.evaluate() }
    }

    deinit {
        timer?.invalidate()
    }

    /// Liga o relógio (a cada 30 s, para pegar o começo e o fim de regras e reuniões) e o Wi-Fi conforme as regras.
    func start() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            self?.wifi.refresh()
            self?.evaluate()
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        configure()
    }

    /// Regras ou perfis mudaram nos Ajustes.
    func configure() {
        let schedule = store.schedule
        wifi.apply(wanted: schedule.enabled && !schedule.wifiRules.isEmpty)
        evaluate()
    }

    /// A agenda precisa ser lida (reuniões ou feriados), mesmo com o widget de Agenda desligado.
    var needsCalendar: Bool {
        ProfileAutomation.needsCalendar(schedule: store.schedule, profiles: store.profiles)
    }

    /// Você escolheu um perfil (menu, Ajustes, atalho ou MCP): vale até o trecho mudar e, se for no meio
    /// de uma reunião, desliga os efeitos dela até ela acabar.
    func noteManual(_ profileID: String, from previous: String) {
        let now = Date()
        remember(ProfileSwitch(at: now, profile: profileID, from: previous, kind: AutomationReason.manual.kind))
        let schedule = store.schedule
        let key = ProfileAutomation.scheduleKey(schedule, now: now, ssid: wifi.ssid, holiday: holiday)
        var meetingUntil: Date?
        if case .meeting(let span) = reason { meetingUntil = span.end }
        manual = ManualOverride(profileID: profileID, scheduleKey: key, meetingUntil: meetingUntil)
        evaluate()
    }

    private func remember(_ change: ProfileSwitch) {
        history = history.suffix(19) + [change]
    }

    /// Volta a seguir as regras agora (some a troca manual).
    func resumeAutomatic() {
        manual = nil
        evaluate()
    }

    /// Decide e aplica: perfil, menos movimento e pausa.
    func evaluate() {
        guard let manager else { return }
        let now = Date()
        let schedule = store.schedule
        let result = ProfileAutomation.resolve(
            now: now, schedule: schedule, profiles: store.profiles, events: events(),
            current: store.activeProfileID, manual: manual, ssid: wifi.ssid
        )
        // A troca manual que já não vale (o trecho mudou) é esquecida.
        if let current = manual,
           current.scheduleKey != ProfileAutomation.scheduleKey(schedule, now: now, ssid: wifi.ssid, holiday: holiday) {
            manual = nil
        }
        let previous = store.activeProfileID
        if result.profileID != previous {
            manager.switchProfileAutomatically(result.profileID)
            remember(ProfileSwitch(at: now, profile: result.profileID, from: previous, kind: result.reason.kind))
        }
        if result.calm != calm { calm = result.calm }
        manager.energy.meeting = result.pause
        if result.reason != reason { reason = result.reason }
        let hasManual = manual != nil && schedule.enabled
        if hasManual != hasManualChoice { hasManualChoice = hasManual }
        plan = ProfileAutomation.plan(
            now: now, schedule: schedule, profiles: store.profiles, events: events(),
            current: store.activeProfileID, manual: manual, ssid: wifi.ssid
        )
        manager.refreshContexts() // só chega à página o que mudou
    }

    private func holiday(_ day: Date) -> Bool {
        let schedule = store.schedule
        return ProfileAutomation.isHoliday(day, events: events(), holidayCalendar: schedule.holidayCalendar)
    }
}

extension AutomationReason {
    /// Complemento da linha do perfil no menu: "por regra até 15:00", "no Wi-Fi Escritório"… (nil = nada a dizer).
    func detail(format: (Date) -> String) -> String? {
        switch self {
        case .manual, .fallback:
            return nil
        case .wifi(let rule):
            return String(localized: "no Wi-Fi \(rule.ssid)", bundle: .ui)
        case .rule(_, let until):
            return String(localized: "por regra até \(format(until))", bundle: .ui)
        case .meeting(let span):
            return String(localized: "reunião até \(format(span.end))", bundle: .ui)
        }
    }
}
