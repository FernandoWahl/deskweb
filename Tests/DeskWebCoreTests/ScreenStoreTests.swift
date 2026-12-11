import XCTest
@testable import DeskWebCore

final class ScreenStoreTests: XCTestCase {
    private var suiteName: String!
    private var store: ScreenStore!

    override func setUp() {
        suiteName = "deskweb.tests.\(UUID().uuidString)"
        store = ScreenStore(defaults: UserDefaults(suiteName: suiteName)!)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    func testNewScreenUsesDefault() {
        store.defaultURL = "https://padrao.com"
        store.register(id: "A", name: "Built-in")
        XCTAssertEqual(store.effectiveURL(for: "A"), "https://padrao.com")
        XCTAssertEqual(store.effectiveURL(for: "desconhecida"), "https://padrao.com")
    }

    func testNoDefaultIsNil() {
        XCTAssertNil(store.effectiveURL(for: "A"))
    }

    func testScreenURLOverridesAndSurvivesReconnect() {
        store.defaultURL = "https://padrao.com"
        store.register(id: "B", name: "LG")
        store.setURL("https://tela-b.com", for: "B")
        store.register(id: "B", name: "LG UltraFine") // reconectou com outro nome
        XCTAssertEqual(store.effectiveURL(for: "B"), "https://tela-b.com")
        XCTAssertEqual(store.record(for: "B")?.name, "LG UltraFine")
    }

    func testEmptyURLFallsBackToDefault() {
        store.defaultURL = "https://padrao.com"
        store.setURL("https://x.com", for: "B")
        store.setURL("  ", for: "B")
        XCTAssertNil(store.record(for: "B")?.url)
        XCTAssertEqual(store.effectiveURL(for: "B"), "https://padrao.com")
    }

    func testClearingDefault() {
        store.defaultURL = "https://padrao.com"
        store.defaultURL = ""
        XCTAssertNil(store.defaultURL)
    }

    func testForget() {
        store.register(id: "B", name: "LG")
        store.forget(id: "B")
        XCTAssertNil(store.record(for: "B"))
    }
}

final class ScreenStoreEnabledTests: XCTestCase {
    func testEnabledDefaultsToTrueAndPersists() {
        let suite = "deskweb.tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = ScreenStore(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertTrue(store.isEnabled)
        store.isEnabled = false
        XCTAssertFalse(ScreenStore(defaults: UserDefaults(suiteName: suite)!).isEnabled)
        store.isEnabled = true
        XCTAssertTrue(store.isEnabled)
    }
}
