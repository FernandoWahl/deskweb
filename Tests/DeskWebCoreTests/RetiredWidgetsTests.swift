import XCTest
@testable import DeskWebCore

final class RetiredWidgetsTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!
    private var folder: URL!

    override func setUp() {
        suite = "RetiredWidgetsTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("retired-\(UUID().uuidString)")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    private func layer(_ widgets: [WidgetPlacement]) -> ScreenWidgets {
        var layer = ScreenWidgets()
        layer.widgets = widgets
        return layer
    }

    private func source(_ move: RetiredWidgets.Move) -> Data? { Data("conteúdo de \(move.file)".utf8) }

    func testTrocaRelogioECpuEmTodosOsPerfisEInstalaDaGaleria() throws {
        let store = ScreenStore(defaults: defaults)
        store.setWidgets(layer([WidgetPlacement(id: "a", widget: "clock", x: 0, y: 0, w: 3, h: 1),
                                WidgetPlacement(id: "b", widget: "user:nota", x: 3, y: 0, w: 2, h: 2)]), for: "TELA")
        let outro = store.createProfile(name: "Trabalho", symbol: .briefcase, color: .blue, copying: nil)
        store.setWidgets(layer([WidgetPlacement(id: "c", widget: "cpu", x: 1, y: 1, w: 2, h: 2)]), for: "TELA", in: outro.id)
        let installs = GalleryInstalls(defaults: defaults)

        let moved = RetiredWidgets.migrate(store: store, folder: folder, installs: installs, source: source)

        XCTAssertEqual(moved, ["clock", "cpu"])
        XCTAssertEqual(store.widgets(for: "TELA").widgets.map(\.widget), ["user:relogio", "user:nota"])
        XCTAssertEqual(store.widgets(for: "TELA").widgets[0].w, 3) // posição e tamanho ficam
        XCTAssertEqual(store.widgets(for: "TELA", in: outro.id).widgets.map(\.widget), ["user:cpu"])
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("relogio.widget.vue"), encoding: .utf8), "conteúdo de relogio.widget.vue")
        XCTAssertEqual(installs.install(for: "relogio")?.file, "relogio.widget.vue")
        XCTAssertEqual(installs.install(for: "cpu")?.sha256, GalleryPolicy.sha256(Data("conteúdo de cpu.widget.vue".utf8)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("contador-de-dias.widget.vue").path))
    }

    func testExemploViraArquivoSeuSemRegistroDaGaleria() {
        let store = ScreenStore(defaults: defaults)
        store.setWidgets(layer([WidgetPlacement(id: "a", widget: "example:contador-de-dias", x: 0, y: 0, w: 2, h: 1,
                                                options: ["titulo": .string("Viagem")])]), for: "TELA")
        let installs = GalleryInstalls(defaults: defaults)
        RetiredWidgets.migrate(store: store, folder: folder, installs: installs, source: source)
        let item = store.widgets(for: "TELA").widgets[0]
        XCTAssertEqual(item.widget, "user:contador-de-dias")
        XCTAssertEqual(item.options, ["titulo": .string("Viagem")])
        XCTAssertTrue(installs.all.isEmpty)
    }

    func testArquivoQueJaExisteNaoESobrescrito() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let meu = folder.appendingPathComponent("relogio.widget.vue")
        try "meu relógio editado".write(to: meu, atomically: true, encoding: .utf8)
        let store = ScreenStore(defaults: defaults)
        store.setWidgets(layer([WidgetPlacement(widget: "clock", x: 0, y: 0, w: 2, h: 1)]), for: "TELA")
        let installs = GalleryInstalls(defaults: defaults)
        RetiredWidgets.migrate(store: store, folder: folder, installs: installs, source: source)
        XCTAssertEqual(try String(contentsOf: meu, encoding: .utf8), "meu relógio editado")
        XCTAssertNil(installs.install(for: "relogio"))
        XCTAssertEqual(store.widgets(for: "TELA").widgets[0].widget, "user:relogio")
    }

    func testSemConteudoDoAppNadaMuda() {
        let store = ScreenStore(defaults: defaults)
        store.setWidgets(layer([WidgetPlacement(widget: "cpu", x: 0, y: 0, w: 2, h: 2)]), for: "TELA")
        let moved = RetiredWidgets.migrate(store: store, folder: folder, installs: GalleryInstalls(defaults: defaults)) { _ in nil }
        XCTAssertEqual(moved, [])
        XCTAssertEqual(store.widgets(for: "TELA").widgets[0].widget, "cpu")
    }

    func testQuemNaoUsaNadaNaoGanhaArquivo() {
        let store = ScreenStore(defaults: defaults)
        XCTAssertEqual(RetiredWidgets.migrate(store: store, folder: folder, installs: GalleryInstalls(defaults: defaults), source: source), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }
}
