import DeskWebCore
import Foundation
import XCTest

final class LockScreenTests: XCTestCase {
    private func tempFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("deskweb-lock-\(UUID().uuidString)")
    }

    func testSettingsDefaultsAndDecodeFallbacks() throws {
        let base = LockScreenSettings()
        XCTAssertFalse(base.enabled)
        XCTAssertEqual(base.interval, .five)
        XCTAssertTrue(base.refreshOnLock)

        let decoded = try JSONDecoder().decode(LockScreenSettings.self, from: Data(#"{"enabled":true,"interval":7}"#.utf8))
        XCTAssertTrue(decoded.enabled)
        XCTAssertEqual(decoded.interval, .five, "intervalo fora da lista volta ao padrão")
        XCTAssertEqual(LockScreenInterval.allCases.map(\.rawValue), [2, 5, 10, 15])
        XCTAssertEqual(LockScreenInterval.ten.seconds, 600)

        let page = try JSONDecoder().decode(PageSettings.self, from: Data(#"{"lockScreen":{"enabled":true,"interval":15}}"#.utf8))
        XCTAssertEqual(page.lockScreen, LockScreenSettings(enabled: true, interval: .fifteen))
        XCTAssertEqual(try JSONDecoder().decode(PageSettings.self, from: Data("{}".utf8)).lockScreen, LockScreenSettings())
    }

    func testPolicy() {
        let on = LockScreenSettings(enabled: true)
        let idle = LockScreenConditions()
        XCTAssertFalse(LockScreenPolicy.shouldRefresh(.changed, settings: LockScreenSettings(), conditions: idle))
        XCTAssertTrue(LockScreenPolicy.shouldRefresh(.timer, settings: on, conditions: idle))
        XCTAssertFalse(LockScreenPolicy.shouldRefresh(.timer, settings: on, conditions: LockScreenConditions(locked: true)))
        XCTAssertFalse(LockScreenPolicy.shouldRefresh(.timer, settings: on, conditions: LockScreenConditions(displaysAsleep: true)))
        XCTAssertFalse(LockScreenPolicy.shouldRefresh(.timer, settings: on, conditions: LockScreenConditions(saving: true)))
        XCTAssertTrue(LockScreenPolicy.shouldRefresh(.locking, settings: on, conditions: LockScreenConditions(locked: true, saving: true)))
        XCTAssertFalse(LockScreenPolicy.shouldRefresh(.locking, settings: LockScreenSettings(enabled: true, refreshOnLock: false), conditions: idle))
        XCTAssertTrue(LockScreenPolicy.shouldRefresh(.changed, settings: on, conditions: LockScreenConditions(saving: true)))
    }

    func testThumbnailComparison() {
        let a = LockScreenThumbnail(pixels: [UInt8](repeating: 100, count: 40))
        var b = a
        b.pixels[0] = 140 // um pixel muito diferente, média ~1
        XCTAssertTrue(a.nearlyEquals(b))
        let c = LockScreenThumbnail(pixels: [UInt8](repeating: 104, count: 40))
        XCTAssertFalse(a.nearlyEquals(c))
        XCTAssertFalse(a.nearlyEquals(LockScreenThumbnail(pixels: [])))
    }

    func testStoreKeepsOnePhotoPerScreenAndCleans() throws {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = LockScreenImageStore(folder: folder)
        let first = try store.write(Data("1".utf8), screen: "A", date: Date(timeIntervalSince1970: 1))
        let second = try store.write(Data("2".utf8), screen: "A", date: Date(timeIntervalSince1970: 2))
        let other = try store.write(Data("3".utf8), screen: "A--B", date: Date(timeIntervalSince1970: 3))
        XCTAssertNotEqual(first, second)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path), "a foto anterior da tela some")
        XCTAssertEqual(store.current(screen: "A")?.lastPathComponent, second.lastPathComponent)
        XCTAssertEqual(store.current(screen: "A--B")?.lastPathComponent, other.lastPathComponent, "telas com nome parecido não se misturam")
        XCTAssertTrue(store.isOurs(second))

        store.clean(keeping: ["A"])
        XCTAssertNil(store.current(screen: "A--B"))
        XCTAssertEqual(store.current(screen: "A")?.lastPathComponent, second.lastPathComponent)
        store.removeAll()
        XCTAssertNil(store.current(screen: "A"))
    }

    func testStoreRemembersOnlyTheFirstForeignOriginal() {
        let folder = tempFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = LockScreenImageStore(folder: folder)
        let mine = URL(fileURLWithPath: "/Library/Desktop Pictures/Sonoma.heic")
        store.rememberOriginal(folder.appendingPathComponent("A--1.jpg"), screen: "A")
        XCTAssertNil(store.originals()["A"], "foto nossa não é o original")
        store.rememberOriginal(mine, screen: "A")
        store.rememberOriginal(URL(fileURLWithPath: "/tmp/outra.png"), screen: "A")
        XCTAssertEqual(store.originals()["A"], mine)
        store.forgetOriginals()
        XCTAssertTrue(store.originals().isEmpty)
    }

    func testManifestLockScreenOverridesOnlyDeclaredOptions() throws {
        let json = """
        {"name":"Céu","options":{"clock":{"type":"toggle","label":"Relógio","default":true},
          "info":{"type":"toggle","label":"Faixa","default":true}},
         "lockScreen":{"options":{"clock":false,"inexistente":true}}}
        """
        let manifest = try JSONDecoder().decode(WallpaperManifest.self, from: Data(json.utf8))
        XCTAssertNotNil(manifest.lockScreen)
        let resolved = manifest.resolveForLockScreen(["info": .bool(false)])
        XCTAssertEqual(resolved["clock"], .bool(false))
        XCTAssertEqual(resolved["info"], .bool(false))
        XCTAssertNil(resolved["inexistente"])

        let plain = try JSONDecoder().decode(WallpaperManifest.self, from: Data(#"{"name":"Relógio"}"#.utf8))
        XCTAssertNil(plain.lockScreen)
    }

    func testGalleryEntryDecodesLockScreenFlag() throws {
        let json = #"{"id":"a","name":"A","category":"sky","version":"1.0","file":"a.wallpaper.vue","lockScreen":true}"#
        XCTAssertTrue(try JSONDecoder().decode(WallpaperGalleryEntry.self, from: Data(json.utf8)).lockScreen)
        let old = #"{"id":"a","name":"A","category":"sky","version":"1.0","file":"a.wallpaper.vue"}"#
        XCTAssertFalse(try JSONDecoder().decode(WallpaperGalleryEntry.self, from: Data(old.utf8)).lockScreen)
    }
}
