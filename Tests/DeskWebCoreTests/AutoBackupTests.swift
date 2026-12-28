import XCTest
@testable import DeskWebCore

final class AutoBackupTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }()

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func ready() -> AutoBackup {
        var auto = AutoBackup()
        auto.enabled = true
        auto.use(folder: "/a")
        return auto
    }

    func testRunsOnceADayAndCatchesUp() {
        var auto = AutoBackup()
        XCTAssertEqual([auto.keep, auto.time], [2, 720])
        auto.enabled = true
        XCTAssertFalse(auto.isDue(now: at(10, 13), calendar: calendar), "sem pasta")
        auto = ready()
        XCTAssertTrue(auto.isDue(now: at(10, 9), calendar: calendar), "o primeiro sai na hora")
        auto.finish("1", at: at(10, 9), remove: { _ in true })
        XCTAssertFalse(auto.isDue(now: at(10, 11, 59), calendar: calendar))
        XCTAssertTrue(auto.isDue(now: at(10, 12), calendar: calendar))
        auto.finish("2", at: at(10, 12), remove: { _ in true })
        XCTAssertFalse(auto.isDue(now: at(11, 11), calendar: calendar))
        XCTAssertTrue(auto.isDue(now: at(14, 8), calendar: calendar), "desligado por dias: faz ao voltar")
        XCTAssertTrue(auto.isDue(now: at(9, 8), calendar: calendar), "o relógio voltou")
        auto.use(time: 600, now: at(10, 13))
        XCTAssertFalse(auto.isDue(now: at(10, 13), calendar: calendar), "mudar o horário não faz outro na hora")
        XCTAssertTrue(auto.isDue(now: at(11, 10), calendar: calendar))
        auto.enabled = false
        XCTAssertFalse(auto.isDue(now: at(14, 13), calendar: calendar))
    }

    func testKeepsOnlyTheNewestOnesItMade() {
        var auto = ready()
        var removed: [String] = []
        for day in 1...5 { auto.finish("\(day)", at: at(day, 12)) { removed.append($0); return $0 != "2" } }
        XCTAssertEqual(removed, ["1", "2", "2", "3"]) // o que não deu para apagar é tentado de novo
        XCTAssertEqual(auto.files, ["2", "4", "5"])
        auto.keep = 0
        XCTAssertEqual(auto.keep, 1)
        auto.use(folder: "/b")
        XCTAssertEqual(auto.files, [], "o que ficou na outra pasta não é apagado")
        XCTAssertNil(auto.last)
    }

    func testNameDoesNotReplaceAnotherFile() {
        let first = AutoBackup.name(at: at(28, 7, 5), calendar: calendar) { _ in false }
        XCTAssertEqual(first, "DeskWeb auto 2026-12-28 07-05.deskwebbackup")
        XCTAssertEqual(AutoBackup.name(at: at(28, 7, 5), calendar: calendar) { $0 == first }, "DeskWeb auto 2026-12-28 07-05 (2).deskwebbackup")
    }

    func testAgentFolder() throws {
        var auto = AutoBackup()
        XCTAssertThrowsError(try auto.agentFolder(nil)) { XCTAssertTrue("\($0)".contains("Ask the user")) }
        XCTAssertThrowsError(try auto.agentFolder("copias"))
        XCTAssertEqual(try auto.agentFolder("~/copias"), NSHomeDirectory() + "/copias")
        auto.use(folder: "/ajustes")
        XCTAssertEqual(try auto.agentFolder(nil), "/ajustes")
        XCTAssertEqual(try auto.agentFolder("/outra"), "/outra")
        XCTAssertEqual(auto.folder, "/ajustes")
    }
}
