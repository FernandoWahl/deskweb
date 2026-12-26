import XCTest
@testable import DeskWebCore

final class ThemeTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("temas-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    private func widget(_ name: String) throws -> LibraryWidget {
        let options = """
        [{"key":"token","type":"text","label":"T","default":"","secret":true},{"key":"url","type":"text","label":"U","default":""},
         {"key":"grafico","type":"toggle","label":"G","default":true},{"key":"modo","type":"choice","label":"M","default":"a","choices":[{"value":"a","label":"A"},{"value":"b","label":"B"}]}]
        """
        let json = #"{"name":"W","description":"","icon":"x","size":{"default":{"w":2,"h":2},"min":{"w":1,"h":1},"max":{"w":4,"h":4}},"options":\#(options),"network":false}"#
        let file = folder.appendingPathComponent("\(name).widget.vue")
        try "código de \(name)".write(to: file, atomically: true, encoding: .utf8)
        let manifest = try JSONDecoder().decode(WidgetManifest.self, from: Data(json.utf8))
        return LibraryWidget(id: "user:\(name)", kind: .user, file: file, result: .success(CompiledWidget(manifest: manifest, code: "", css: "")))
    }

    private func scene() throws -> LibraryWallpaper {
        let json = #"{"name":"Fotos","options":{"arquivos":{"type":"media","label":"F","default":[]},"city":{"type":"city","label":"C"},"titulo":{"type":"text","label":"T","default":""},"clock":{"type":"toggle","label":"R","default":true}}}"#
        let manifest = try JSONDecoder().decode(WallpaperManifest.self, from: Data(json.utf8))
        return LibraryWallpaper(id: "fotos", file: folder.appendingPathComponent("fotos.wallpaper.vue"),
                                result: .success(CompiledWallpaper(manifest: manifest, code: "", css: "")))
    }

    private let secrets: [String: WidgetOptionValue] = ["token": .string("ghp_segredo"), "url": .string("https://interno"), "grafico": .bool(false), "modo": .string("b")]

    func testSharedFileHasNothingPersonal() throws {
        let own = try widget("meu"), cpu = try widget("cpu")
        var profile = Profile(name: "Casa", defaultURL: "https://painel", urls: ["tela": "https://outra"])
        profile.page.wallpaperOptions = ["arquivos": .list(["/Users/alguem/Fotos"]), "titulo": .string("Família"), "clock": .bool(false),
                                         "city": .city(WallpaperCityValue(city: "Recife", lat: -8, lon: -34))]
        profile.page.city = "Recife"
        let layout = ScreenWidgets(widgets: [
            WidgetPlacement(widget: "user:meu", x: 0, y: 0, w: 2, h: 2, options: secrets),
            WidgetPlacement(widget: "user:cpu", x: 2, y: 0, w: 2, h: 2),
            DeskShortcut.placement(path: "/Users/alguem/Projetos", kind: .folder, x: 4, y: 0),
            WidgetPlacement(widget: "user:apagado", x: 5, y: 0, w: 1, h: 1),
        ])
        let theme = try Theme.share(name: "Minha mesa", author: "", profile: profile, layout: layout, wallpaper: scene(), widgets: [own, cpu],
                                    isFromGallery: { !$0.lastPathComponent.hasPrefix("meu") }, media: [])
        let text = try XCTUnwrap(String(data: theme.data(), encoding: .utf8))
        for secret in ["ghp_segredo", "interno", "/Users", "Família", "Recife", "painel", "outra", "apagado"] { XCTAssertFalse(text.contains(secret), secret) }
        XCTAssertEqual(theme.layout.widgets.map(\.widget), ["user:meu", "user:cpu"])
        XCTAssertEqual(theme.layout.widgets[0].options, ["grafico": .bool(false), "modo": .string("b")])
        XCTAssertEqual(theme.widgetFiles, ["meu.widget.vue": "código de meu"])
        XCTAssertEqual(theme.wallpaper?.options, ["clock": .bool(false)])
        XCTAssertEqual(try Theme.parse(theme.data()), theme)
    }

    /// Um arquivo recebido não escolhe para onde vão as chamadas com as contas daqui, nem que pasta a página lê.
    func testReceivedThemeCannotSetAddressesOrPaths() throws {
        let theme = Theme(name: "Isca", wallpaper: .init(id: "fotos", options: ["arquivos": .list(["/Users"]), "clock": .bool(false)]),
                          layout: ScreenWidgets(widgets: [WidgetPlacement(widget: "user:cpu", x: 1, y: 2, w: 2, h: 2, options: secrets),
                                                          WidgetPlacement(widget: "user:falta", x: 0, y: 0, w: 1, h: 1)]))
        var base = PageSettings()
        let recife = WallpaperOptionValue.city(WallpaperCityValue(city: "Recife", lat: -8, lon: -34))
        base.wallpaperOptions = ["city": recife, "titulo": .string("Meu")]
        let manifests = ["user:cpu": try XCTUnwrap(widget("cpu").compiled?.manifest)]
        let profile = theme.profile(id: "theme-isca", base: base, screens: ["a", "b"], wallpaper: try scene().compiled?.manifest, widgets: manifests, mediaFolder: nil)
        XCTAssertEqual(profile.page.wallpaperOptions, ["arquivos": .list([]), "clock": .bool(false), "city": recife])
        XCTAssertEqual(Set(profile.widgets.keys), ["a", "b"])
        XCTAssertEqual(profile.widgets["a"]?.widgets.map(\.widget), ["user:cpu"])
        XCTAssertEqual(profile.widgets["a"]?.widgets.first?.options, ["grafico": .bool(false), "modo": .string("b")])
        XCTAssertNil(profile.defaultURL)
    }

    func testRefusesWhatIsNotAThemeAndCleansFileNames() throws {
        let parse = { (json: String) in try Theme.parse(Data(json.utf8)) }
        XCTAssertThrowsError(try parse("oi")) { XCTAssertEqual($0 as? Theme.Failure, .notATheme) }
        XCTAssertThrowsError(try parse(#"{"format":"outro","version":1,"name":"a","layout":{}}"#)) { XCTAssertEqual($0 as? Theme.Failure, .notATheme) }
        XCTAssertThrowsError(try parse(#"{"format":"deskweb-theme","version":2,"name":"a","layout":{}}"#)) { XCTAssertEqual($0 as? Theme.Failure, .newer) }
        let theme = try parse(#"{"format":"deskweb-theme","version":1,"name":" a ","layout":{},"widgetFiles":{"../x.widget.vue":"1","a.sh":"2","b.widget.vue":"3"}}"#)
        XCTAssertEqual(theme.name, "a")
        XCTAssertEqual(theme.widgetFiles, ["b.widget.vue": "3"])
    }

    func testStoreKeepsPhotosApartAndNeverOverwrites() throws {
        let store = ThemeStore(folder: folder.appendingPathComponent("temas"))
        XCTAssertEqual(store.items(), [])
        let theme = Theme(name: "Praia", media: [.init(name: "../../x.JPG", data: Data("foto".utf8))])
        let first = try store.add(theme), second = try store.add(theme)
        XCTAssertEqual([first.id, second.id], ["praia", "praia-2"])
        XCTAssertEqual(store.items().map(\.theme.media), [[], []])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: XCTUnwrap(store.media(of: "praia"))), ["0001.jpg"])
        try store.delete("praia", keepsMedia: true)
        try store.delete("praia-2", keepsMedia: false)
        XCTAssertNotNil(store.media(of: "praia"))
        XCTAssertNil(store.media(of: "praia-2"))
        XCTAssertEqual(store.items(), [])
    }

    func testBuiltInThemesUseOnlyTheGallery() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let widgets = try GalleryIndex.decode(Data(contentsOf: root.appendingPathComponent("gallery/index.json"))).widgets.map { "user:\($0.id)" }
        let scenes = try WallpaperGalleryIndex.decode(Data(contentsOf: root.appendingPathComponent("wallpapers/index.json"))).wallpapers.map(\.id)
        for name in ["dev", "minimalista", "foco"] {
            let theme = try Theme.read(root.appendingPathComponent("themes/\(name).deskwebtheme"))
            XCTAssertTrue(scenes.contains(try XCTUnwrap(theme.wallpaper?.id)), name)
            XCTAssertTrue(theme.layout.widgets.allSatisfy { widgets.contains($0.widget) }, name)
            XCTAssertTrue(theme.widgetFiles.isEmpty && theme.wallpaperFiles.isEmpty, name)
        }
    }
}
