import XCTest
@testable import DeskWebCore

final class NowPlayingTests: XCTestCase {
    private let song = #"{"type":"state","bundleId":"com.sertacozercan.Kaset","appName":"Kaset","playing":true,"title":"Joseph","artist":"Falling In Reverse","album":"Joseph","duration":249.37,"elapsed":120.5,"rate":1,"timestamp":1797602885.89,"itemId":"15715542","artworkKey":"15715542:1187190","artwork":"QUJD","artworkWidth":320,"artworkHeight":320}"#

    func testReadsASong() throws {
        var reader = NowPlayingReader()
        guard case .state(let state)? = reader.read(song), let np = state else { return XCTFail("sem estado") }
        XCTAssertEqual(np.app, NowPlaying.App(name: "Kaset", bundleId: "com.sertacozercan.Kaset"))
        XCTAssertEqual(np.title, "Joseph")
        XCTAssertEqual(np.artist, "Falling In Reverse")
        XCTAssertEqual(np.kind, .music)
        XCTAssertTrue(np.playing)
        XCTAssertEqual(np.duration, 249.37)
        XCTAssertEqual(np.elapsed, 120.5)
        XCTAssertEqual(np.elapsedAt ?? 0, 1797602885890, accuracy: 0.5)
        XCTAssertEqual(np.artwork, "data:image/jpeg;base64,QUJD")
    }

    func testKeepsTheArtworkWhenTheSameItemComesWithoutIt() throws {
        var reader = NowPlayingReader()
        _ = reader.read(song)
        // Mesma capa (só a chave) e, depois, aviso sem capa nenhuma do mesmo item.
        let sameKey = #"{"type":"state","appName":"Kaset","title":"Joseph","itemId":"15715542","artworkKey":"15715542:1187190","playing":false}"#
        let noArtwork = #"{"type":"state","appName":"Kaset","title":"Joseph","itemId":"15715542","playing":true}"#
        guard case .state(let a)? = reader.read(sameKey), case .state(let b)? = reader.read(noArtwork) else { return XCTFail() }
        XCTAssertEqual(a?.artwork, "data:image/jpeg;base64,QUJD")
        XCTAssertEqual(b?.artwork, "data:image/jpeg;base64,QUJD")
        // Outro item sem capa: não herda a do anterior.
        guard case .state(let c)? = reader.read(#"{"type":"state","appName":"Kaset","title":"Outra","itemId":"99","playing":true}"#) else { return XCTFail() }
        XCTAssertNil(c?.artwork)
    }

    func testVideoByAppOrArtworkShape() {
        XCTAssertEqual(NowPlaying.kind(bundleId: "com.google.Chrome", artworkWidth: 256, artworkHeight: 256), .video)
        XCTAssertEqual(NowPlaying.kind(bundleId: "com.spotify.client", artworkWidth: 150, artworkHeight: 83), .video)
        XCTAssertEqual(NowPlaying.kind(bundleId: "com.apple.Music", artworkWidth: 320, artworkHeight: 320), .music)
        XCTAssertEqual(NowPlaying.kind(bundleId: nil, artworkWidth: nil, artworkHeight: nil), .music)
    }

    func testEmptyAndTransitionStatesMeanNothingPlaying() {
        var reader = NowPlayingReader()
        XCTAssertEqual(reader.read(#"{"type":"state","empty":true}"#), .state(nil))
        XCTAssertEqual(reader.read(#"{"type":"state","playing":true,"title":"","appName":null}"#), .state(nil))
        XCTAssertEqual(reader.read(#"{"type":"ready"}"#), .ready)
        XCTAssertEqual(reader.read(#"{"type":"command","command":"pause","ok":true}"#), .command(name: "pause", ok: true))
        XCTAssertNil(reader.read("não é json"))
    }

    func testPositionMovesOnlyWhilePlaying() {
        let at = Date(timeIntervalSince1970: 1000)
        var np = NowPlaying(playing: true, rate: 1, duration: 100, elapsed: 10, elapsedAt: 1000 * 1000)
        XCTAssertEqual(np.position(at: at.addingTimeInterval(5)) ?? 0, 15, accuracy: 0.001)
        XCTAssertEqual(np.position(at: at.addingTimeInterval(500)), 100) // não passa da duração
        np.playing = false
        XCTAssertEqual(np.position(at: at.addingTimeInterval(5)), 10)
    }

    func testCommandsFromThePage() {
        XCTAssertEqual(NowPlayingCommand(action: "toggle"), .toggle)
        XCTAssertEqual(NowPlayingCommand(action: "seek", position: 61.5)?.line, "seek 61.500")
        XCTAssertNil(NowPlayingCommand(action: "seek", position: -1))
        XCTAssertNil(NowPlayingCommand(action: "seek"))
        XCTAssertNil(NowPlayingCommand(action: "volume"))
        XCTAssertEqual(PageMessage.parse(["type": "media", "action": "next"]), .media(.next))
        XCTAssertEqual(PageMessage.parse(["type": "media", "action": "seek", "position": 30]), .media(.seek(30)))
        XCTAssertNil(PageMessage.parse(["type": "media", "action": "seek"]))
    }

    func testContextSendsNowPlayingOrNull() throws {
        var context = DeskContext(screen: .init(id: "A", name: "Tela", index: 1), space: nil, interactive: false)
        XCTAssertTrue(context.json().contains("\"nowPlaying\":null"))
        context.nowPlaying = NowPlaying(title: "Joseph", playing: true, rate: 1)
        let decoded = try JSONDecoder().decode(DeskContext.self, from: Data(context.json().utf8))
        XCTAssertEqual(decoded.nowPlaying?.title, "Joseph")
    }

    func testOldSettingsKeepNowPlayingOff() throws {
        let old = try JSONDecoder().decode(SystemSettings.self, from: Data(#"{"interval":2,"calendar":true}"#.utf8))
        XCTAssertFalse(old.nowPlaying)
        var on = SystemSettings()
        on.nowPlaying = true
        let back = try JSONDecoder().decode(SystemSettings.self, from: JSONEncoder().encode(on))
        XCTAssertTrue(back.nowPlaying)
    }
}
