import XCTest
@testable import DeskWebCore

final class WidgetTests: XCTestCase {
    // 1440 × 900 com 6 linhas: área útil 1376 × 812; quadro (812 − 5 × 12) / 6 = 125,33;
    // colunas = (1376 + 12) / 137,33 = 10; reserva de 2 para os testes de área reservada.
    private let grid = WidgetGrid(width: 1440, height: 900, rows: 6, iconColumns: 1, iconRows: 2)

    private func item(_ id: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, widget: String = "clock") -> WidgetPlacement {
        WidgetPlacement(id: id, widget: widget, x: x, y: y, w: w, h: h)
    }

    func testSquareCellsFillTheScreen() {
        XCTAssertEqual(grid.rows, 6)
        XCTAssertEqual(grid.columns, 10)
        XCTAssertEqual(grid.cell, (812 - 60) / 6, accuracy: 0.001)
        // Fecha exatamente as duas bordas: altura e largura úteis.
        XCTAssertEqual(Double(grid.rows) * grid.cell + Double(grid.rows - 1) * grid.gapY, 812, accuracy: 0.001)
        // Mesmo espaço entre colunas e entre linhas; a grade ocupa a largura útil inteira, sem sobra nas laterais.
        XCTAssertEqual(grid.gapX, grid.gapY)
        XCTAssertEqual(Double(grid.columns) * grid.cellWidth + Double(grid.columns - 1) * grid.gapX, 1376, accuracy: 0.001)
        XCTAssertEqual(grid.cellWidth, (1376 - 108) / 10, accuracy: 0.001) // 126,8: quase quadrado
        XCTAssertEqual(grid.originX, 32)
        XCTAssertEqual(grid.originY, 56)
    }

    func testAutomaticSquaresStayBetweenTheLimits() {
        // Padrão 80...112, meio 96: (812 + 12) / 108 = 7,6 → 8 linhas de 91; (1376 + 12) / 103 = 13,5 → 13 colunas de 94,8.
        let auto = WidgetGrid(width: 1440, height: 900)
        XCTAssertEqual(auto.rows, 8)
        XCTAssertEqual(auto.cell, (812 - 84) / 8, accuracy: 0.001)
        XCTAssertEqual(auto.columns, 13)
        XCTAssertEqual(auto.cellWidth, (1376 - 144) / 13, accuracy: 0.001)
        for screen in [(1440.0, 900.0), (1920, 1080), (2560, 1440), (3440, 1440), (1512, 982)] {
            let g = WidgetGrid(width: screen.0, height: screen.1)
            XCTAssertTrue((80...112).contains(g.cell), "\(screen) altura \(g.cell)")
            XCTAssertTrue((80...112).contains(g.cellWidth), "\(screen) largura \(g.cellWidth)")
            XCTAssertEqual(Double(g.columns) * g.cellWidth + Double(g.columns - 1) * g.gapX, screen.0 - 64, accuracy: 0.001)
            XCTAssertEqual(Double(g.rows) * g.cell + Double(g.rows - 1) * g.gapY, screen.1 - 88, accuracy: 0.001)
        }
        // Faixa escolhida: quadros maiores, menos linhas.
        let big = WidgetGrid(width: 1440, height: 900, layer: ScreenWidgets(cellMin: 150, cellMax: 200))
        XCTAssertTrue((150...200).contains(big.cell))
        XCTAssertTrue((150...200).contains(big.cellWidth))
        // Mínimo acima do máximo: vale a faixa invertida.
        XCTAssertEqual(ScreenWidgets(cellMin: 140, cellMax: 100).cellLimits, 100...140)
        XCTAssertEqual(ScreenWidgets(cellMin: 10, cellMax: 999).cellLimits, 60...240)
    }

    func testCellLimitsAreSavedOnlyWhenChosen() throws {
        let plain = String(data: try JSONEncoder().encode(ScreenWidgets()), encoding: .utf8)!
        XCTAssertFalse(plain.contains("cellMin"))
        let chosen = ScreenWidgets(cellMin: 90, cellMax: 130)
        let decoded = try JSONDecoder().decode(ScreenWidgets.self, from: JSONEncoder().encode(chosen))
        XCTAssertEqual(decoded.cellLimits, 90...130)
    }

    func testCellAndItemUnderAPoint() {
        let grid = self.grid
        let step = grid.cell + grid.gapY
        let stepX = grid.cellWidth + grid.gapX
        let point = { (x: Int, y: Int) in (grid.originX + Double(x) * stepX + 1, grid.originY + Double(y) * step + 1) }
        XCTAssertTrue(grid.cell(atX: point(3, 2).0, y: point(3, 2).1)! == (3, 2))
        XCTAssertNil(grid.cell(atX: grid.originX - 1, y: grid.originY + 1))           // margem
        XCTAssertNil(grid.cell(atX: grid.originX + grid.cellWidth + 2, y: grid.originY + 1)) // espaço entre quadros
        XCTAssertNil(grid.cell(atX: 1439, y: 899))                                          // margem
        let a = item("a", 1, 1, 2, 2)
        XCTAssertEqual(grid.item(atX: grid.originX + 2 * stepX - 4, y: grid.originY + step + 1, among: [a]), a) // espaço dentro dele
        XCTAssertNil(grid.item(atX: point(0, 0).0, y: point(0, 0).1, among: [a]))
    }

    func testSizesThatFitFromTheSameCorner() {
        let a = item("a", 0, 0, 1, 1)
        let wall = item("b", 2, 0, 1, 1)
        let sizes = grid.sizes(for: a, min: WidgetSize(w: 1, h: 1), max: WidgetSize(w: 3, h: 2), among: [a, wall])
        XCTAssertEqual(sizes, [WidgetSize(w: 1, h: 1), WidgetSize(w: 2, h: 1), WidgetSize(w: 1, h: 2), WidgetSize(w: 2, h: 2)])
    }

    func testBiggerScreensGetMoreSquares() {
        let small = WidgetGrid(width: 1440, height: 900)
        let big = WidgetGrid(width: 2560, height: 1440)
        XCTAssertGreaterThan(big.columns, small.columns)
        XCTAssertGreaterThan(big.rows, small.rows)
        XCTAssertEqual(big.cell, small.cell, accuracy: 15) // proporcionais: quadros de tamanho parecido
    }

    func testChosenRowsDecideTheSquareSize() {
        let four = WidgetGrid(width: 1440, height: 900, rows: 4)
        XCTAssertEqual(four.gapX, 12)
        XCTAssertEqual(four.rows, 4)
        XCTAssertEqual(four.cell, (812 - 36) / 4, accuracy: 0.001)
        XCTAssertEqual(four.columns, Int(((1376 + 12) / (four.cell + 12)).rounded()))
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
        XCTAssertEqual(WidgetGrid(width: 1440, height: 900, rows: 6).reserved?.h, 1) // padrão: 1 quadro
        XCTAssertNil(WidgetGrid(width: 1440, height: 900, rows: 6, iconColumns: 0).reserved)
    }

    func testIconAreaColumnsAndFullHeight() {
        let wide = WidgetGrid(width: 1440, height: 900, rows: 6, iconColumns: 3, iconRows: nil)
        XCTAssertEqual(wide.reserved, WidgetPlacement(id: "reserved", widget: "reserved", x: 7, y: 0, w: 3, h: 6))
        XCTAssertFalse(wide.fits(item("a", 7, 5, 1, 1), among: []))
        XCTAssertTrue(wide.fits(item("a", 6, 5, 1, 1), among: []))
        // Mais que a grade: limita às colunas e linhas que existem.
        let all = WidgetGrid(width: 1440, height: 900, rows: 6, iconColumns: 99, iconRows: 99)
        XCTAssertEqual(all.reserved?.w, 10)
        XCTAssertEqual(all.reserved?.h, 6)
    }

    func testHiddenDesktopIconsReserveNothing() {
        let layer = ScreenWidgets(rows: 6, iconColumns: 2, iconRows: nil)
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

    func testWidgetFromAnotherScreenLandsNearThePointer() throws {
        let grid = WidgetGrid(width: 1440, height: 900, iconColumns: 0)
        let two = WidgetSize(w: 2, h: 2)
        // Segurado pelo meio.
        let x = grid.originX + 5 * (grid.cellWidth + grid.gapX) - grid.gapX / 2
        let y = grid.originY + 4 * (grid.cell + grid.gapY) - grid.gapY / 2
        XCTAssertTrue(grid.corner(of: two, atX: x, y: y, grab: (0.5, 0.5)) == (4, 3))
        XCTAssertTrue(grid.corner(of: two, atX: -900, y: 1e300, grab: (0.5, 0.5)) == (0, grid.rows - 2))

        var guest = item("a", 0, 0, 2, 2)
        guest.options = ["cor": .string("azul")]
        var expected = guest
        expected.x = 4; expected.y = 3
        XCTAssertEqual(grid.landing(of: guest, spec: nil, near: (4, 3), among: []), expected, "id e opções vão junto")

        let taken = [item("a", 4, 3, 1, 2)]
        let landed = try XCTUnwrap(grid.landing(of: guest, spec: nil, near: (4, 3), among: taken))
        XCTAssertTrue((landed.x, landed.y) == (5, 3), "o lugar livre mais perto")
        XCTAssertNotEqual(landed.id, "a", "dois widgets não ficam com o mesmo id")
        let first = try XCTUnwrap(grid.landing(of: guest, spec: nil, among: taken))
        XCTAssertTrue((first.x, first.y) == (0, 0))

        let full = [item("b", 0, 0, grid.columns, grid.rows - 1)]
        XCTAssertNil(grid.landing(of: guest, spec: nil, near: (4, 3), among: full))
        let one = WidgetSize(w: 1, h: 1)
        let spec = WidgetSpec(title: "", symbol: "", defaultSize: two, minSize: one, maxSize: two)
        let small = try XCTUnwrap(grid.landing(of: guest, spec: spec, near: (4, 3), among: full))
        XCTAssertTrue((small.x, small.y, small.w, small.h) == (4, grid.rows - 1, 1, 1))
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
        XCTAssertEqual(PageMessage.parse(["type": "carry", "id": "a", "x": -40, "y": 12.5, "grabX": 0.25, "grabY": 7]),
                       .carry("a", x: -40, y: 12.5, grabX: 0.25, grabY: 1))
        XCTAssertNil(PageMessage.parse(["type": "carry", "id": "a", "x": 1]))
        XCTAssertEqual(PageMessage.parse(["type": "carryEnd", "drop": true]), .carryEnd(drop: true))
        XCTAssertEqual(PageMessage.parse(["type": "carryEnd"]), .carryEnd(drop: false))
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
