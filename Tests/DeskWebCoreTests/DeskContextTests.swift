import XCTest
@testable import DeskWebCore

final class DeskContextTests: XCTestCase {
    private let context = DeskContext(
        screen: .init(id: "UUID-1", name: "DELL P2419H", index: 2),
        space: .init(index: 3, id: 42, count: 6, fullscreen: false),
        interactive: false,
        settings: PageSettings(opacity: 0.85, clock: true, seconds: true, date: false, context: true)
    )

    private func query(_ url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })
    }

    func testAddsParams() {
        let q = query(context.applying(to: URL(string: "https://site.com/painel")!))
        XCTAssertEqual(q["deskweb_screen"], "UUID-1")
        XCTAssertEqual(q["deskweb_screen_name"], "DELL P2419H")
        XCTAssertEqual(q["deskweb_screen_index"], "2")
        XCTAssertEqual(q["deskweb_space"], "3")
        XCTAssertEqual(q["deskweb_space_id"], "42")
        XCTAssertEqual(q["deskweb_space_count"], "6")
        XCTAssertEqual(q["deskweb_opacity"], "0.85")
        XCTAssertEqual(q["deskweb_clock"], "1")
        XCTAssertEqual(q["deskweb_seconds"], "1")
        XCTAssertEqual(q["deskweb_date"], "0")
        XCTAssertEqual(q["deskweb_context"], "1")
    }

    func testKeepsQueryAndFragmentAndReplacesOldParams() {
        let url = context.applying(to: URL(string: "http://localhost:5173/?tema=escuro&deskweb_space=9#topo")!)
        let q = query(url)
        XCTAssertEqual(q["tema"], "escuro")
        XCTAssertEqual(q["deskweb_space"], "3")
        XCTAssertEqual(url.fragment, "topo")
        XCTAssertEqual(url.absoluteString.components(separatedBy: "deskweb_space=").count, 2) // só uma ocorrência
    }

    func testNoSpaceOmitsSpaceParams() {
        var c = context
        c.space = nil
        let q = query(c.applying(to: URL(string: "https://site.com")!))
        XCTAssertNil(q["deskweb_space"])
        XCTAssertNil(q["deskweb_space_id"])
        XCTAssertNil(q["deskweb_space_count"])
        XCTAssertEqual(q["deskweb_opacity"], "0.85") // ajustes vão sempre
        XCTAssertEqual(q["deskweb_screen"], "UUID-1")
    }

    func testFileURL() {
        let url = context.applying(to: URL(fileURLWithPath: "/tmp/a.html"))
        XCTAssertTrue(url.isFileURL)
        XCTAssertEqual(url.path, "/tmp/a.html")
        XCTAssertEqual(query(url)["deskweb_screen_index"], "2")
    }

    func testJSON() throws {
        let decoded = try JSONDecoder().decode(DeskContext.self, from: Data(context.json().utf8))
        XCTAssertEqual(decoded, context)
    }
}

final class SpaceResolverTests: XCTestCase {
    private func display(_ id: String, current: Int, spaces: [(Int, Int)]) -> [String: Any] {
        let type = spaces.first { $0.0 == current }?.1 ?? 0
        return [
            "Display Identifier": id,
            "Current Space": ["ManagedSpaceID": NSNumber(value: current), "type": NSNumber(value: type)],
            "Spaces": spaces.map { ["ManagedSpaceID": NSNumber(value: $0.0), "type": NSNumber(value: $0.1)] },
        ]
    }

    func testFindsDesktopIndexPerDisplay() {
        let displays = [
            display("AAAA", current: 5, spaces: [(1, 0), (5, 0)]),
            display("BBBB", current: 9, spaces: [(7, 0), (8, 4), (9, 0)]), // 8 = app em tela cheia
        ]
        XCTAssertEqual(SpaceResolver.current(in: displays, displayUUID: "aaaa"), .init(index: 2, id: 5, count: 2, fullscreen: false))
        XCTAssertEqual(SpaceResolver.current(in: displays, displayUUID: "BBBB"), .init(index: 2, id: 9, count: 2, fullscreen: false))
    }

    func testFullscreenHasNoIndex() {
        let displays = [display("AAAA", current: 8, spaces: [(1, 0), (8, 4)])]
        XCTAssertEqual(SpaceResolver.current(in: displays, displayUUID: "AAAA"), .init(index: nil, id: 8, count: 1, fullscreen: true))
    }

    func testSharedSpacesUseSingleEntry() {
        let displays = [display("Main", current: 3, spaces: [(1, 0), (2, 0), (3, 0)])]
        XCTAssertEqual(SpaceResolver.current(in: displays, displayUUID: "QUALQUER")?.index, 3)
    }

    func testDesktopsSkipFullscreenApps() {
        var entry = display("AAAA", current: 1, spaces: [(1, 0), (8, 4), (5, 0)])
        entry["Spaces"] = (entry["Spaces"] as? [[String: Any]])?.map { $0.merging(["uuid": "u\($0["ManagedSpaceID"]!)"]) { $1 } }
        XCTAssertEqual(SpaceResolver.desktops(in: [entry], displayUUID: "AAAA"),
                       [.init(index: 1, uuid: "u1", id: 1), .init(index: 2, uuid: "u5", id: 5)])
    }

    func testUnknownDisplayOrEmpty() {
        XCTAssertNil(SpaceResolver.current(in: [], displayUUID: "A"))
        let two = [display("A", current: 1, spaces: [(1, 0)]), display("B", current: 2, spaces: [(2, 0)])]
        XCTAssertNil(SpaceResolver.current(in: two, displayUUID: "C"))
    }
}
