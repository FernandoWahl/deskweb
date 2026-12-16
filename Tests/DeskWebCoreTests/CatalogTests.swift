import XCTest
@testable import DeskWebCore

final class CatalogTests: XCTestCase {
    private struct Entry: Identifiable, Equatable { let id: String; let name: String }
    private struct Local: Equatable { let file: String; let origin: String? }

    private let entries = [Entry(id: "clima", name: "Clima"), Entry(id: "cpu", name: "CPU"), Entry(id: "nota", name: "Nota")]
    private let statuses: [String: GalleryStatus] = ["clima": .installed(edited: false), "cpu": .updateAvailable(edited: false)]

    private func merge(_ locals: [Local]) -> [CatalogItem<Entry, Local>] {
        Catalog.merge(entries: entries, locals: locals, key: \.file, origin: \.origin) { self.statuses[$0.id] ?? .notInstalled }
    }

    func testSeusVemPrimeiroEOsDaGaleriaLevamOArquivoLocal() {
        let items = merge([Local(file: "clima", origin: "clima"), Local(file: "cafe", origin: nil), Local(file: "cpu", origin: "cpu")])

        XCTAssertEqual(items.map(\.id), ["local:cafe", "clima", "cpu", "nota"])
        XCTAssertEqual(items[0].local?.file, "cafe")
        XCTAssertNil(items[0].entry)
        XCTAssertEqual(items[1].local?.file, "clima")
        XCTAssertEqual(items[1].entry?.name, "Clima")
        XCTAssertNil(items[3].local)
    }

    func testEstadoDeCadaItem() {
        let items = merge([Local(file: "clima", origin: "clima"), Local(file: "cafe", origin: nil), Local(file: "cpu", origin: "cpu")])
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })

        XCTAssertTrue(byID["local:cafe"]!.isMine)
        XCTAssertTrue(byID["local:cafe"]!.isInstalled)
        XCTAssertFalse(byID["local:cafe"]!.hasUpdate)
        XCTAssertFalse(byID["clima"]!.isMine)
        XCTAssertTrue(byID["clima"]!.isInstalled)
        XCTAssertTrue(byID["cpu"]!.hasUpdate)
        XCTAssertFalse(byID["nota"]!.isInstalled)
    }

    func testOrigemQueSumiuDaGaleriaViraSeu() {
        let items = merge([Local(file: "velho", origin: "removido-da-galeria")])
        XCTAssertEqual(items.first?.id, "local:velho")
        XCTAssertTrue(items.first!.isMine)
    }

    func testFiltros() {
        let items = merge([Local(file: "clima", origin: "clima"), Local(file: "cafe", origin: nil), Local(file: "cpu", origin: "cpu")])
        let ids = { (filter: CatalogFilter) in Catalog.filter(items, by: filter).map(\.id) }

        XCTAssertEqual(ids(.all), ["local:cafe", "clima", "cpu", "nota"])
        XCTAssertEqual(ids(.installed), ["local:cafe", "clima", "cpu"])
        XCTAssertEqual(ids(.available), ["nota"])
        XCTAssertEqual(ids(.mine), ["local:cafe"])
        XCTAssertEqual(ids(.updates), ["cpu"])
    }

    func testContagemPorFiltro() {
        let items = merge([Local(file: "cafe", origin: nil), Local(file: "cpu", origin: "cpu")])
        let counts = Catalog.counts(items)

        XCTAssertEqual(counts[.all], 4)
        XCTAssertEqual(counts[.installed], 3)
        XCTAssertEqual(counts[.available], 1)
        XCTAssertEqual(counts[.mine], 1)
        XCTAssertEqual(counts[.updates], 1)
    }

    func testBuscaIgnoraAcentoEMaiusculas() {
        XCTAssertTrue(Catalog.matches(query: "previsao CEU", text: "Previsão do céu"))
        XCTAssertFalse(Catalog.matches(query: "lua", text: "Previsão do céu"))
        XCTAssertTrue(Catalog.matches(query: "  ", text: "qualquer"))
    }
}
