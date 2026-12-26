import XCTest
@testable import DeskWebCore

final class MediaFilesTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("media-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("sub"), withIntermediateDirectories: true)
        for name in ["b 2.jpg", "b 10.jpg", "a.MP4", "nota.txt", ".oculto.png", "sub/c.png"] {
            try Data("x".utf8).write(to: folder.appendingPathComponent(name))
        }
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }

    func testExpandsFoldersInOrderWithoutRepeatingOrMissing() throws {
        let photo = folder.appendingPathComponent("b 2.jpg").path
        let names = MediaFiles.expand([photo, folder.path, "/nao/existe.jpg", folder.appendingPathComponent("nota.txt").path])
            .map { ($0 as NSString).lastPathComponent }
        XCTAssertEqual(names, ["b 2.jpg", "a.MP4", "b 10.jpg"])

        try Data("x".utf8).write(to: folder.appendingPathComponent("z.png"))
        XCTAssertEqual(MediaFiles.expand([folder.path]).count, 4) // a leitura guardada vê o arquivo novo
    }

    func testServesOnlyWhatWasChosen() throws {
        let inside = folder.path + "/férias #1?.jpg"
        let url = try XCTUnwrap(URL(string: MediaFiles.url(for: inside)))
        XCTAssertEqual(MediaFiles.path(for: url, in: [folder.path]), inside)
        XCTAssertEqual(MediaFiles.path(for: url, in: [inside]), inside)
        XCTAssertNil(MediaFiles.path(for: url, in: []))
        for path in ["/nota.txt", "/sub/c.png", "/sub/../../x.jpg", "/%2e%2e/x.jpg"] {
            let url = try XCTUnwrap(URL(string: "deskweb-media://local\(folder.path)\(path)"))
            XCTAssertNil(MediaFiles.path(for: url, in: [folder.path]), path)
        }
        XCTAssertNil(MediaFiles.path(for: URL(fileURLWithPath: inside), in: [inside]))
    }

    func testRanges() {
        XCTAssertEqual(MediaFiles.range("bytes=0-1", size: 10), 0...1)
        XCTAssertEqual(MediaFiles.range("bytes=4-", size: 10), 4...9)
        XCTAssertEqual(MediaFiles.range("bytes=2-99", size: 10), 2...9)
        XCTAssertEqual(MediaFiles.range("bytes=-3", size: 10), 7...9)
        for bad in ["bytes=10-", "bytes=5-2", "bytes=-0", "bytes=a-b", "bytes=0-1,4-5", "0-1", "bytes=-"] {
            XCTAssertNil(MediaFiles.range(bad, size: 10), bad)
        }
        XCTAssertNil(MediaFiles.range("bytes=0-", size: 0))
    }

    func testPageGetsAddressesAndSettingsKeepPaths() throws {
        let json = #"{"name":"Fotos","options":{"arquivos":{"type":"media","label":"Fotos","default":[]}}}"#
        let manifest = try JSONDecoder().decode(WallpaperManifest.self, from: Data(json.utf8))
        let chosen: [String: WallpaperOptionValue] = ["arquivos": .list([folder.path])]
        XCTAssertEqual(manifest.resolve(chosen)["arquivos"], .list([folder.path]))
        XCTAssertEqual(manifest.mediaSources(in: chosen), [folder.path])
        XCTAssertEqual(manifest.resolveForPage(chosen)["arquivos"]?.list?.count, 3)
        XCTAssertTrue(try XCTUnwrap(manifest.resolveForPage(chosen)["arquivos"]?.list?.first).hasPrefix("deskweb-media://local/"))
    }
}
