@testable import DeskWebCore
import XCTest

final class UpdatePackageTests: XCTestCase {
    /// O mesmo exemplo que o núcleo do Windows confere (core/src/updates.rs).
    func testOnlyTheSignedFileWithTheSignedNamePasses() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let example = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: root.appendingPathComponent("contract/fixtures/update-signature.json")))
        let file = example["file"]!, data = Data(example["data"]!.utf8), signature = example["signature"]!, key = example["key"]!
        func passes(_ file: String, _ data: Data, _ signature: String, _ key: String) -> Bool {
            (try? UpdatePackage.verify(file: file, data: data, signature: signature, key: key)) != nil
        }
        XCTAssertTrue(passes(file, data, signature + "\n", key))
        XCTAssertFalse(passes("DeskWeb-10.0.0-setup.exe", data, signature, key), "versão antiga renomeada")
        XCTAssertFalse(passes(file, data + [0], signature, key))
        XCTAssertFalse(passes(file, data, "", key))
        XCTAssertFalse(passes(file, data, "Not Found", key))
        XCTAssertFalse(passes(file, data, signature, ""))
        XCTAssertFalse(passes(file, data, signature, Data(repeating: 7, count: 32).base64EncodedString()))
    }

    func testReplacesTheAppAndKeepsTheOldOneWhenTheDiskImageIsBad() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: folder) }
        let target = folder.appendingPathComponent("Aplicativos/DeskWeb.app"), source = folder.appendingPathComponent("dmg/DeskWeb.app")
        for (app, text) in [(target, "antigo"), (source, "novo")] {
            try files.createDirectory(at: app, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: app.appendingPathComponent("versao"))
        }
        func installed() throws -> String { try String(contentsOf: target.appendingPathComponent("versao"), encoding: .utf8) }

        let bad = folder.appendingPathComponent("ruim.dmg")
        try Data("x".utf8).write(to: bad)
        XCTAssertThrowsError(try UpdatePackage.install(dmg: bad, over: target))
        XCTAssertEqual(try installed(), "antigo")

        let dmg = folder.appendingPathComponent("bom.dmg"), create = Process()
        create.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        create.arguments = ["create", "-quiet", "-srcfolder", source.deletingLastPathComponent().path, dmg.path]
        try create.run()
        create.waitUntilExit()
        try UpdatePackage.install(dmg: dmg, over: target)
        XCTAssertEqual(try installed(), "novo")
        XCTAssertEqual(try files.contentsOfDirectory(atPath: target.deletingLastPathComponent().path), ["DeskWeb.app"], "sem sobras")
    }
}
