import DeskWebCore
import Foundation
import XCTest

final class WallpaperCoreTests: XCTestCase {
    private var compilerURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // DeskWebCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // root
            .appendingPathComponent("web/dist-compiler/widget-compiler.js")
    }

    func testCompilesWallpaperViaJavaScriptCoreAndCachesInLibrary() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("deskweb-wp-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let source = """
        <wallpaper>
        {
          "name": "Estação Teste",
          "description": "Trens ao vivo",
          "category": "sky",
          "version": "1.0",
          "icon": "tram.fill",
          "interactive": true,
          "capabilities": ["location", "weather", "system"],
          "options": {
            "weather": { "type": "toggle", "label": "Clima", "default": false, "group": "Clima" },
            "weatherEffects": { "type": "toggle", "label": "Efeitos", "default": true, "group": "Clima", "when": { "weather": true } },
            "infoBottom": { "type": "range", "label": "Altura", "min": 24, "max": 240, "step": 4, "unit": "pt", "default": 90 },
            "groups": { "type": "multiselect", "label": "Cartões", "choices": ["cpu", "memory"], "default": ["cpu"] }
          }
        }
        </wallpaper>
        <script setup>
        import { SkyBackdrop } from 'deskweb/sky'
        const props = defineProps(['options', 'location'])
        </script>
        <template>
          <SkyBackdrop :location="location" :options="options" />
        </template>
        """
        let file = dir.appendingPathComponent("ceu-estacao.wallpaper.vue")
        try source.write(to: file, atomically: true, encoding: .utf8)

        let library = WallpaperLibrary(folder: dir, compilerScript: compilerURL)
        let items = library.reload()
        XCTAssertEqual(items.count, 1)

        let item = try XCTUnwrap(library.wallpaper(id: "ceu-estacao"))
        let compiled = try XCTUnwrap(item.compiled, "Falha ao compilar: \(item.error?.text ?? "")")
        XCTAssertEqual(compiled.manifest.name, "Estação Teste")
        XCTAssertEqual(compiled.manifest.category, .sky)
        XCTAssertTrue(compiled.manifest.interactive)
        XCTAssertEqual(compiled.manifest.capabilities, [.location, .weather, .system])

        // Valida resolve e condição `when`
        let resolvedDefault = compiled.manifest.resolvedOptions(from: [
            "infoBottom": .number(999),
            "groups": .list(["cpu", "invalido"]),
        ])
        XCTAssertEqual(resolvedDefault["infoBottom"], .number(240))
        XCTAssertEqual(resolvedDefault["groups"], .list(["cpu"]))

        let effectsSpec = try XCTUnwrap(compiled.manifest.options.first { $0.key == "weatherEffects" })
        XCTAssertFalse(effectsSpec.isVisible(with: resolvedDefault))
        var withWeather = resolvedDefault
        withWeather["weather"] = .bool(true)
        XCTAssertTrue(effectsSpec.isVisible(with: withWeather))
    }

    func testGalleryIndexDecodesSafelyAndFilters() throws {
        let json = """
        {
          "version": 1,
          "wallpapers": [
            {
              "id": "ceu-estacao",
              "name": "Estação Central",
              "description": "Trem-bala e metrô",
              "category": "sky",
              "version": "1.2",
              "file": "ceu-estacao.wallpaper.vue",
              "icon": "tram.fill",
              "interactive": true,
              "capabilities": ["location", "system"],
              "preview": "previews/ceu-estacao.png"
            },
            {
              "id": "../malicioso",
              "name": "Ruim",
              "description": "Ignorado",
              "category": "sky",
              "version": "1.0",
              "file": "../hack.wallpaper.vue"
            },
            {
              "id": "relogio-classico",
              "name": "Relógio clássico",
              "description": "Hora e data",
              "category": "clock",
              "version": "1.0",
              "file": "relogio-classico.wallpaper.vue",
              "preview": "https://evil.example/x.png"
            }
          ]
        }
        """
        let index = try WallpaperGalleryIndex.decode(Data(json.utf8))
        XCTAssertEqual(index.wallpapers.map(\.id), ["ceu-estacao", "relogio-classico"])
        XCTAssertEqual(index.wallpapers[0].preview, "previews/ceu-estacao.png")
        XCTAssertNil(index.wallpapers[1].preview)

        let install = GalleryInstall(id: "ceu-estacao", version: "1.0", file: "ceu-estacao.wallpaper.vue", sha256: "abc")
        XCTAssertEqual(WallpaperGalleryPolicy.status(of: index.wallpapers[0], install: install, currentHash: "abc"), .updateAvailable(edited: false))
        XCTAssertEqual(WallpaperGalleryPolicy.status(of: index.wallpapers[0], install: install, currentHash: "def"), .updateAvailable(edited: true))

        let filtered = WallpaperGalleryPolicy.filter(index.wallpapers, category: .sky, installedOnly: false, query: "trem") { _ in .notInstalled }
        XCTAssertEqual(filtered.map(\.id), ["ceu-estacao"])

        // Atualização automática: só a versão nova de arquivo não editado.
        let statuses: [String: GalleryStatus] = ["ceu-estacao": .updateAvailable(edited: false), "relogio-classico": .updateAvailable(edited: true)]
        XCTAssertEqual(WallpaperGalleryPolicy.automaticUpdates(index.wallpapers) { statuses[$0.id] ?? .notInstalled }.map(\.id), ["ceu-estacao"])
        XCTAssertTrue(WallpaperGalleryPolicy.automaticUpdates(index.wallpapers) { _ in .installed(edited: false) }.isEmpty)
        XCTAssertTrue(WallpaperGalleryPolicy.automaticUpdates(index.wallpapers) { _ in .notInstalled }.isEmpty)
    }

    func testGalleryEntryTranslated() throws {
        let json = """
        {"wallpapers": [{"id": "ceu-lago", "name": "Céu · Lago", "description": "Lago", "category": "sky", "version": "1.0",
          "file": "ceu-lago.wallpaper.vue", "localized": {"en": {"name": "Sky · Lake"}}}]}
        """
        let entry = try XCTUnwrap(WallpaperGalleryIndex.decode(Data(json.utf8)).wallpapers.first)
        XCTAssertEqual(entry.translated(to: "en").name, "Sky · Lake")
        XCTAssertEqual(entry.translated(to: "en").description, "Lago", "o que falta fica em português")
        XCTAssertEqual(entry.translated(to: "es"), entry)
    }

    /// O index publicado traz nome e descrição (e novidades, quando há) em todos os idiomas do app.
    func testPublishedIndexesAreFullyTranslated() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let languages = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("locales").path)
            .filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }
        XCTAssertFalse(languages.isEmpty)
        let widgets = try GalleryIndex.decode(Data(contentsOf: root.appendingPathComponent("gallery/index.json"))).widgets
        let wallpapers = try WallpaperGalleryIndex.decode(Data(contentsOf: root.appendingPathComponent("wallpapers/index.json"))).wallpapers
        let entries = widgets.map { ($0.id, $0.changes, $0.localized) } + wallpapers.map { ($0.id, $0.changes, $0.localized) }
        for (id, changes, localized) in entries {
            for language in languages {
                let text = localized?[language]
                XCTAssertNotNil(text?.name, "\(id): falta name em \(language)")
                XCTAssertNotNil(text?.description, "\(id): falta description em \(language)")
                if changes != nil { XCTAssertNotNil(text?.changes, "\(id): falta changes em \(language)") }
            }
        }
    }

    func testMigratesV21SettingsToGalleryWallpaperAndRoundTripsCodable() throws {
        var sky = PageSettings(template: .sky, city: "Curitiba", latitude: -25.43, longitude: -49.27, infoBottom: 110, landscape: .station, weather: true)
        let migratedSky = WallpaperMigration.migrate(from: sky)
        XCTAssertEqual(migratedSky.id, "ceu-estacao")
        XCTAssertEqual(migratedSky.options["weather"], .bool(true))
        XCTAssertEqual(migratedSky.options["infoBottom"], .number(110))
        XCTAssertEqual(migratedSky.options["city"], .city(WallpaperCityValue(city: "Curitiba", lat: -25.43, lon: -49.27)))

        let panel = PageSettings(template: .panel, panelGroups: [.cpu, .network], panelLayout: .column, panelCharts: false)
        let migratedPanel = WallpaperMigration.migrate(from: panel)
        XCTAssertEqual(migratedPanel.id, "painel-mac")
        XCTAssertEqual(migratedPanel.options["groups"], .list(["cpu", "network"]))
        XCTAssertEqual(migratedPanel.options["layout"], .string("column"))
        XCTAssertEqual(migratedPanel.options["charts"], .bool(false))

        let classic = PageSettings(seconds: true, template: .classic)
        let migratedClassic = WallpaperMigration.migrate(from: classic)
        XCTAssertEqual(migratedClassic.id, "relogio-classico")
        XCTAssertEqual(migratedClassic.options["seconds"], .bool(true))

        // Round-trip Codable em PageSettings com wallpaperId + wallpaperOptions
        sky.wallpaperId = migratedSky.id
        sky.wallpaperOptions = migratedSky.options
        let encoded = try JSONEncoder().encode(sky)
        let decoded = try JSONDecoder().decode(PageSettings.self, from: encoded)
        XCTAssertEqual(decoded.wallpaperId, "ceu-estacao")
        XCTAssertEqual(decoded.wallpaperOptions, migratedSky.options)
    }

    func testDecodesAndCompilesRealWallpapersCatalog() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let wallpapersDir = root.appendingPathComponent("wallpapers")
        let indexData = try Data(contentsOf: wallpapersDir.appendingPathComponent("index.json"))
        let catalog = try WallpaperGalleryIndex.decode(indexData)
        XCTAssertGreaterThanOrEqual(catalog.wallpapers.count, 11)

        let compilerURL = root.appendingPathComponent("web/dist-compiler/widget-compiler.js")
        guard FileManager.default.fileExists(atPath: compilerURL.path) else {
            throw XCTSkip("dist-compiler/widget-compiler.js não gerado ainda")
        }
        let compiler = try WallpaperCompiler(script: String(contentsOf: compilerURL, encoding: .utf8))
        for entry in catalog.wallpapers {
            let source = try String(contentsOf: wallpapersDir.appendingPathComponent(entry.file), encoding: .utf8)
            switch compiler.compile(source, filename: entry.file) {
            case .success(let compiled):
                XCTAssertEqual(compiled.manifest.name, entry.name)
                XCTAssertEqual(compiled.manifest.category, entry.category)
                XCTAssertFalse(compiled.code.isEmpty)
                // A marca da Galeria bate com o manifesto; nos que servem, o relógio sai da foto.
                XCTAssertEqual(compiled.manifest.lockScreen != nil, entry.lockScreen, entry.id)
                if entry.lockScreen {
                    XCTAssertEqual(compiled.manifest.resolveForLockScreen(nil)["clock"], .bool(false), entry.id)
                }
            case .failure(let error):
                XCTFail("Falha ao compilar \(entry.file): \(error)")
            }
        }
    }

    func testDeskContextSerializesWallpaperAndPageMessageParsesOpenGallery() {
        let base = DeskContext(screen: .init(id: "s1", name: "Main", index: 1), space: nil, interactive: false)
        XCTAssertTrue(base.json().contains("\"wallpaper\":null"))

        var withWallpaper = base
        withWallpaper.wallpaper = WallpaperPageDefinition(
            id: "relogio-classico",
            name: "Relógio clássico",
            code: "return {}",
            css: "",
            options: ["seconds": .bool(true)]
        )
        let json = withWallpaper.json()
        XCTAssertTrue(json.contains("\"relogio-classico\""))
        XCTAssertFalse(json.contains("\"wallpaper\":null"))

        XCTAssertEqual(PageMessage.parse(["type": "openWallpaperGallery"]), .openWallpaperGallery)
    }
}
