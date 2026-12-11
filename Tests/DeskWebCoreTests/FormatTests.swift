import XCTest
@testable import DeskWebCore

final class FormatTests: XCTestCase {
    /// Os idiomas vêm das pastas do app; nos testes, os mesmos dois de locales/.
    override func setUp() {
        AppLocalization.packs = [LanguagePack(code: "en", name: "English", region: "US"),
                                 LanguagePack(code: "es", name: "Español", region: "ES")]
    }

    override func tearDown() {
        AppLocalization.packs = []
    }

    private let brazil = SystemFormat(languages: ["pt-BR", "en-US"], region: "BR", uses24Hour: true)
    private let us = SystemFormat(languages: ["en-US"], region: "US", uses24Hour: false)

    func testSystemDefaultsFollowTheMac() {
        let br = FormatSettings().resolved(system: brazil)
        XCTAssertEqual(br.locale, "pt-BR")
        XCTAssertEqual(br.language, "pt")
        XCTAssertEqual(br.hourCycle, "h23")
        XCTAssertEqual(br.temperatureUnit, "celsius")
        XCTAssertEqual(br.windUnit, "kmh")
        XCTAssertEqual(br.dateStyle, "auto")
        XCTAssertEqual(br.firstWeekday, 1) // domingo no Brasil

        let usa = FormatSettings().resolved(system: us)
        XCTAssertEqual(usa.locale, "en-US")
        XCTAssertEqual(usa.hourCycle, "h12")
    }

    func testUnsupportedSystemLanguageFallsBackToEnglishKeepingRegion() {
        let de = FormatSettings().resolved(system: SystemFormat(languages: ["de-DE", "fr-FR"], region: "DE", uses24Hour: true))
        XCTAssertEqual(de.locale, "en-DE")
        XCTAssertEqual(de.firstWeekday, 2) // segunda na Alemanha
    }

    func testExplicitChoicesWin() {
        let f = FormatSettings(language: AppLanguage("en"), region: "GB", date: .iso, hour: .h12, temperature: .fahrenheit, firstWeekday: 2)
            .resolved(system: brazil)
        XCTAssertEqual(f.locale, "en-GB")
        XCTAssertEqual(f.hourCycle, "h12")
        XCTAssertEqual(f.temperatureUnit, "fahrenheit")
        XCTAssertEqual(f.windUnit, "mph")
        XCTAssertEqual(f.dateStyle, "iso")
        XCTAssertEqual(f.firstWeekday, 2)
        // Idioma escolhido sem região: a do idioma, não a do sistema.
        XCTAssertEqual(FormatSettings(language: AppLanguage("en")).resolved(system: brazil).locale, "en-US")
    }

    func testQueryItems() {
        let f = FormatSettings(language: AppLanguage("en"), hour: .h12, temperature: .fahrenheit).resolved(system: brazil)
        let items = Dictionary(uniqueKeysWithValues: f.queryItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items, ["deskweb_locale": "en-US", "deskweb_lang": "en", "deskweb_hour": "12", "deskweb_temp": "f",
                               "deskweb_date_style": "auto", "deskweb_week_start": "1"])
    }

    func testDecodingIsTolerant() throws {
        let json = #"{"language":"klingon","region":"brasil","date":"long","hour":"h24","temperature":"kelvin","firstWeekday":9}"#
        let f = try JSONDecoder().decode(FormatSettings.self, from: Data(json.utf8))
        XCTAssertEqual(f, FormatSettings(date: .long, hour: .h24))
        // Ajustes antigos, sem `formats`, ficam com o padrão.
        let page = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"template":"panel"}"#.utf8))
        XCTAssertEqual(page.formats, FormatSettings())
    }

    func testSupportedLanguageAndConversion() {
        XCTAssertEqual(AppLanguage.supported(from: ["fr-FR", "pt-PT"]), .pt)
        XCTAssertEqual(AppLanguage.supported(from: ["es-ES", "pt-PT"]), AppLanguage("es"))
        XCTAssertEqual(AppLanguage.supported(from: []), AppLanguage("en"))
        XCTAssertEqual(TemperatureUnit.fahrenheit.convert(celsius: 23), 73.4, accuracy: 0.001)
        XCTAssertEqual(AppLanguage("en").appleLanguage, "en")
        XCTAssertNil(AppLanguage.system.appleLanguage)
        XCTAssertEqual(AppLanguage.supported(from: ["es-MX"]), AppLanguage("es"))
        XCTAssertEqual(FormatSettings().resolved(system: SystemFormat(languages: ["es-MX"], region: "MX", uses24Hour: false)).locale, "es-MX")
        XCTAssertEqual(FormatSettings(language: AppLanguage("es")).resolved(system: brazil).locale, "es-ES")
    }

    func testContextCarriesFormat() {
        let format = FormatSettings(language: AppLanguage("en")).resolved(system: brazil)
        let context = DeskContext(screen: .init(id: "a", name: "A", index: 1), space: nil, interactive: false, format: format)
        XCTAssertTrue(context.json().contains("\"format\":{"))
        XCTAssertTrue(context.queryItems.contains(URLQueryItem(name: "deskweb_locale", value: "en-US")))
    }
}

final class LocalizationFileTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Cada locales/<código>.json é um objeto de textos, tem nome e região, e cada tradução mantém os
    /// mesmos %@/%lld/{campo} da chave.
    func testLanguageFilesAreValid() throws {
        let files = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("locales"), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        XCTAssertGreaterThanOrEqual(files.count, 2)
        let pattern = try NSRegularExpression(pattern: "%(?:lld|@|%)|\\{\\w+\\}")
        func marks(_ text: String) -> [String] {
            pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { (text as NSString).substring(with: $0.range) }.sorted()
        }
        for file in files {
            let language = file.deletingPathExtension().lastPathComponent
            let table = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: String], language)
            XCTAssertNotNil(table["@language"], language)
            XCTAssertEqual(table["@region"]?.count, 2, language)
            XCTAssertGreaterThan(table.count, 400, language)
            XCTAssertEqual(table.filter { marks($0.key) != marks($0.value) }.keys.sorted(), [], language)
        }
    }

    func testKnownTranslations() throws {
        for (language, save) in [("en", "Save"), ("es", "Guardar")] {
            let data = try Data(contentsOf: root.appendingPathComponent("locales/\(language).json"))
            let table = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
            XCTAssertEqual(table["Salvar"], save)
        }
    }
}

final class LocalizationTests: XCTestCase {
    override func tearDown() {
        AppLocalization.packs = []
        AppLocalization.use("pt", locale: "pt-BR")
    }

    /// Idioma novo = pasta nova: o app acha sozinho, com nome e região tirados do próprio arquivo.
    func testDiscoversLanguageFolders() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        for (code, json) in [("fr", #"{"@language": "Français", "@region": "FR", "Salvar": "Enregistrer"}"#),
                             ("pt-BR", "{}"), ("xx", #"{"Salvar": "?"}"#)] {
            let lproj = dir.appendingPathComponent("\(code).lproj")
            try FileManager.default.createDirectory(at: lproj, withIntermediateDirectories: true)
            let table = try JSONSerialization.jsonObject(with: Data(json.utf8))
            try PropertyListSerialization.data(fromPropertyList: table, format: .binary, options: 0)
                .write(to: lproj.appendingPathComponent("Localizable.strings"))
        }
        let packs = AppLocalization.discover(in: try XCTUnwrap(Bundle(url: dir)))
        XCTAssertEqual(packs.map(\.code), ["fr"]) // pt-BR é a origem; xx não tem @language
        XCTAssertEqual(packs.first?.name, "Français")
        XCTAssertEqual(packs.first?.region, "FR")

        AppLocalization.packs = packs
        XCTAssertEqual(AppLanguage.choices.map(\.rawValue), ["system", "pt", "fr"])
        XCTAssertEqual(AppLanguage("fr").nativeName, "Français")
        XCTAssertEqual(FormatSettings(language: AppLanguage("fr")).resolved(system: .init(languages: ["pt-BR"], region: "BR", uses24Hour: true)).locale, "fr-FR")

        var notified = false
        let token = NotificationCenter.default.addObserver(forName: AppLocalization.didChange, object: nil, queue: nil) { _ in notified = true }
        defer { NotificationCenter.default.removeObserver(token) }
        AppLocalization.use("fr", locale: "fr-FR")
        XCTAssertTrue(notified)
        XCTAssertEqual(String(localized: "Salvar", bundle: .ui), "Enregistrer")
        AppLocalization.use("pt", locale: "pt-BR")
        XCTAssertEqual(String(localized: "Salvar", bundle: .ui), "Salvar")
    }

    /// Um idioma salvo cujo arquivo foi removido volta a seguir o sistema.
    func testRemovedLanguageFallsBackToSystem() {
        AppLocalization.packs = [LanguagePack(code: "en", name: "English", region: "US")]
        let resolved = FormatSettings(language: AppLanguage("de")).resolved(system: .init(languages: ["en-GB"], region: "GB", uses24Hour: true))
        XCTAssertEqual(resolved.language, "en")
        XCTAssertEqual(resolved.locale, "en-GB")
    }
}
