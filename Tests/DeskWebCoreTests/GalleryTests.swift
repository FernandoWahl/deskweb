import XCTest
@testable import DeskWebCore

final class GalleryTests: XCTestCase {
    private func entry(_ id: String = "rede", version: String = "1.2", category: GalleryCategory = .mac,
                       name: String = "Rede", description: String = "Velocidade de envio e recebimento") -> GalleryEntry {
        GalleryEntry(id: id, name: name, description: description, category: category, version: version,
                     file: "\(id).widget.vue", icon: "arrow.up.arrow.down", size: [2, 1])
    }

    func testDecodeSkipsInvalidAndUnsafeEntries() throws {
        let json = """
        {"widgets": [
          {"id": "rede", "name": "Rede", "description": "d", "category": "mac", "version": "1.0", "file": "rede.widget.vue", "icon": "wifi", "size": [2, 1], "network": false},
          {"id": "mal", "name": "x", "description": "d", "category": "mac", "version": "1.0", "file": "../../etc.widget.vue", "icon": "x", "size": [1, 1], "network": false},
          {"id": "outra", "name": "x", "description": "d", "category": "desconhecida", "version": "1.0", "file": "outra.widget.vue", "icon": "x", "size": [1, 1], "network": false},
          {"id": "sem-versao", "name": "x", "description": "d", "category": "mac", "version": "abc", "file": "sem-versao.widget.vue", "icon": "x", "size": [1, 1], "network": false},
          {"id": "rede", "name": "Repetida", "description": "d", "category": "mac", "version": "2.0", "file": "rede.widget.vue", "icon": "x", "size": [1, 1], "network": false},
          {"id": "lua", "name": "Lua", "description": "d", "category": "sky", "version": "1.0.1", "file": "lua.widget.vue", "icon": "moon", "size": [1, 1], "network": false, "changes": "Fase certa", "preview": "previews/lua.png"},
          {"id": "sol", "name": "Sol", "description": "d", "category": "sky", "version": "1.0", "file": "sol.widget.vue", "icon": "sun.max", "size": [2, 1], "network": false, "preview": "../sol.png"}
        ]}
        """
        let index = try GalleryIndex.decode(Data(json.utf8))
        XCTAssertEqual(index.widgets.map(\.id), ["rede", "lua", "sol"])
        XCTAssertEqual(index.widgets[0].name, "Rede")
        XCTAssertEqual(index.widgets[1].preview, "previews/lua.png")
        XCTAssertNil(index.widgets[2].preview, "prévia fora de previews/ é ignorada, o widget fica")
    }

    func testTranslatedUsesLocalizedTextAndFallsBackToPortuguese() throws {
        let json = """
        {"widgets": [
          {"id": "lua", "name": "Lua", "description": "Fase de hoje", "category": "sky", "version": "1.0", "file": "lua.widget.vue", "icon": "moon", "size": [1, 1], "network": false, "changes": "Fase certa",
           "localized": {"en": {"name": "Moon", "description": "Today's phase"}, "es": {"name": "Luna", "description": "Fase de hoy", "changes": "Fase correcta"}}},
          {"id": "sol", "name": "Sol", "description": "d", "category": "sky", "version": "1.0", "file": "sol.widget.vue", "icon": "sun.max", "size": [1, 1], "network": false,
           "localized": {"en": 42}}
        ]}
        """
        let index = try GalleryIndex.decode(Data(json.utf8))
        XCTAssertEqual(index.widgets.map(\.id), ["lua", "sol"], "tradução malformada não tira o widget da lista")
        let lua = index.widgets[0]

        let en = lua.translated(to: "en")
        XCTAssertEqual([en.name, en.description, en.changes], ["Moon", "Today's phase", "Fase certa"])
        let es = lua.translated(to: "es")
        XCTAssertEqual([es.name, es.description, es.changes], ["Luna", "Fase de hoy", "Fase correcta"])
        XCTAssertEqual(lua.translated(to: "pt"), lua)
        XCTAssertEqual(index.widgets[1].translated(to: "en").name, "Sol")
    }

    func testGroupsMatchTheMenu() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let widgets = try GalleryIndex.decode(Data(contentsOf: root.appendingPathComponent("gallery/index.json"))).widgets
        for widget in widgets { XCTAssertEqual(GalleryGroup.path(of: widget.group).last?.rawValue, widget.group, widget.id) }
        XCTAssertEqual(Set(widgets.flatMap { GalleryGroup.path(of: $0.group) }), Set(GalleryGroup.allCases), "categoria vazia no menu")

        XCTAssertTrue(GalleryGroup.computer.contains("computer.network"))
        XCTAssertFalse(GalleryGroup.computerSystem.contains("computer.network"))
        XCTAssertFalse(GalleryGroup.time.contains("timer"))
        XCTAssertEqual(GalleryGroup.path(of: "computer.nova"), [.computer], "subcategoria que esta versão não conhece")
        XCTAssertEqual(GalleryGroup.path(of: nil), [])
    }

    func testDecodeRejectsNonJSON() {
        XCTAssertThrowsError(try GalleryIndex.decode(Data("<html>404</html>".utf8)))
    }

    func testStatus() {
        let installed = GalleryInstall(id: "rede", version: "1.2", file: "rede.widget.vue", sha256: "aaa")
        XCTAssertEqual(GalleryPolicy.status(of: entry(), install: nil, currentHash: nil), .notInstalled)
        XCTAssertEqual(GalleryPolicy.status(of: entry(), install: installed, currentHash: nil), .notInstalled, "arquivo apagado")
        XCTAssertEqual(GalleryPolicy.status(of: entry(), install: installed, currentHash: "aaa"), .installed(edited: false))
        XCTAssertEqual(GalleryPolicy.status(of: entry(), install: installed, currentHash: "bbb"), .installed(edited: true))
        XCTAssertEqual(GalleryPolicy.status(of: entry(version: "1.3"), install: installed, currentHash: "aaa"), .updateAvailable(edited: false))
        XCTAssertEqual(GalleryPolicy.status(of: entry(version: "1.10"), install: installed, currentHash: "bbb"), .updateAvailable(edited: true))
        XCTAssertEqual(GalleryPolicy.status(of: entry(version: "1.1"), install: installed, currentHash: "aaa"), .installed(edited: false), "versão mais velha na galeria")
        var skipped = installed
        skipped.skippedVersion = "1.3"
        XCTAssertEqual(GalleryPolicy.status(of: entry(version: "1.3"), install: skipped, currentHash: "bbb"), .installed(edited: true))
        XCTAssertEqual(GalleryPolicy.status(of: entry(version: "1.4"), install: skipped, currentHash: "bbb"), .updateAvailable(edited: true), "só a versão dispensada some")
    }

    func testFilter() {
        let entries = [entry(), entry("lua", category: .sky, name: "Fase da lua", description: "A lua de hoje"),
                       entry("calendario", category: .time, name: "Calendário do mês", description: "O mês")]
        let none: (GalleryEntry) -> GalleryStatus = { $0.id == "lua" ? .installed(edited: false) : .notInstalled }
        XCTAssertEqual(GalleryPolicy.filter(entries, category: nil, installedOnly: false, query: "", status: none).count, 3)
        XCTAssertEqual(GalleryPolicy.filter(entries, category: .sky, installedOnly: false, query: "", status: none).map(\.id), ["lua"])
        XCTAssertEqual(GalleryPolicy.filter(entries, category: nil, installedOnly: true, query: "", status: none).map(\.id), ["lua"])
        XCTAssertEqual(GalleryPolicy.filter(entries, category: nil, installedOnly: false, query: "calendario MES", status: none).map(\.id), ["calendario"])
        XCTAssertEqual(GalleryPolicy.filter(entries, category: nil, installedOnly: false, query: "nada", status: none), [])
    }

    func testInstallsPersist() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "GalleryTests-\(UUID().uuidString)"))
        let installs = GalleryInstalls(defaults: defaults)
        XCTAssertTrue(installs.all.isEmpty)
        installs.save(GalleryInstall(id: "rede", version: "1.0", file: "rede.widget.vue", sha256: "a"))
        installs.save(GalleryInstall(id: "lua", version: "1.0", file: "lua.widget.vue", sha256: "b"))
        installs.save(GalleryInstall(id: "rede", version: "1.1", file: "rede.widget.vue", sha256: "c"))
        let again = GalleryInstalls(defaults: defaults)
        XCTAssertEqual(again.install(for: "rede")?.version, "1.1")
        XCTAssertEqual(again.install(forFile: "lua.widget.vue")?.id, "lua")
        again.remove("lua")
        XCTAssertEqual(GalleryInstalls(defaults: defaults).all.keys.sorted(), ["rede"])
    }

    func testSHA256() {
        XCTAssertEqual(GalleryPolicy.sha256(Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    // MARK: Baixar todos

    private func queue(_ ids: [String], installed: Set<String> = []) -> GalleryBulkInstall {
        GalleryBulkInstall(entries: ids.map { entry($0, name: $0) }) {
            installed.contains($0.id) ? .installed(edited: true) : .notInstalled
        }
    }

    func testBulkSkipsInstalledAndGoesOnAfterAFailure() {
        var bulk = queue(["a", "b", "c"], installed: ["b"])
        XCTAssertEqual(bulk.total, 2)
        XCTAssertEqual(bulk.next()?.id, "a")
        bulk.failed(entry("a", name: "a"))
        XCTAssertEqual(bulk.next()?.id, "c")
        bulk.succeeded()
        XCTAssertNil(bulk.next())
        XCTAssertEqual(bulk.failed, ["a"])
        XCTAssertEqual(bulk.installed, 1)
        XCTAssertEqual(bulk.processed, 2)
    }

    func testBulkStopsWhenCancelledOrOffline() {
        var cancelled = queue(["a", "b"])
        _ = cancelled.next()
        cancelled.cancel()
        cancelled.succeeded() // o que estava baixando termina
        XCTAssertNil(cancelled.next())
        XCTAssertEqual(cancelled.installed, 1)

        var offline = queue(["a", "b"])
        _ = offline.next()
        offline.stop(reason: "sem conexão")
        XCTAssertNil(offline.next())
        XCTAssertTrue(offline.isFinished)
    }

    func testBulkWithNothingMissingIsAlreadyFinished() {
        var bulk = queue(["a"], installed: ["a"])
        XCTAssertTrue(bulk.isFinished)
        XCTAssertNil(bulk.next())
    }
}
