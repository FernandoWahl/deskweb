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

/// Perfil, conteúdo e apelido próprios de uma tela.
final class ScreenProfileTests: XCTestCase {
    private var suiteName: String!
    private var store: ScreenStore!

    override func setUp() {
        suiteName = "deskweb.tests.\(UUID().uuidString)"
        store = ScreenStore(defaults: UserDefaults(suiteName: suiteName)!)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    func testDeskWithoutAChoiceIsTheSameAsItsScreen() {
        let tv = store.createProfile(name: "TV", symbol: .star, color: .red, copying: nil)
        let focus = store.createProfile(name: "Foco", symbol: .star, color: .blue, copying: nil)
        let (free, own) = (DeskID.make(screen: "A#2", desktop: "m1"), DeskID.make(screen: "A#2", desktop: "m2"))
        let nota = ScreenWidgets(widgets: [WidgetPlacement(widget: "user:nota", x: 0, y: 0, w: 1, h: 1)])
        store.screenProfiles = [own: focus.id]

        // Mexer numa mesa sem escolha é mexer na tela: muda em todas as que não têm perfil próprio.
        store.setWidgets(nota, for: free)
        XCTAssertEqual(store.widgets(for: "A#2"), nota)
        XCTAssertEqual(store.widgets(for: own), ScreenWidgets())
        store.screenProfiles["A#2"] = tv.id
        XCTAssertEqual([free, own, "A#2"].map(store.profileID), [tv.id, focus.id, tv.id])

        // Os dados da mesa ficam no perfil dela, pelo id da tela.
        store.setWidgets(nota, for: own)
        XCTAssertEqual(store.profile(focus.id)?.widgets, ["A#2": nota])
        store.deleteProfile(focus.id)
        XCTAssertEqual(store.profileID(for: own), tv.id)
        store.screenProfiles[own] = tv.id
        store.forget(id: "A#2")
        XCTAssertEqual(store.screenProfiles, [:])
    }

    func testFixedScreenKeepsItsProfileWhenTheActiveChanges() {
        let tv = store.createProfile(name: "TV", symbol: .star, color: .red, copying: nil)
        let work = store.createProfile(name: "Trabalho", symbol: .star, color: .blue, copying: nil)
        store.updateProfile(tv.id) { $0.page.wallpaperId = "ceu-mar"; $0.urls["A"] = "https://tv.test" }
        store.updateProfile(work.id) { $0.page.wallpaperId = "relogio" }
        store.screenProfiles = ["A": tv.id]
        store.activeProfileID = work.id

        XCTAssertEqual(store.profileID(for: "A"), tv.id)
        XCTAssertEqual(store.profileID(for: "B"), work.id)
        XCTAssertEqual(store.pageSettings(on: "A").wallpaperId, "ceu-mar")
        XCTAssertEqual(store.pageSettings(on: "B").wallpaperId, "relogio")
        XCTAssertEqual(store.effectiveURL(for: "A"), "https://tv.test")
        XCTAssertNil(store.effectiveURL(for: "B"))
        // Sem dizer o perfil, a mudança vai para o que vale na tela.
        store.setWidgets(ScreenWidgets(widgets: [WidgetPlacement(widget: "user:nota", x: 0, y: 0, w: 1, h: 1)]), for: "A")
        XCTAssertEqual(store.profile(tv.id)?.widgetCount, 1)
        XCTAssertEqual(store.profile(work.id)?.widgetCount, 0)
    }

    func testDeletingTheProfileFreesTheScreen() {
        let tv = store.createProfile(name: "TV", symbol: .star, color: .red, copying: nil)
        store.screenProfiles = ["A": tv.id]
        store.deleteProfile(tv.id)
        XCTAssertEqual(store.screenProfiles, [:])
        XCTAssertEqual(store.profileID(for: "A"), Profile.defaultID)
    }

    func testContentDecidesWhatTheScreenShows() {
        store.defaultURL = "https://padrao.test"
        XCTAssertEqual(store.content(for: "A").kind, .site)
        store.setContent(ScreenContent(kind: .wallpaper), for: "A")
        XCTAssertNil(store.effectiveURL(for: "A"))
        store.setContent(ScreenContent(kind: .media, media: ["/fotos"]), for: "A")
        XCTAssertEqual(store.pageSettings(on: "A").wallpaperId, MediaFiles.wallpaper.id)
        XCTAssertEqual(store.pageSettings(on: "A").wallpaperOptions?[MediaFiles.wallpaper.key], .list(["/fotos"]))
        XCTAssertNil(store.pageSettings.wallpaperId)
        store.setContent(nil, for: "A")
        XCTAssertEqual(store.effectiveURL(for: "A"), "https://padrao.test")
    }

    func testBackupTakesFixedProfilesAndNewScreensInheritThem() throws {
        let tv = store.createProfile(name: "TV", symbol: .star, color: .red, copying: nil)
        store.screenProfiles = ["A": tv.id]
        store.aliases = ["A": "  Sala ", "B": " "]
        store.setContent(ScreenContent(kind: .nothing), for: "A")
        let data = try JSONEncoder().encode(store.backupProfiles(connected: [BackupScreen(id: "A", name: "LG")]))
        store.restoreProfiles(try JSONDecoder().decode(BackupProfiles.self, from: data), connected: ["nova"])
        XCTAssertEqual(store.profileID(for: "nova"), tv.id)
        XCTAssertEqual(store.content(for: "nova").kind, .nothing)
        XCTAssertEqual(store.aliases, ["A": "Sala"]) // o apelido é do monitor, não passa para outro
    }

    func testUnknownKindDoesNotLoseTheProfile() throws {
        let json = #"{"id":"x","name":"X","contents":{"A":{"kind":"futuro"},"B":{"kind":"none"}}}"#
        let profile = try JSONDecoder().decode(Profile.self, from: Data(json.utf8))
        XCTAssertEqual(profile.kind(on: "A"), .wallpaper)
        XCTAssertEqual(profile.kind(on: "B"), .nothing)
    }
}
