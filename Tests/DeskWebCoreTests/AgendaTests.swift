import XCTest
@testable import DeskWebCore

final class AgendaTests: XCTestCase {
    private func event(_ title: String, _ start: Double, allDay: Bool = false, id: String? = nil) -> AgendaEvent {
        AgendaEvent(id: id ?? title, title: title, start: start, end: start + 1, allDay: allDay, calendar: "Casa")
    }

    func testWindowGoesFromStartOfTodayToSevenDaysAhead() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 15, minute: 30))!
        let window = Agenda.window(now: now, calendar: calendar)
        XCTAssertEqual(window.start, calendar.date(from: DateComponents(year: 2026, month: 12, day: 12))!)
        XCTAssertEqual(window.end, calendar.date(from: DateComponents(year: 2026, month: 12, day: 19))!)
    }

    func testEventsSortByStartWithAllDayFirstAndNoRepeats() {
        let sorted = Agenda.sortedEvents([
            event("Reunião", 200),
            event("Feriado", 100, allDay: true),
            event("Almoço", 100),
            event("Reunião", 200), // mesma ocorrência repetida
            event("Reunião", 300), // outra ocorrência do mesmo evento repetido
        ])
        XCTAssertEqual(sorted.map(\.title), ["Feriado", "Almoço", "Reunião", "Reunião"])
        XCTAssertEqual(sorted.map(\.start), [100, 100, 200, 300])
    }

    func testEventsAreCapped() {
        let many = (0..<(Agenda.maxEvents + 20)).map { event("E\($0)", Double($0)) }
        XCTAssertEqual(Agenda.sortedEvents(many).count, Agenda.maxEvents)
    }

    func testRemindersPutDueFirstThenPriority() {
        let sorted = Agenda.sortedReminders([
            AgendaReminder(id: "a", title: "Sem prazo baixa", priority: 9, list: "L"),
            AgendaReminder(id: "b", title: "Prazo depois", due: 500, list: "L"),
            AgendaReminder(id: "c", title: "Sem prazo nem prioridade", list: "L"),
            AgendaReminder(id: "d", title: "Prazo antes", due: 100, list: "L"),
            AgendaReminder(id: "e", title: "Sem prazo alta", priority: 1, list: "L"),
        ])
        XCTAssertEqual(sorted.map(\.id), ["d", "b", "e", "a", "c"])
    }

    func testHexAndTitle() {
        XCTAssertEqual(Agenda.hex(red: 1, green: 0.5, blue: 0), "#ff8000")
        XCTAssertEqual(Agenda.hex(red: 2, green: -1, blue: 0), "#ff0000")
        XCTAssertEqual(Agenda.title("  ", fallback: "Novo evento"), "Novo evento")
        XCTAssertEqual(Agenda.title(" Daily ", fallback: "x"), "Daily")
    }

    func testFeedWithoutAccessCarriesNoData() {
        let feed = CalendarFeed(access: .denied, events: [event("Segredo", 1)])
        XCTAssertTrue(feed.events.isEmpty)
        XCTAssertTrue(RemindersFeed(access: .off, items: [AgendaReminder(id: "x", title: "x", list: "L")]).items.isEmpty)
    }

    func testOldSystemSettingsDecodeWithAgendaOff() throws {
        let old = #"{"groups":["cpu"],"interval":5}"#.data(using: .utf8)!
        let settings = try JSONDecoder().decode(SystemSettings.self, from: old)
        XCTAssertFalse(settings.calendar)
        XCTAssertFalse(settings.reminders)
        let back = try JSONDecoder().decode(SystemSettings.self, from: JSONEncoder().encode(SystemSettings(calendar: true)))
        XCTAssertTrue(back.calendar)
        XCTAssertFalse(back.reminders)
    }

    func testContextSendsNullAgendaToPagesWithoutIt() throws {
        let screen = DeskContext.Screen(id: "s", name: "Tela", index: 1)
        let without = DeskContext(screen: screen, space: nil, interactive: false)
        let object = try JSONSerialization.jsonObject(with: Data(without.json().utf8)) as! [String: Any]
        XCTAssertTrue(object["calendar"] is NSNull)
        XCTAssertTrue(object["reminders"] is NSNull)

        let with = DeskContext(screen: screen, space: nil, interactive: false,
                               calendar: CalendarFeed(access: .granted, events: [event("Daily", 1)]))
        let json = try JSONSerialization.jsonObject(with: Data(with.json().utf8)) as! [String: Any]
        let calendar = json["calendar"] as! [String: Any]
        XCTAssertEqual(calendar["access"] as? String, "granted")
        XCTAssertEqual((calendar["events"] as? [[String: Any]])?.first?["title"] as? String, "Daily")
    }
}

final class MeetingLinkTests: XCTestCase {
    func testFindsTheCallLinkInUrlLocationOrNotes() {
        XCTAssertEqual(Agenda.meetingLink(url: URL(string: "https://meet.google.com/abc-defg-hij"), location: nil, notes: nil),
                       "https://meet.google.com/abc-defg-hij")
        XCTAssertEqual(Agenda.meetingLink(url: nil, location: "Sala 3 · https://empresa.zoom.us/j/123?pwd=x", notes: nil),
                       "https://empresa.zoom.us/j/123?pwd=x")
        XCTAssertEqual(Agenda.meetingLink(url: URL(string: "https://example.com/pauta"), location: nil,
                                          notes: "Entrar: https://teams.microsoft.com/l/meetup-join/19%3a"),
                       "https://teams.microsoft.com/l/meetup-join/19%3a")
    }

    func testIgnoresOtherLinks() {
        XCTAssertNil(Agenda.meetingLink(url: URL(string: "https://example.com"), location: "Sala 3", notes: "veja https://docs.example.com"))
        XCTAssertNil(Agenda.meetingLink(url: URL(string: "https://zoom.us.example.com/j/1"), location: nil, notes: nil))
        XCTAssertNil(Agenda.meetingLink(url: nil, location: nil, notes: nil))
    }
}

final class InboxLinkTests: XCTestCase {
    func testCardKeepsOnlySafeLinks() throws {
        let ok = try InboxCardInput.parse(["title": "Deploy", "url": "https://ci.example.com/run/1"]).get()
        XCTAssertEqual(ok.url, "https://ci.example.com/run/1")
        let bad = try InboxCardInput.parse(["title": "Deploy", "url": "javascript:alert(1)"]).get()
        XCTAssertNil(bad.url)
        var store = InboxStore()
        store.upsert(ok)
        XCTAssertEqual(store.cards.first?.url, "https://ci.example.com/run/1")
        store.upsert(InboxCardInput(id: store.cards.first?.id, title: "Deploy 2"))
        XCTAssertEqual(store.cards.first?.url, "https://ci.example.com/run/1") // atualizar sem url mantém o link
    }
}
