import XCTest
@testable import DeskWebCore

final class DeskShortcutTests: XCTestCase {
    func testKindFromPath() {
        XCTAssertEqual(DeskShortcut.kind(path: "/Applications/Safari.app", isDirectory: true), .app)
        XCTAssertEqual(DeskShortcut.kind(path: "/Users/x/Projetos", isDirectory: true), .folder)
        XCTAssertEqual(DeskShortcut.kind(path: "/Users/x/nota.txt", isDirectory: false), .file)
    }

    func testPlacementKeepsThePathAndIsRecognized() {
        let item = DeskShortcut.placement(path: "/Applications/Safari.app", kind: .app, x: 2, y: 3)
        XCTAssertEqual(item.widget, "deskweb.app")
        XCTAssertEqual(DeskShortcut.kind(of: item.widget), .app)
        XCTAssertEqual(DeskShortcut.path(of: item), "/Applications/Safari.app")
        XCTAssertEqual(DeskShortcut.name(path: "/Applications/Safari.app"), "Safari")
        XCTAssertEqual(DeskShortcut.name(path: "/Users/x/Projetos"), "Projetos")
        XCTAssertNil(DeskShortcut.path(of: WidgetPlacement(widget: "clock", x: 0, y: 0, w: 1, h: 1)))
        XCTAssertFalse(DeskShortcut.isShortcut("clock"))
    }

    func testShortcutsSurviveArrangeWithTheirSpec() {
        let grid = WidgetGrid(width: 1440, height: 900, rows: 6, iconColumns: 0)
        var big = DeskShortcut.placement(path: "/tmp", kind: .folder, x: 0, y: 0)
        big.w = 4
        big.h = 4
        let arranged = grid.arrange([big], specs: [DeskShortcut.Kind.folder.widget: DeskShortcut.spec])
        XCTAssertEqual(arranged.first?.w, 2) // máximo 2 × 2
        XCTAssertEqual(arranged.first?.h, 2)
    }

    func testExternalLinksOnlyWithKnownSchemes() {
        XCTAssertNotNil(ExternalLink.url("https://github.com/x/y/pull/1"))
        XCTAssertNotNil(ExternalLink.url("mailto:a@b.c"))
        XCTAssertNotNil(ExternalLink.url("x-apple.systempreferences:com.apple.Network-Settings.extension"))
        XCTAssertNil(ExternalLink.url("javascript:alert(1)"))
        XCTAssertNil(ExternalLink.url("file:///etc/passwd"))
        XCTAssertNil(ExternalLink.url("sem esquema"))
        XCTAssertEqual(ExternalLink.bundleID("com.apple.ActivityMonitor"), "com.apple.ActivityMonitor")
        XCTAssertNil(ExternalLink.bundleID("../../bin/sh"))
        XCTAssertNil(ExternalLink.bundleID("semponto"))
    }

    func testPageMessagesForLinksAppsAndShortcuts() {
        XCTAssertEqual(PageMessage.parse(["type": "open", "url": "https://example.com"]), .open(URL(string: "https://example.com")!))
        XCTAssertNil(PageMessage.parse(["type": "open", "url": "javascript:void(0)"]))
        XCTAssertEqual(PageMessage.parse(["type": "openApp", "id": "com.apple.Terminal"]), .openApp("com.apple.Terminal"))
        XCTAssertNil(PageMessage.parse(["type": "openApp", "id": "x"]))
        XCTAssertEqual(PageMessage.parse(["type": "openShortcut", "id": "abc"]), .openShortcut("abc"))
    }
}
