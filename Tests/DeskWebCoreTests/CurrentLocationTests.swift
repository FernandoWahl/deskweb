import XCTest
@testable import DeskWebCore

final class CurrentLocationTests: XCTestCase {
    private let here = WallpaperCityValue(city: "Curitiba", lat: -25.43, lon: -49.27)

    func testTrocaACidadeDaPagina() {
        let page = CurrentLocation.apply(here, to: PageSettings(), cityKeys: [])
        XCTAssertEqual(page.city, "Curitiba")
        XCTAssertEqual(page.latitude, -25.43)
        XCTAssertEqual(page.longitude, -49.27)
        XCTAssertNil(page.wallpaperOptions, "sem opção de cidade, as opções do papel de parede ficam como estão")
    }

    func testTrocaAsOpcoesDeCidadeEMantemAsOutras() {
        var page = PageSettings()
        page.wallpaperOptions = [
            "city": .city(WallpaperCityValue(city: "São Paulo", lat: -23.55, lon: -46.63)),
            "weather": .bool(true),
        ]
        let located = CurrentLocation.apply(here, to: page, cityKeys: ["city"])
        XCTAssertEqual(located.wallpaperOptions?["city"], .city(here))
        XCTAssertEqual(located.wallpaperOptions?["weather"], .bool(true))
    }

    func testOpcaoNoPadraoTambemSegueOMac() {
        let located = CurrentLocation.apply(here, to: PageSettings(), cityKeys: ["city", "home"])
        XCTAssertEqual(located.wallpaperOptions, ["city": .city(here), "home": .city(here)])
    }

    func testNomePrefereOBairroDepoisACidadeDepoisARegiao() {
        XCTAssertEqual(CurrentLocation.name(neighborhood: "Batel", city: "Curitiba", region: "PR", fallback: "Aqui"), "Batel, Curitiba")
        XCTAssertEqual(CurrentLocation.name(neighborhood: "  ", city: " Curitiba ", region: "PR", fallback: "Aqui"), "Curitiba")
        XCTAssertEqual(CurrentLocation.name(neighborhood: nil, city: nil, region: "Paraná", fallback: "Aqui"), "Paraná")
        XCTAssertEqual(CurrentLocation.name(neighborhood: nil, city: "", region: nil, fallback: "Aqui"), "Aqui")
    }

    func testCityKeysDoManifesto() throws {
        let json = """
        {"name": "Céu", "options": {
          "city": {"type": "city", "label": "Cidade"},
          "weather": {"type": "toggle", "label": "Clima", "default": true}
        }}
        """
        let manifest = try JSONDecoder().decode(WallpaperManifest.self, from: Data(json.utf8))
        XCTAssertEqual(manifest.cityKeys, ["city"])
    }
}

final class ScreenStoreLocationTests: XCTestCase {
    func testFollowsLocationDefaultsToFalseAndPersists() {
        let suite = "deskweb.tests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = ScreenStore(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertFalse(store.followsLocation)
        store.followsLocation = true
        XCTAssertTrue(ScreenStore(defaults: UserDefaults(suiteName: suite)!).followsLocation)
    }
}
