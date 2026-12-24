@testable import DeskWebCore
import XCTest

/// O app e as páginas leem os mesmos exemplos (`contract/fixtures`): aqui o Swift, em `web/src/deskweb/contract.test.ts` o TypeScript.
final class ContractTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: root.appendingPathComponent("contract/fixtures/\(name).json"))
    }

    private func object(_ data: Data) throws -> NSDictionary {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    /// O que a página recebe, sem os ajustes que são só do app do Mac (vão junto, mas nenhuma página usa).
    private static let appOnlySettings = ["energy", "formats", "lockScreen"]

    private func pageObject(_ context: DeskContext) throws -> NSDictionary {
        var root = try XCTUnwrap(try object(Data(context.json().utf8)) as? [String: Any])
        var settings = try XCTUnwrap(root["settings"] as? [String: Any])
        for key in Self.appOnlySettings { settings[key] = nil }
        root["settings"] = settings
        return root as NSDictionary
    }

    /// Caminhos vazios em qualquer nível: campo novo no Swift tem de entrar no exemplo completo.
    private func missing(_ value: Any, _ path: String) -> [String] {
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional {
            guard let inner = mirror.children.first else { return [path] }
            return missing(inner.value, path)
        }
        return mirror.children.enumerated().flatMap { missing($1.value, "\(path).\($1.label ?? String($0))") }
    }

    func testFullContextSurvivesTheRoundTrip() throws {
        let data = try fixture("context-full")
        let context = try JSONDecoder().decode(DeskContext.self, from: data)
        XCTAssertEqual(try pageObject(context), try object(data))
        let empty = missing(context, "context").filter { path in
            !Self.appOnlySettings.contains { path.hasPrefix("context.settings.\($0)") }
        }
        XCTAssertEqual(empty, [])
    }

    func testMinimalContextSurvivesTheRoundTrip() throws {
        let data = try fixture("context-minimal")
        let context = try JSONDecoder().decode(DeskContext.self, from: data)
        XCTAssertEqual(try pageObject(context), try object(data))
    }

    func testFullSystemSurvivesTheRoundTrip() throws {
        let data = try fixture("system-full")
        let system = try JSONDecoder().decode(SystemSnapshot.self, from: data)
        XCTAssertEqual(try object(Data(system.json().utf8)), try object(data))
        XCTAssertEqual(missing(system, "system"), [])
    }

    // MARK: - Casos das regras escritas também em Rust (`core/`)

    private func cases(_ name: String) throws -> [[String: Any]] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("contract/cases/\(name).json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    }

    func testWeatherCasesSharedWithRust() throws {
        for item in try cases("open-meteo") {
            let name = item["name"] as? String ?? "?"
            let response = try JSONSerialization.data(withJSONObject: try XCTUnwrap(item["response"]))
            guard let expected = item["expected"] as? NSDictionary else {
                XCTAssertThrowsError(try OpenMeteo.parse(response), name)
                continue
            }
            XCTAssertEqual(try object(JSONEncoder().encode(OpenMeteo.parse(response))), expected, name)
        }
    }

    func testFormatCasesSharedWithRust() throws {
        AppLocalization.packs = [LanguagePack(code: "en", name: "English", region: "US"),
                                 LanguagePack(code: "es", name: "Español", region: "ES")]
        defer { AppLocalization.packs = [] }
        for item in try cases("format") {
            let name = item["name"] as? String ?? "?"
            let settings = try JSONDecoder().decode(
                FormatSettings.self, from: JSONSerialization.data(withJSONObject: try XCTUnwrap(item["settings"])))
            let system = try XCTUnwrap(item["system"] as? [String: Any])
            let resolved = settings.resolved(system: SystemFormat(
                languages: try XCTUnwrap(system["languages"] as? [String]),
                region: system["region"] as? String,
                uses24Hour: try XCTUnwrap(system["uses24Hour"] as? Bool)))
            XCTAssertEqual(try object(JSONEncoder().encode(resolved)), item["expected"] as? NSDictionary, name)
        }
    }
}
