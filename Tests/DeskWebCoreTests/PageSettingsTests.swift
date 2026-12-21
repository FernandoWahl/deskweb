import XCTest
@testable import DeskWebCore

final class PageSettingsTests: XCTestCase {
    func testOpacityIsClamped() {
        XCTAssertEqual(PageSettings(opacity: 0).opacity, PageSettings.minOpacity)
        XCTAssertEqual(PageSettings(opacity: 3).opacity, 1)
        XCTAssertEqual(PageSettings(opacity: .nan).opacity, 1)
        var s = PageSettings()
        s.opacity = 0.05
        XCTAssertEqual(s.opacity, PageSettings.minOpacity)
    }

    func testDecodesOldJSONWithMissingKeys() throws {
        let s = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"opacity":0.5}"#.utf8))
        XCTAssertEqual(s, PageSettings(opacity: 0.5))
    }

    func testStorePersistsSettings() {
        let suite = "deskweb.tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = ScreenStore(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertEqual(store.pageSettings, PageSettings())
        store.pageSettings = PageSettings(opacity: 0.7, seconds: true)
        XCTAssertEqual(ScreenStore(defaults: UserDefaults(suiteName: suite)!).pageSettings, PageSettings(opacity: 0.7, seconds: true))
    }

    func testWidgetOpacityIsSeparateClampedAndDefaultsToFull() throws {
        XCTAssertEqual(PageSettings().widgetOpacity, 1)
        XCTAssertEqual(PageSettings(widgetOpacity: 0).widgetOpacity, PageSettings.minOpacity)
        let s = PageSettings(opacity: 0.9, widgetOpacity: 0.6)
        XCTAssertEqual(s.opacity, 0.9)
        XCTAssertEqual(s.queryItems.first { $0.name == "deskweb_widget_opacity" }?.value, "0.60")
        let saved = try JSONDecoder().decode(PageSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(saved.widgetOpacity, 0.6)
        // Ajustes gravados por versões antigas não têm a chave: widgets inteiros.
        let old = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"opacity":0.8}"#.utf8))
        XCTAssertEqual(old.widgetOpacity, 1)
    }

    func testOpacityQueryUsesDotDecimal() {
        let value = PageSettings(opacity: 0.85).queryItems.first { $0.name == "deskweb_opacity" }?.value
        XCTAssertEqual(value, "0.85")
    }

    func testTemplateDefaultsToSkyInSaoPaulo() {
        let s = PageSettings()
        XCTAssertEqual(s.template, .sky)
        XCTAssertEqual(s.city, "São Paulo")
        XCTAssertEqual(s.latitude, -23.5505, accuracy: 0.0001)
        XCTAssertEqual(s.longitude, -46.6333, accuracy: 0.0001)
        XCTAssertTrue(s.info)
        XCTAssertEqual(s.infoBottom, 90)
        XCTAssertFalse(s.skyContext)
    }

    func testOldJSONGetsSkyDefaults() throws {
        let s = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"opacity":0.5,"clock":false}"#.utf8))
        XCTAssertEqual(s.template, .sky)
        XCTAssertFalse(s.clock)
        XCTAssertEqual(s.infoBottom, 90)
        XCTAssertEqual(s.landscape, .mountains)
    }

    func testUnknownLandscapeFallsBackToMountains() throws {
        let s = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"landscape":"vulcao"}"#.utf8))
        XCTAssertEqual(s.landscape, .mountains)
        let sea = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"landscape":"sea"}"#.utf8))
        XCTAssertEqual(sea.landscape, .sea)
    }

    /// Os nomes precisam bater com o `?landscape=` da página (web/src/sky/landscapes.ts).
    func testLandscapeNamesMatchThePage() {
        XCTAssertEqual(SkyLandscape.allCases.map(\.rawValue),
                       ["mountains", "hills", "dunes", "sea", "city", "forest", "lake", "field", "station"])
    }

    func testUnknownTemplateFallsBackToSky() throws {
        let s = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"template":"aquario"}"#.utf8))
        XCTAssertEqual(s.template, .sky)
    }

    func testInfoBottomAndCoordinatesAreClamped() {
        var s = PageSettings()
        s.infoBottom = 5
        XCTAssertEqual(s.infoBottom, PageSettings.infoBottomRange.lowerBound)
        s.infoBottom = 900
        XCTAssertEqual(s.infoBottom, PageSettings.infoBottomRange.upperBound)
        s.latitude = 200
        XCTAssertEqual(s.latitude, 90)
        s.longitude = -500
        XCTAssertEqual(s.longitude, -180)
    }

    func testRoundTripKeepsEverything() throws {
        var s = PageSettings(opacity: 0.6)
        s.template = .classic
        s.city = "Curitiba, PR"
        s.latitude = -25.4284
        s.longitude = -49.2733
        s.info = false
        s.infoBottom = 120
        s.skyContext = true
        s.landscape = .city
        let back = try JSONDecoder().decode(PageSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testSkyQueryItems() {
        var s = PageSettings()
        s.city = "Curitiba"
        s.latitude = -25.4284
        s.longitude = -49.2733
        s.infoBottom = 120
        let items = Dictionary(uniqueKeysWithValues: s.queryItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["deskweb_template"], "sky")
        XCTAssertEqual(items["deskweb_city"], "Curitiba")
        XCTAssertEqual(items["deskweb_lat"], "-25.4284")
        XCTAssertEqual(items["deskweb_lon"], "-49.2733")
        XCTAssertEqual(items["deskweb_info"], "1")
        XCTAssertEqual(items["deskweb_info_bottom"], "120")
        XCTAssertEqual(items["deskweb_sky_context"], "0")
        XCTAssertEqual(items["deskweb_landscape"], "mountains")
    }
}
