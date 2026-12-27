import XCTest
@testable import DeskWebCore

final class ProfileAutomationTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// Segunda-feira, 14/12/2026, na hora pedida (UTC).
    private func monday(_ hour: Int, _ minute: Int = 0, plusDays: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 14 + plusDays, hour: hour, minute: minute))!
    }

    private let work = Profile(id: "work", name: "Trabalho")
    private let focus = Profile(id: "focus", name: "Foco")
    private let meetingProfile = Profile(id: "meeting", name: "Reunião")
    private var profiles: [Profile] { [Profile(id: Profile.defaultID, name: "Padrão"), work, focus, meetingProfile] }

    private func event(_ id: String, _ start: Date, _ end: Date, calendar: String = "Trabalho",
                       allDay: Bool = false, busy: Bool = true) -> AgendaEvent {
        AgendaEvent(id: id, title: id, start: start.timeIntervalSince1970 * 1000, end: end.timeIntervalSince1970 * 1000,
                    allDay: allDay, calendar: calendar, busy: busy)
    }

    private func resolve(_ now: Date, _ schedule: ProfileSchedule, profiles: [Profile]? = nil, events: [AgendaEvent] = [],
                         current: String = Profile.defaultID, manual: ManualOverride? = nil, ssid: String? = nil) -> AutomationResult {
        ProfileAutomation.resolve(now: now, schedule: schedule, profiles: profiles ?? self.profiles, events: events,
                                  current: current, manual: manual, ssid: ssid, calendar: cal)
    }

    private let weekdays = ScheduleRule(id: "w", profileID: "work", weekdays: [2, 3, 4, 5, 6], start: 9 * 60, end: 18 * 60)
    private let mondayFocus = ScheduleRule(id: "f", profileID: "focus", weekdays: [2], start: 14 * 60, end: 15 * 60)

    // MARK: - Horário

    func testRuleAppliesInsideWindowAndFallbackOutside() {
        let plan = ProfileSchedule(enabled: true, rules: [weekdays])
        XCTAssertEqual(resolve(monday(10), plan).profileID, "work")
        XCTAssertEqual(resolve(monday(18), plan).profileID, Profile.defaultID) // fim exclusivo
        XCTAssertEqual(resolve(monday(10, plusDays: 5), plan).profileID, Profile.defaultID) // sábado
        XCTAssertEqual(resolve(monday(19), plan).reason, .fallback)
    }

    func testDisabledScheduleKeepsCurrentProfile() {
        let plan = ProfileSchedule(enabled: false, rules: [weekdays])
        let result = resolve(monday(10), plan, current: "focus")
        XCTAssertEqual(result.profileID, "focus")
        XCTAssertEqual(result.reason, .manual)
    }

    func testShorterRuleWinsAndTieGoesToFirst() {
        let plan = ProfileSchedule(enabled: true, rules: [weekdays, mondayFocus])
        XCTAssertEqual(resolve(monday(14, 30), plan).profileID, "focus")
        XCTAssertEqual(resolve(monday(15), plan).profileID, "work")
        let twin = ScheduleRule(id: "t", profileID: "meeting", weekdays: [2], start: 14 * 60, end: 15 * 60)
        XCTAssertEqual(resolve(monday(14, 30), ProfileSchedule(enabled: true, rules: [mondayFocus, twin])).profileID, "focus")
    }

    func testRuleCrossingMidnightCountsFromItsStartDay() {
        // Domingo 22h às 6h: vale domingo à noite e segunda de madrugada, não segunda à noite.
        let night = ScheduleRule(id: "n", profileID: "focus", weekdays: [1], start: 22 * 60, end: 6 * 60)
        let plan = ProfileSchedule(enabled: true, rules: [night])
        XCTAssertEqual(resolve(monday(5), plan).profileID, "focus")
        XCTAssertEqual(resolve(monday(23, 0, plusDays: -1), plan).profileID, "focus")
        XCTAssertEqual(resolve(monday(23), plan).profileID, Profile.defaultID)
        XCTAssertEqual(night.length, 8 * 60)
    }

    func testOverlapsReportLoserAndWinner() {
        let overlaps = ProfileAutomation.overlaps([weekdays, mondayFocus])
        XCTAssertEqual(overlaps, [ScheduleOverlap(loser: "w", winner: "f")])
        let evening = ScheduleRule(id: "e", profileID: "focus", weekdays: [2], start: 19 * 60, end: 20 * 60)
        XCTAssertTrue(ProfileAutomation.overlaps([weekdays, evening]).isEmpty)
    }

    func testHolidaySkipsRuleOnlyWhenAsked() {
        var rule = weekdays
        rule.skipHolidays = true
        let holiday = event("Feriado", monday(0), monday(0, plusDays: 1), calendar: "Feriados", allDay: true)
        let plan = ProfileSchedule(enabled: true, rules: [rule], holidayCalendar: "Feriados")
        XCTAssertEqual(resolve(monday(10), plan, events: [holiday]).profileID, Profile.defaultID)
        XCTAssertEqual(resolve(monday(10, plusDays: 1), plan, events: [holiday]).profileID, "work")
        let ignoring = ProfileSchedule(enabled: true, rules: [weekdays], holidayCalendar: "Feriados")
        XCTAssertEqual(resolve(monday(10), ignoring, events: [holiday]).profileID, "work")
        let noCalendar = ProfileSchedule(enabled: true, rules: [rule])
        XCTAssertEqual(resolve(monday(10), noCalendar, events: [holiday]).profileID, "work")
    }

    func testManualChoiceLastsUntilScheduleChanges() {
        let plan = ProfileSchedule(enabled: true, rules: [weekdays])
        let key = ProfileAutomation.scheduleKey(plan, now: monday(10), holiday: { _ in false }, calendar: cal)
        let manual = ManualOverride(profileID: "focus", scheduleKey: key)
        XCTAssertEqual(resolve(monday(11), plan, manual: manual).profileID, "focus")
        XCTAssertEqual(resolve(monday(11), plan, manual: manual).reason, .manual)
        XCTAssertEqual(resolve(monday(18, 30), plan, manual: manual).profileID, Profile.defaultID) // a regra terminou
    }

    // MARK: - Wi-Fi

    func testWifiRuleBeatsScheduleAndFallback() {
        let wifi = WifiRule(id: "office", ssid: "Escritorio", profileID: "meeting")
        let plan = ProfileSchedule(enabled: true, wifiRules: [wifi], rules: [weekdays, mondayFocus])
        XCTAssertEqual(resolve(monday(14, 30), plan, ssid: "Escritorio").profileID, "meeting")
        XCTAssertEqual(resolve(monday(20), plan, ssid: "Escritorio").reason, .wifi(wifi))
        XCTAssertEqual(resolve(monday(14, 30), plan, ssid: "Casa").profileID, "focus")
        XCTAssertEqual(resolve(monday(14, 30), plan, ssid: nil).profileID, "focus")
        let off = ProfileSchedule(enabled: false, wifiRules: [wifi])
        XCTAssertEqual(resolve(monday(14, 30), off, current: "work", ssid: "Escritorio").profileID, "work")
    }

    func testManualChoiceOnWifiLastsUntilNetworkChanges() {
        let wifi = WifiRule(id: "office", ssid: "Escritorio", profileID: "work")
        let plan = ProfileSchedule(enabled: true, wifiRules: [wifi], rules: [mondayFocus])
        let key = ProfileAutomation.scheduleKey(plan, now: monday(10), ssid: "Escritorio", holiday: { _ in false }, calendar: cal)
        let manual = ManualOverride(profileID: "focus", scheduleKey: key)
        // No mesmo Wi-Fi, mesmo com uma regra de horário começando, a escolha continua (o Wi-Fi manda).
        XCTAssertEqual(resolve(monday(14, 30), plan, manual: manual, ssid: "Escritorio").profileID, "focus")
        XCTAssertEqual(resolve(monday(16), plan, manual: manual, ssid: "Casa").profileID, Profile.defaultID)
    }

    // MARK: - Reuniões

    private func profilesWith(_ id: String, _ meeting: MeetingSettings) -> [Profile] {
        profiles.map { p in
            var p = p
            if p.id == id { p.meeting = meeting }
            return p
        }
    }

    func testMeetingCalmAndPause() {
        let plan = ProfileSchedule(enabled: true, rules: [weekdays])
        let call = event("Daily", monday(10), monday(10, 30))
        let calm = resolve(monday(10, 10), plan, profiles: profilesWith("work", MeetingSettings(action: .calm)), events: [call])
        XCTAssertEqual(calm.profileID, "work")
        XCTAssertTrue(calm.calm)
        XCTAssertFalse(calm.pause)
        let pause = resolve(monday(10, 10), plan, profiles: profilesWith("work", MeetingSettings(action: .pause)), events: [call])
        XCTAssertTrue(pause.pause)
        XCTAssertFalse(resolve(monday(10, 31), plan, profiles: profilesWith("work", MeetingSettings(action: .calm)), events: [call]).calm)
    }

    func testMeetingIgnoresAllDayFreeAndOtherCalendars() {
        let plan = ProfileSchedule(enabled: true, rules: [weekdays])
        let settings = MeetingSettings(action: .calm, calendars: ["Trabalho"])
        let list = profilesWith("work", settings)
        let at = monday(10, 10)
        XCTAssertFalse(resolve(at, plan, profiles: list, events: [event("Folga", monday(0), monday(0, plusDays: 1), allDay: true)]).calm)
        XCTAssertFalse(resolve(at, plan, profiles: list, events: [event("Almoço", monday(10), monday(11), busy: false)]).calm)
        XCTAssertFalse(resolve(at, plan, profiles: list, events: [event("Dentista", monday(10), monday(11), calendar: "Pessoal")]).calm)
        XCTAssertTrue(resolve(at, plan, profiles: list, events: [event("Daily", monday(10), monday(11))]).calm)
    }

    func testSwitchProfileDuringMeetingWithoutChains() {
        let plan = ProfileSchedule(enabled: true, rules: [weekdays])
        var list = profilesWith("work", MeetingSettings(action: .switchProfile, targetProfile: "meeting"))
        // O destino quer voltar para o Trabalho em reunião: não vale (sem ciclo).
        list = list.map { p in
            var p = p
            if p.id == "meeting" { p.meeting = MeetingSettings(action: .switchProfile, targetProfile: "work") }
            return p
        }
        let call = event("Daily", monday(10), monday(10, 30))
        let during = resolve(monday(10, 10), plan, profiles: list, events: [call])
        XCTAssertEqual(during.profileID, "meeting")
        if case .meeting(let span) = during.reason {
            XCTAssertEqual(span.end, monday(10, 30))
        } else {
            XCTFail("esperava reunião")
        }
        XCTAssertEqual(resolve(monday(10, 31), plan, profiles: list, events: [call]).profileID, "work") // volta sozinho
        // Destino apagado ou o próprio perfil: fica no perfil.
        let missing = profilesWith("work", MeetingSettings(action: .switchProfile, targetProfile: "sumiu"))
        XCTAssertEqual(resolve(monday(10, 10), plan, profiles: missing, events: [call]).profileID, "work")
    }

    func testBackToBackMeetingsAreOneSpan() {
        let first = event("A", monday(10), monday(10, 30))
        let second = event("B", monday(10, 30), monday(11))
        let third = event("C", monday(11, 1), monday(11, 30)) // 1 minuto depois: ainda colada
        let later = event("D", monday(13), monday(14))
        let span = ProfileAutomation.meeting(at: monday(10, 45), events: [later, third, second, first], calendars: [])
        XCTAssertEqual(span?.end, monday(11, 30))
        XCTAssertEqual(span?.key, ProfileAutomation.meeting(at: monday(10, 5), events: [first, second, third], calendars: [])?.key)
    }

    func testManualChoiceDuringMeetingWinsUntilScheduleChanges() {
        let plan = ProfileSchedule(enabled: true, rules: [weekdays])
        let list = profilesWith("work", MeetingSettings(action: .switchProfile, targetProfile: "meeting"))
        let call = event("Daily", monday(10), monday(10, 30))
        let key = ProfileAutomation.scheduleKey(plan, now: monday(10, 10), holiday: { _ in false }, calendar: cal)
        let span = ProfileAutomation.meeting(at: monday(10, 10), events: [call], calendars: [])!
        let manual = ManualOverride(profileID: "focus", scheduleKey: key, meetingUntil: span.end)
        XCTAssertEqual(resolve(monday(10, 15), plan, profiles: list, events: [call], manual: manual).profileID, "focus")
        // A reunião acabou: não volta para o perfil anterior, fica na escolha.
        XCTAssertEqual(resolve(monday(10, 45), plan, profiles: list, events: [call], manual: manual).profileID, "focus")
    }

    func testNeedsCalendar() {
        XCTAssertFalse(ProfileAutomation.needsCalendar(schedule: ProfileSchedule(), profiles: profiles))
        XCTAssertTrue(ProfileAutomation.needsCalendar(schedule: ProfileSchedule(), profiles: profilesWith("work", MeetingSettings(action: .calm))))
        var rule = weekdays
        rule.skipHolidays = true
        XCTAssertTrue(ProfileAutomation.needsCalendar(schedule: ProfileSchedule(enabled: true, rules: [rule], holidayCalendar: "Feriados"), profiles: profiles))
    }

    // MARK: - Gravação

    func testOldProfilesAndEventsDecodeWithDefaults() throws {
        let profile = try JSONDecoder().decode(Profile.self, from: Data(#"{"id":"x","name":"X"}"#.utf8))
        XCTAssertEqual(profile.meeting, MeetingSettings())
        let ev = try JSONDecoder().decode(AgendaEvent.self, from: Data(#"{"id":"e","title":"T","start":1,"end":2,"allDay":false,"calendar":"C"}"#.utf8))
        XCTAssertTrue(ev.busy)
        let plan = try JSONDecoder().decode(ProfileSchedule.self, from: Data(#"{"enabled":true}"#.utf8))
        XCTAssertEqual(plan.wifiRules, [])
        XCTAssertEqual(plan.fallbackProfile, Profile.defaultID)
    }

    func testDeletingProfileCleansRulesAndMeetingTargets() {
        let suite = "ProfileAutomationTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ScreenStore(defaults: defaults)
        let target = store.createProfile(name: "Reunião", symbol: .star, color: .blue, copying: nil)
        let source = store.createProfile(name: "Trabalho", symbol: .star, color: .blue, copying: nil)
        store.updateProfile(source.id) { $0.meeting = MeetingSettings(action: .switchProfile, targetProfile: target.id) }
        store.schedule = ProfileSchedule(enabled: true, wifiRules: [WifiRule(ssid: "X", profileID: target.id)],
                                         rules: [ScheduleRule(profileID: target.id)], fallbackProfile: target.id)
        XCTAssertTrue(store.deleteProfile(target.id))
        XCTAssertEqual(store.profile(source.id)?.meeting.action, MeetingAction.none)
        XCTAssertTrue(store.schedule.rules.isEmpty)
        XCTAssertTrue(store.schedule.wifiRules.isEmpty)
        XCTAssertEqual(store.schedule.fallbackProfile, Profile.defaultID)
    }

    // MARK: - Próximas trocas

    private func steps(_ found: [ProfileStep]) -> [String] {
        found.map { step in
            let minutes = Int(step.at / 1000 - monday(0).timeIntervalSince1970) / 60
            return "\(minutes / 1440)d\(minutes % 1440 / 60)h \(step.profile) \(step.kind)"
        }
    }

    private func plan(_ now: Date, _ schedule: ProfileSchedule, events: [AgendaEvent] = [], manual: ManualOverride? = nil,
                      ssid: String? = nil) -> ProfilePlan {
        var work = work
        work.meeting = MeetingSettings(action: .switchProfile, targetProfile: "meeting")
        return ProfileAutomation.plan(now: now, schedule: schedule, profiles: [Profile(id: Profile.defaultID, name: "Padrão"), work, focus, meetingProfile],
                                      events: events, current: "work", manual: manual, ssid: ssid, calendar: cal)
    }

    func testPlanFollowsRulesAndMeetings() {
        let schedule = ProfileSchedule(enabled: true, rules: [weekdays, mondayFocus])
        let found = plan(monday(17, 40), schedule, events: [event("r", monday(10, plusDays: 1), monday(11, plusDays: 1))])
        XCTAssertEqual(steps(found.next), ["0d18h default fallback", "1d9h work rule", "1d10h meeting meeting", "1d11h work rule", "1d18h default fallback"])
        XCTAssertEqual(steps(found.day), ["0d0h default fallback", "0d9h work rule", "0d14h focus rule", "0d15h work rule", "0d18h default fallback"])
        XCTAssertNil(found.chosenUntil)
        // Sexta à tarde: a próxima regra é só na segunda.
        XCTAssertEqual(steps(plan(monday(19, plusDays: 4), schedule).next).first, "7d9h work rule")
    }

    func testPlanForgetsTheChoiceWhenItsStretchEnds() {
        let schedule = ProfileSchedule(enabled: true, rules: [weekdays])
        let manual = ManualOverride(profileID: "focus", scheduleKey: "fallback")
        // De noite, Foco até as 9h. Às 18h o trecho é "fora das regras" de novo, e a escolha não volta.
        let found = plan(monday(20), schedule, manual: manual)
        XCTAssertEqual(steps(found.next).prefix(2), ["1d9h work rule", "1d18h default fallback"])
        XCTAssertEqual(found.chosenUntil, monday(9, plusDays: 1).timeIntervalSince1970 * 1000)
    }

    func testPlanOnWifiAndWithoutRulesHasNoTimes() {
        let wifi = ProfileSchedule(enabled: true, wifiRules: [WifiRule(id: "o", ssid: "Casa", profileID: "focus")], rules: [weekdays])
        XCTAssertEqual(plan(monday(10), wifi, ssid: "Casa").next, [])
        let off = plan(monday(10), ProfileSchedule(rules: [weekdays]))
        XCTAssertEqual(off.next, [])
        XCTAssertEqual(steps(off.day), ["0d0h work manual"])
    }

    func testProfileMessagesFromThePage() {
        let parse = { (body: [String: Any]) in PageMessage.parse(body.merging(["type": "profile"]) { $1 }) }
        XCTAssertEqual(parse(["action": "switch", "id": "p1", "where": "desk", "widget": "perfil"]), .profile(.activate("p1", on: .desk, widget: "perfil")))
        XCTAssertEqual(parse(["action": "switch", "id": "p1", "where": "all", "widget": ""]), .profile(.activate("p1", on: .all, widget: nil)))
        XCTAssertEqual(parse(["action": "resume", "id": ""]), .profile(.resume))
        XCTAssertNil(parse(["action": "switch", "id": "", "where": "all"]))
        XCTAssertNil(parse(["action": "switch", "id": "p1", "where": "outra"]))
        XCTAssertNil(parse(["action": "delete", "id": "p1"]))
    }
}
