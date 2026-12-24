import XCTest
@testable import DeskWebCore

/// Usa o compilador gerado por `npm --prefix web run build:compiler` e os modelos de `web/widget-templates`.
final class WidgetLibraryTests: XCTestCase {
    private static let web = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("web")
    private static let compilerScript = web.appendingPathComponent("dist-compiler/widget-compiler.js")
    private static let templates = web.appendingPathComponent("widget-templates")
    private static var sharedCompiler: WidgetCompiler?

    private var folder: URL!

    override func setUpWithError() throws {
        guard FileManager.default.fileExists(atPath: Self.compilerScript.path) else {
            throw XCTSkip("Rode `npm --prefix web run build:compiler` antes")
        }
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("deskweb-widgets-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        if let folder { try? FileManager.default.removeItem(at: folder) }
    }

    private func compiler() throws -> WidgetCompiler {
        if let shared = Self.sharedCompiler { return shared }
        let loaded = try WidgetCompiler(contentsOf: Self.compilerScript)
        Self.sharedCompiler = loaded
        return loaded
    }

    private func library(fileManager: FileManager = .default) -> WidgetLibrary {
        WidgetLibrary(folder: folder, templatesFolder: Self.templates, compilerScript: Self.compilerScript, fileManager: fileManager)
    }

    private func write(_ name: String, _ source: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try source.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: Compilador

    func testCompilesTemplateInJavaScriptCore() throws {
        let source = try String(contentsOf: Self.templates.appendingPathComponent("contador-de-dias.widget.vue"), encoding: .utf8)
        let widget = try compiler().compile(source, filename: "contador-de-dias.widget.vue").get()
        XCTAssertEqual(widget.manifest.name, "Contador de dias")
        XCTAssertEqual(widget.manifest.size.default, WidgetSize(w: 2, h: 1))
        XCTAssertEqual(widget.manifest.options.map(\.key), ["titulo", "data", "cor"])
        XCTAssertEqual(widget.manifest.defaults["data"], .string("2027-01-15"))
        XCTAssertFalse(widget.manifest.network)
        XCTAssertTrue(widget.code.hasSuffix("return __sfc__"))
        XCTAssertFalse(widget.css.isEmpty)
    }

    func testWidgetForWindowsOnlyShowsAWarning() throws {
        let source = { (platform: String) in "<widget>{\"name\": \"x\", \"platform\": \"\(platform)\"}</widget>\n<template><p>oi</p></template>" }
        _ = try write("so-windows.widget.vue", source("windows"))
        _ = try write("so-mac.widget.vue", source("mac"))
        let library = library()
        library.reload()
        XCTAssertNotNil(library.widget(id: "user:so-mac")?.compiled)
        XCTAssertNotNil(library.widget(id: "user:so-windows")?.error)
    }

    func testCompileErrorHasLine() throws {
        let source = "<widget>\n{ \"name\": \"X\" }\n</widget>\n<script setup>\nimport axios from 'axios'\n</script>\n<template><i/></template>"
        guard case .failure(let error) = try compiler().compile(source, filename: "x.widget.vue") else { return XCTFail("devia falhar") }
        XCTAssertEqual(error.line, 5)
        XCTAssertTrue(error.text.hasPrefix("Linha 5: "), error.text)
    }

    func testBadScriptFailsToLoad() {
        XCTAssertThrowsError(try WidgetCompiler(script: "this is not javascript"))
        XCTAssertThrowsError(try WidgetCompiler(script: "var x = 1"))
    }

    // MARK: Biblioteca

    func testReloadListsTemplatesAndUserFiles() throws {
        _ = try write("b-relogio.widget.vue", "<widget>{\"name\":\"Relógio mundial\"}</widget><template><i/></template>")
        _ = try write("a-quebrado.widget.vue", "<template><i/></template>")
        _ = try write("ignorado.vue", "<template><i/></template>")
        let lib = library()
        lib.reload()
        XCTAssertEqual(lib.templates.map(\.id), ["clima", "contador-de-dias", "em-branco", "metrica-do-mac"])
        XCTAssertTrue(lib.templates.allSatisfy { $0.manifest != nil })
        // Os modelos não aparecem na biblioteca: só os arquivos da pasta.
        XCTAssertEqual(lib.widgets.map(\.id), ["user:a-quebrado", "user:b-relogio"])
        XCTAssertEqual(lib.widgets[0].title, "a-quebrado")
        XCTAssertNotNil(lib.widgets[0].error)
        XCTAssertEqual(lib.widgets[1].title, "Relógio mundial")
    }

    func testReloadPicksUpEdits() throws {
        let url = try write("x.widget.vue", "<widget>{\"name\":\"Antes\"}</widget><template><i/></template>")
        let lib = library()
        lib.reload()
        XCTAssertEqual(lib.widget(id: "user:x")?.title, "Antes")
        try "<widget>{\"name\":\"Depois\"}</widget><template><b/></template>".write(to: url, atomically: true, encoding: .utf8)
        lib.reload()
        XCTAssertEqual(lib.widget(id: "user:x")?.title, "Depois")
    }

    func testCreateFromTemplateRenamesAndKeepsUniqueFiles() throws {
        let lib = library()
        lib.reload()
        let template = try XCTUnwrap(lib.templates.first { $0.id == "contador-de-dias" })
        XCTAssertEqual(lib.plannedFile(for: "Viagem para Lisboa!"), "viagem-para-lisboa.widget.vue")
        let first = try lib.create(name: "Viagem para \"Lisboa\"", from: template)
        let second = try lib.create(name: "Viagem para Lisboa", from: template)
        XCTAssertEqual(first.lastPathComponent, "viagem-para-lisboa.widget.vue")
        XCTAssertEqual(second.lastPathComponent, "viagem-para-lisboa-2.widget.vue")
        XCTAssertEqual(lib.widget(id: "user:viagem-para-lisboa")?.title, "Viagem para \"Lisboa\"")
        XCTAssertThrowsError(try lib.create(name: "  ", from: template))
    }

    func testImportCopiesWithoutOverwriting() throws {
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("Cotação Cripto.vue")
        try "<widget>{\"name\":\"Cotação\",\"network\":true}</widget><template><i/></template>".write(to: outside, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: outside) }
        let lib = library()
        let preview = try lib.inspect(outside).get()
        XCTAssertTrue(preview.manifest.network)
        XCTAssertEqual(lib.plannedImport(for: outside).lastPathComponent, "cotacao-cripto.widget.vue")
        try lib.importFile(outside)
        try lib.importFile(outside)
        XCTAssertEqual(lib.widgets.filter { $0.kind == .user }.map(\.fileName), ["cotacao-cripto-2.widget.vue", "cotacao-cripto.widget.vue"])
    }

    func testDeleteTrashesTheFile() throws {
        _ = try write("x.widget.vue", "<widget>{\"name\":\"X\"}</widget><template><i/></template>")
        let fileManager = NoTrashFileManager()
        let lib = library(fileManager: fileManager)
        lib.reload()
        try lib.delete(try XCTUnwrap(lib.widget(id: "user:x")))
        XCTAssertEqual(fileManager.trashed.map(\.lastPathComponent), ["x.widget.vue"])
        XCTAssertNil(lib.widget(id: "user:x"))
    }

    func testMissingCompilerMarksWidgetsWithError() throws {
        _ = try write("x.widget.vue", "<widget>{\"name\":\"X\"}</widget><template><i/></template>")
        let lib = WidgetLibrary(folder: folder, templatesFolder: nil, compilerScript: nil)
        lib.reload()
        XCTAssertEqual(lib.widgets.count, 1)
        XCTAssertEqual(lib.widgets[0].error?.message, "Compilador de widgets não encontrado no app")
    }

    func testSlugAndRename() {
        XCTAssertEqual(WidgetLibrary.slug("Ação & Reação: 2027"), "acao-reacao-2027")
        XCTAssertEqual(WidgetLibrary.slug("!!!"), "widget")
        XCTAssertEqual(WidgetLibrary.baseName(of: URL(fileURLWithPath: "/a/b.widget.vue")), "b")
        let source = "<template>\"name\": \"fora\"</template>\n<widget>\n{ \"name\": \"Velho \\\"x\\\"\", \"icon\": \"a\" }\n</widget>"
        XCTAssertEqual(WidgetLibrary.renamed(source, to: "Novo"),
                       "<template>\"name\": \"fora\"</template>\n<widget>\n{ \"name\": \"Novo\", \"icon\": \"a\" }\n</widget>")
    }
}

final class WidgetOptionTests: XCTestCase {
    private func spec(_ type: WidgetOptionType, _ value: WidgetOptionValue, choices: [String]? = nil, min: Double? = nil, max: Double? = nil) -> WidgetOptionSpec {
        WidgetOptionSpec(key: "k", type: type, label: "K", default: value,
                         choices: choices?.map { .init(value: $0, label: $0) }, min: min, max: max)
    }

    func testResolveKeepsValidValuesAndFallsBack() {
        XCTAssertEqual(spec(.toggle, .bool(false)).resolve(.bool(true)), .bool(true))
        XCTAssertEqual(spec(.toggle, .bool(false)).resolve(.string("sim")), .bool(false))
        XCTAssertEqual(spec(.number, .number(5), min: 0, max: 10).resolve(.number(50)), .number(10))
        XCTAssertEqual(spec(.choice, .string("a"), choices: ["a", "b"]).resolve(.string("b")), .string("b"))
        XCTAssertEqual(spec(.choice, .string("a"), choices: ["a", "b"]).resolve(.string("z")), .string("a"))
        XCTAssertEqual(spec(.text, .string("x")).resolve(nil), .string("x"))
    }

    func testOptionValueJSON() throws {
        let values: [String: WidgetOptionValue] = ["a": .bool(true), "b": .number(2.5), "c": .string("x")]
        let data = try JSONEncoder().encode(values)
        XCTAssertEqual(try JSONDecoder().decode([String: WidgetOptionValue].self, from: data), values)
    }

    func testPlacementOptionsAreOptional() throws {
        let old = #"{"id":"1","widget":"clock","x":0,"y":0,"w":2,"h":1}"#
        XCTAssertNil(try JSONDecoder().decode(WidgetPlacement.self, from: Data(old.utf8)).options)
        let withOptions = ##"{"id":"1","widget":"user:x","x":0,"y":0,"w":2,"h":1,"options":{"cor":"#fff","n":3}}"##
        let placement = try JSONDecoder().decode(WidgetPlacement.self, from: Data(withOptions.utf8))
        XCTAssertEqual(placement.options, ["cor": .string("#fff"), "n": .number(3)])
    }

    func testArrangeUsesFileWidgetSizes() {
        let grid = WidgetGrid(width: 1440, height: 900, iconColumns: 0)
        let spec = WidgetSpec(title: "X", symbol: "x", defaultSize: .init(w: 2, h: 1), minSize: .init(w: 2, h: 1), maxSize: .init(w: 3, h: 1))
        let items = [WidgetPlacement(id: "a", widget: "user:x", x: 0, y: 0, w: 6, h: 4),
                     WidgetPlacement(id: "b", widget: "user:sumiu", x: 0, y: 2, w: 5, h: 2)]
        let arranged = grid.arrange(items, specs: ["user:x": spec])
        XCTAssertEqual(arranged.map { [$0.w, $0.h] }, [[3, 1], [5, 2]])
    }
}

private final class NoTrashFileManager: FileManager {
    var trashed: [URL] = []

    override func trashItem(at url: URL, resultingItemURL outResultingURL: AutoreleasingUnsafeMutablePointer<NSURL?>?) throws {
        trashed.append(url)
        try removeItem(at: url)
    }
}
