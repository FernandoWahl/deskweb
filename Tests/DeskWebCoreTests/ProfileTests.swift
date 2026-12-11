import XCTest
@testable import DeskWebCore

final class ProfileTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() {
        suite = "ProfileTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func legacySetup() throws {
        defaults.set("https://exemplo.com", forKey: "defaultURL")
        defaults.set(try JSONEncoder().encode(["A": ScreenRecord(name: "DELL", url: "file:///x.html"), "B": ScreenRecord(name: "Retina")]), forKey: "screens")
        var page = PageSettings(template: .panel)
        page.formats.temperature = .fahrenheit
        page.energy.battery = .never
        defaults.set(try JSONEncoder().encode(page), forKey: "pageSettings")
        var layer = ScreenWidgets()
        layer.widgets = [WidgetPlacement(widget: "clock", x: 0, y: 0, w: 3, h: 2)]
        defaults.set(try JSONEncoder().encode(["A": layer]), forKey: "widgets")
    }

    func testMigrationBuildsDefaultProfileAndKeepsOldKeys() throws {
        try legacySetup()
        let store = ScreenStore(defaults: defaults)

        XCTAssertEqual(store.profiles.count, 1)
        let profile = store.activeProfile
        XCTAssertTrue(profile.isDefault)
        XCTAssertEqual(profile.defaultURL, "https://exemplo.com")
        XCTAssertEqual(profile.urls, ["A": "file:///x.html"])
        XCTAssertEqual(profile.page.template, .panel)
        XCTAssertEqual(profile.widgets["A"]?.widgets.first?.widget, "clock")
        // Idioma e energia viram globais
        XCTAssertEqual(store.formats.temperature, .fahrenheit)
        XCTAssertEqual(store.energy.battery, .never)
        XCTAssertEqual(store.pageSettings.formats.temperature, .fahrenheit)
        // Nomes das telas continuam, e a URL aparece pelo perfil
        XCTAssertEqual(store.record(for: "A"), ScreenRecord(name: "DELL", url: "file:///x.html"))
        XCTAssertEqual(store.effectiveURL(for: "B"), "https://exemplo.com")
        // Chaves antigas intactas (cópia para voltar de versão)
        XCTAssertEqual(defaults.string(forKey: "defaultURL"), "https://exemplo.com")
        XCTAssertNotNil(defaults.data(forKey: "pageSettings"))
        XCTAssertNotNil(defaults.data(forKey: "widgets"))
        // Releitura (outro objeto) usa o que foi gravado, sem migrar de novo
        defaults.set("https://mudou.com", forKey: "defaultURL")
        XCTAssertEqual(ScreenStore(defaults: defaults).defaultURL, "https://exemplo.com")
    }

    func testFreshInstallHasOnlyDefault() {
        let store = ScreenStore(defaults: defaults)
        XCTAssertEqual(store.profiles.map(\.id), [Profile.defaultID])
        XCTAssertEqual(store.activeProfileID, Profile.defaultID)
        XCTAssertNil(store.defaultURL)
    }

    func testProfilesAreIndependent() {
        let store = ScreenStore(defaults: defaults)
        store.setURL("https://a.com", for: "A")
        let work = store.createProfile(name: "Trabalho", symbol: .briefcase, color: .blue, copying: nil)
        store.setURL("https://trabalho.com", for: "A", in: work.id)
        var page = store.pageSettings(in: work.id)
        page.template = .panel
        store.setPageSettings(page, in: work.id)

        XCTAssertEqual(store.effectiveURL(for: "A"), "https://a.com")
        XCTAssertEqual(store.pageSettings.template, .sky)
        store.activeProfileID = work.id
        XCTAssertEqual(store.effectiveURL(for: "A"), "https://trabalho.com")
        XCTAssertEqual(store.pageSettings.template, .panel)
    }

    func testFormatsAndEnergyAreGlobal() {
        let store = ScreenStore(defaults: defaults)
        let other = store.createProfile(name: "Outro", symbol: .moon, color: .purple, copying: nil)
        var page = store.pageSettings(in: other.id)
        page.formats.temperature = .fahrenheit
        page.energy.pauseWhenHot = false
        store.setPageSettings(page, in: other.id)

        XCTAssertEqual(store.pageSettings.formats.temperature, .fahrenheit) // vale no ativo (Padrão) também
        XCTAssertFalse(store.pageSettings.energy.pauseWhenHot)
        XCTAssertEqual(store.profile(other.id)?.page.formats, FormatSettings()) // não fica guardado no perfil
    }

    func testCreateCopyingAndBlank() {
        let store = ScreenStore(defaults: defaults)
        var layer = ScreenWidgets()
        layer.widgets = [WidgetPlacement(widget: "cpu", x: 0, y: 0, w: 2, h: 2)]
        store.setWidgets(layer, for: "A")
        store.setDefaultURL("https://x.com")

        let copy = store.createProfile(name: "Cópia", symbol: .house, color: .green, copying: Profile.defaultID)
        XCTAssertNotEqual(copy.id, Profile.defaultID)
        XCTAssertEqual(copy.widgets["A"]?.widgets.count, 1)
        XCTAssertEqual(copy.defaultURL, "https://x.com")
        XCTAssertEqual(copy.name, "Cópia")

        let blank = store.createProfile(name: "Branco", symbol: .star, color: .gray, copying: nil)
        XCTAssertTrue(blank.widgets.isEmpty)
        XCTAssertNil(blank.defaultURL)
        XCTAssertEqual(store.profiles.map(\.name).suffix(2), ["Cópia", "Branco"])

        // Mudar a cópia não mexe no original
        store.setWidgets(ScreenWidgets(), for: "A", in: copy.id)
        XCTAssertEqual(store.widgets(for: "A").widgets.count, 1)
    }

    func testDelete() {
        let store = ScreenStore(defaults: defaults)
        XCTAssertFalse(store.deleteProfile(Profile.defaultID))
        let other = store.createProfile(name: "Outro", symbol: .star, color: .red, copying: nil)
        store.activeProfileID = other.id
        XCTAssertTrue(store.deleteProfile(other.id))
        XCTAssertEqual(store.activeProfileID, Profile.defaultID)
        XCTAssertEqual(store.profiles.count, 1)
    }

    func testUnknownActiveFallsBackToDefault() {
        defaults.set("sumiu", forKey: "activeProfile")
        let store = ScreenStore(defaults: defaults)
        XCTAssertEqual(store.activeProfileID, Profile.defaultID)
        store.activeProfileID = "nao-existe"
        XCTAssertEqual(store.activeProfileID, Profile.defaultID)
    }

    func testUpdateKeepsIDAndPersists() {
        let store = ScreenStore(defaults: defaults)
        let other = store.createProfile(name: "A", symbol: .star, color: .red, copying: nil)
        store.updateProfile(other.id) { $0.name = "B"; $0.id = "hack" }
        let reread = ScreenStore(defaults: defaults)
        XCTAssertEqual(reread.profile(other.id)?.name, "B")
        XCTAssertNil(reread.profile("hack"))
    }

    func testForgetRemovesURLsEverywhere() {
        let store = ScreenStore(defaults: defaults)
        store.register(id: "A", name: "DELL")
        store.setURL("https://a.com", for: "A")
        let other = store.createProfile(name: "Outro", symbol: .star, color: .red, copying: Profile.defaultID)
        store.forget(id: "A")
        XCTAssertNil(store.record(for: "A"))
        XCTAssertNil(store.profile(other.id)?.urls["A"])
    }

    func testDecodingIsTolerant() throws {
        let profile = try JSONDecoder().decode(Profile.self, from: Data(#"{"id":"x","symbol":"nada","color":"red"}"#.utf8))
        XCTAssertEqual(profile.symbol, .star)
        XCTAssertEqual(profile.color, .red)
        XCTAssertEqual(profile.page, PageSettings())
    }
}
