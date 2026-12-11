import XCTest
@testable import DeskWebCore

final class PanelSettingsTests: XCTestCase {
    func testDefaultsShowEverythingButGPUAndActivity() {
        let settings = PageSettings()
        XCTAssertEqual(settings.panelGroups, [.cpu, .memory, .network, .disk, .power, .system])
        XCTAssertEqual(settings.panelLayout, .grid)
        XCTAssertTrue(settings.panelClock && settings.panelCharts && settings.panelAlerts)
    }

    func testOldSavedSettingsGetPanelDefaults() throws {
        let old = #"{"opacity":1,"template":"sky"}"#.data(using: .utf8)!
        let settings = try JSONDecoder().decode(PageSettings.self, from: old)
        XCTAssertEqual(settings.panelGroups, PageSettings.defaultPanelGroups)
        XCTAssertEqual(settings.template, .sky)
    }

    func testDecodeKeepsCanonicalOrderAndDropsUnknownGroups() throws {
        let json = #"{"template":"panel","panelGroups":["network","bogus","cpu","cpu"],"panelLayout":"column"}"#
        let settings = try JSONDecoder().decode(PageSettings.self, from: json.data(using: .utf8)!)
        XCTAssertEqual(settings.template, .panel)
        XCTAssertEqual(settings.panelGroups, [.cpu, .network])
        XCTAssertEqual(settings.panelLayout, .column)
    }

    func testUnknownLayoutFallsBackToGrid() throws {
        let json = #"{"panelLayout":"diagonal"}"#
        let settings = try JSONDecoder().decode(PageSettings.self, from: json.data(using: .utf8)!)
        XCTAssertEqual(settings.panelLayout, .grid)
    }

    func testSetPanelAddsInOrderAndRemoves() {
        var settings = PageSettings(panelGroups: [.network])
        settings.setPanel(.cpu, true)
        settings.setPanel(.cpu, true)
        XCTAssertEqual(settings.panelGroups, [.cpu, .network])
        settings.setPanel(.network, false)
        XCTAssertEqual(settings.panelGroups, [.cpu])
    }

    func testRoundTripAndQuery() throws {
        let settings = PageSettings(template: .panel, panelGroups: [.disk, .cpu], panelLayout: .column,
                                    panelClock: false, panelCharts: true, panelAlerts: false)
        let decoded = try JSONDecoder().decode(PageSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded, settings)
        let query = Dictionary(uniqueKeysWithValues: settings.queryItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["deskweb_template"], "panel")
        XCTAssertEqual(query["deskweb_panel_groups"], "cpu,disk")
        XCTAssertEqual(query["deskweb_panel_layout"], "column")
        XCTAssertEqual(query["deskweb_panel_clock"], "0")
        XCTAssertEqual(query["deskweb_panel_charts"], "1")
        XCTAssertEqual(query["deskweb_panel_alerts"], "0")
    }

    func testEmptyGroupsGiveEmptyQueryValue() {
        let query = PageSettings(panelGroups: []).queryItems.first { $0.name == "deskweb_panel_groups" }
        XCTAssertEqual(query?.value, "")
    }
}

final class SkyHeaderSettingsTests: XCTestCase {
    func testHeaderItemsDefaultOnAndOldDataKeepsThem() throws {
        let settings = try JSONDecoder().decode(PageSettings.self, from: #"{"template":"sky"}"#.data(using: .utf8)!)
        XCTAssertTrue(settings.skyClock && settings.skyDate && settings.skyPlace)
    }

    func testHeaderItemsGoToQueryAndRoundTrip() throws {
        let settings = PageSettings(skyClock: false, skyDate: true, skyPlace: false)
        let query = Dictionary(uniqueKeysWithValues: settings.queryItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["deskweb_sky_clock"], "0")
        XCTAssertEqual(query["deskweb_sky_date"], "1")
        XCTAssertEqual(query["deskweb_sky_place"], "0")
        XCTAssertEqual(try JSONDecoder().decode(PageSettings.self, from: JSONEncoder().encode(settings)), settings)
    }
}
