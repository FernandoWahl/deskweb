import XCTest
@testable import DeskWebCore

final class WidgetTests: XCTestCase {
    // 1440 × 900: área útil 1376 × 812; automático = 6 linhas; quadro (812 − 5 × 12) / 6 = 125,33;
    // colunas = (1376 + 12) / 137,33 = 10; reserva de 2 para os testes de área reservada.
    private let grid = WidgetGrid(width: 1440, height: 900, iconColumns: 1, iconRows: 2)

    private func item(_ id: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, widget: String = "clock") -> WidgetPlacement {
        WidgetPlacement(id: id, widget: widget, x: x, y: y, w: w, h: h)
    }

    func testSquareCellsFillTheScreen() {
        XCTAssertEqual(grid.rows, 6)
        XCTAssertEqual(grid.columns, 10)
        XCTAssertEqual(grid.cell, (812 - 60) / 6, accuracy: 0.001)
        // Fecha exatamente as duas bordas: altura e largura úteis.
        XCTAssertEqual(Double(grid.rows) * grid.cell + Double(grid.rows - 1) * grid.gapY, 812, accuracy: 0.001)
        XCTAssertEqual(Double(grid.columns) * grid.cell + Double(grid.columns - 1) * grid.gapX, 1376, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(grid.gapX, grid.gapY)
        XCTAssertEqual(grid.originX, 32)
        XCTAssertEqual(grid.originY, 56)
    }

    func testBiggerScreensGetMoreSquares() {
        let big = WidgetGrid(width: 2560, height: 1440)
        XCTAssertGreaterThan(big.columns, grid.columns)
        XCTAssertGreaterThan(big.rows, grid.rows)
        XCTAssertEqual(big.cell, grid.cell, accuracy: 15) // proporcionais: quadros de tamanho parecido
    }

    func testChosenRowsDecideTheSquareSize() {
        let four = WidgetGrid(width: 1440, height: 900, rows: 4)
        XCTAssertEqual(four.rows, 4)
        XCTAssertEqual(four.cell, (812 - 36) / 4, accuracy: 0.001)
        XCTAssertEqual(four.columns, Int((1376 + 12) / (four.cell + 12)))
    }

    func testTinyScreenHasNoGrid() {
        let tiny = WidgetGrid(width: 50, height: 50)
        XCTAssertEqual(tiny.columns, 0)
        XCTAssertEqual(tiny.rows, 0)
        XCTAssertNil(tiny.reserved)
        XCTAssertNil(tiny.firstFree(WidgetSize(w: 1, h: 1), among: []))
    }

    func testTopRightCornerIsReservedForDesktopIcons() {
        XCTAssertEqual(grid.reserved?.x, 9)
        XCTAssertEqual(grid.reserved?.h, 2)
        XCTAssertFalse(grid.fits(item("a", 8, 0, 2, 1), among: []))
        XCTAssertFalse(grid.fits(item("a", 9, 1, 1, 1), among: []))
        XCTAssertTrue(grid.fits(item("a", 9, 2, 1, 1), among: []))
        XCTAssertEqual(WidgetGrid(width: 1440, height: 900).reserved?.h, 1) // padrão: 1 quadro
        XCTAssertNil(WidgetGrid(width: 1440, height: 900, iconColumns: 0).reserved)
    }

    func testIconAreaColumnsAndFullHeight() {
        let wide = WidgetGrid(width: 1440, height: 900, iconColumns: 3, iconRows: nil)
        XCTAssertEqual(wide.reserved, WidgetPlacement(id: "reserved", widget: "reserved", x: 7, y: 0, w: 3, h: 6))
        XCTAssertFalse(wide.fits(item("a", 7, 5, 1, 1), among: []))
        XCTAssertTrue(wide.fits(item("a", 6, 5, 1, 1), among: []))
        // Mais que a grade: limita às colunas e linhas que existem.
        let all = WidgetGrid(width: 1440, height: 900, iconColumns: 99, iconRows: 99)
        XCTAssertEqual(all.reserved?.w, 10)
        XCTAssertEqual(all.reserved?.h, 6)
    }

    func testHiddenDesktopIconsReserveNothing() {
        let layer = ScreenWidgets(iconColumns: 2, iconRows: nil)
        XCTAssertEqual(WidgetGrid(width: 1440, height: 900, layer: layer).reserved?.w, 2)
        XCTAssertNil(WidgetGrid(width: 1440, height: 900, layer: layer, iconsVisible: false).reserved)
    }

    func testFitsChecksBoundsAndOverlapButIgnoresItself() {
        let a = item("a", 0, 0, 2, 2)
        XCTAssertTrue(grid.fits(a, among: [a]))
        XCTAssertFalse(grid.fits(item("b", 1, 1, 2, 1), among: [a]))
        XCTAssertTrue(grid.fits(item("b", 2, 0, 2, 1), among: [a]))
        XCTAssertFalse(grid.fits(item("b", -1, 0, 1, 1), among: []))
        XCTAssertFalse(grid.fits(item("b", 0, 5, 1, 2), among: []))
        XCTAssertFalse(grid.fits(item("b", 0, 0, 0, 1), among: []))
    }

    func testFirstFreeSkipsTakenAndReservedCells() {
        let spot = grid.firstFree(WidgetSize(w: 2, h: 1), among: [item("a", 0, 0, 8, 1)])
        XCTAssertEqual(spot?.x, 0)
        XCTAssertEqual(spot?.y, 1)
    }

    func testArrangeClampsSizesAndMovesWhatDoesNotFit() {
        let items = [
            item("a", 0, 0, 1, 1),                 // relógio menor que o mínimo (2×1)
            item("b", 1, 0, 2, 2, widget: "cpu"),  // bate no "a" depois de ajustado
            item("c", 50, 50, 2, 1),               // fora da tela
            item("d", 0, 3, 9, 9, widget: "cpu"),  // maior que o máximo (4×3)
        ]
        let specs = [
            "clock": WidgetSpec(title: "Relógio", symbol: "clock", defaultSize: WidgetSize(w: 2, h: 1), minSize: WidgetSize(w: 2, h: 1), maxSize: WidgetSize(w: 6, h: 3)),
            "cpu": WidgetSpec(title: "CPU", symbol: "cpu", defaultSize: WidgetSize(w: 2, h: 2), minSize: WidgetSize(w: 2, h: 1), maxSize: WidgetSize(w: 4, h: 3)),
        ]
        let arranged = grid.arrange(items, specs: specs)
        XCTAssertEqual(arranged.map(\.id), ["a", "b", "c", "d"])
        let byID = Dictionary(uniqueKeysWithValues: arranged.map { ($0.id, $0) })
        XCTAssertEqual(byID["a"]?.w, 2)
        XCTAssertEqual(byID["d"]?.w, 4)
        XCTAssertEqual(byID["d"]?.h, 3)
        for x in arranged { XCTAssertTrue(grid.fits(x, among: arranged), x.id) }
    }

    func testArrangeDropsWhatFitsNowhere() {
        let tiny = WidgetGrid(width: 330, height: 250, rows: 1, iconColumns: 1) // 1 linha de 162: 1 coluna, reservada
        XCTAssertTrue(tiny.arrange([item("a", 0, 0, 2, 1)]).isEmpty)
    }

    func testStorePerScreenAndLimits() {
        let defaults = UserDefaults(suiteName: "deskweb.tests.\(UUID().uuidString)")!
        let store = ScreenStore(defaults: defaults)
        XCTAssertEqual(store.widgets(for: "A"), ScreenWidgets())
        store.setWidgets(ScreenWidgets(rows: 99, widgets: [item("a", 0, 0, 2, 1)], iconColumns: 9, iconRows: nil), for: "A")
        XCTAssertEqual(store.widgets(for: "A").rows, ScreenWidgets.rowsRange.upperBound)
        XCTAssertEqual(store.widgets(for: "A").iconColumns, ScreenWidgets.iconColumnsRange.upperBound)
        XCTAssertNil(store.widgets(for: "A").iconRows) // altura toda sobrevive à gravação
        XCTAssertEqual(store.widgets(for: "A").widgets.count, 1)
        XCTAssertTrue(store.widgets(for: "B").widgets.isEmpty)
        XCTAssertNil(store.widgets(for: "B").rows)
    }

    func testOldDataDecodes() throws {
        // Dados da primeira versão (com "cell", sem "rows" e "reserved").
        let json = #"{"cell":120,"widgets":[{"id":"a","widget":"clock","x":0,"y":0,"w":2,"h":1}]}"#
        let decoded = try JSONDecoder().decode(ScreenWidgets.self, from: json.data(using: .utf8)!)
        XCTAssertNil(decoded.rows)
        XCTAssertEqual(decoded.iconColumns, 1)
        XCTAssertEqual(decoded.iconRows, 1)
        XCTAssertEqual(decoded.widgets.first?.widget, "clock")
    }

    func testContextJSONCarriesWidgetsOrNull() {
        let screen = DeskContext.Screen(id: "S", name: "Tela", index: 1)
        XCTAssertTrue(DeskContext(screen: screen, space: nil, interactive: false).json().contains("\"widgets\":null"))
        let layer = WidgetLayer(grid: grid, items: [item("a", 0, 0, 2, 1)], editing: true)
        let json = DeskContext(screen: screen, space: nil, interactive: false, widgets: layer).json()
        XCTAssertTrue(json.contains("\"editing\":true"))
        XCTAssertTrue(json.contains("\"columns\":10"))
        XCTAssertFalse(json.contains("\"widgets\":null"))
    }
}

final class PageMessageTests: XCTestCase {
    func testParsesLayoutAndDone() {
        let body: [String: Any] = ["type": "layout", "items": [["id": "a", "widget": "cpu", "x": 1, "y": 2, "w": 2, "h": 2]]]
        XCTAssertEqual(PageMessage.parse(body), .layout([WidgetPlacement(id: "a", widget: "cpu", x: 1, y: 2, w: 2, h: 2)]))
        XCTAssertEqual(PageMessage.parse(["type": "doneEditing"]), .doneEditing)
        XCTAssertEqual(PageMessage.parse(["type": "openOptions", "id": "a"]), .openOptions("a"))
        XCTAssertEqual(PageMessage.parse(["type": "removeWidget", "id": "a"]), .removeWidget("a"))
        XCTAssertEqual(PageMessage.parse(["type": "addWidget", "x": 120, "y": 40.5]), .addWidget(x: 120, y: 40.5))
        XCTAssertEqual(PageMessage.parse(["type": "addWidget"]), .addWidget(x: nil, y: nil))
        XCTAssertNil(PageMessage.parse(["type": "removeWidget"]))
        XCTAssertNil(PageMessage.parse(["type": "openOptions", "id": ""]))
    }

    func testIgnoresGarbage() {
        XCTAssertNil(PageMessage.parse("oi"))
        XCTAssertNil(PageMessage.parse(["type": "deleteEverything"]))
        XCTAssertNil(PageMessage.parse(["type": "layout", "items": [["id": "a"]]]))
        XCTAssertNil(PageMessage.parse(["type": "layout"]))
    }
}
