import XCTest
@testable import DeskWebCore

final class BackupTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func sample() -> Backup {
        let widget = WidgetPlacement(id: "w1", widget: "user:relogio", x: 1, y: 2, w: 3, h: 2)
        var layer = ScreenWidgets()
        layer.widgets = [widget]
        let profiles = BackupProfiles(profiles: [Profile(id: Profile.defaultID, name: "Padrão"),
                                                 Profile(id: "casa", name: "Casa", urls: ["A": "https://a.test"], widgets: ["A": layer])],
                                      active: "casa", schedule: ProfileSchedule(), screens: [BackupScreen(id: "A", name: "Interna")])
        let settings = BackupSettings(metrics: SystemSettings(), formats: FormatSettings(), energy: EnergySettings(),
                                      agents: AgentSettings(enabled: true, token: "dw_segredo"), followsLocation: true,
                                      checksUpdates: false, updatesWallpapers: true)
        return Backup(appVersion: "0.32.2", createdAt: Date(timeIntervalSince1970: 1_800_000_000), profiles: profiles,
                      wallpapers: BackupFiles(files: ["céu.wallpaper.vue": Data("<wallpaper/>".utf8)]),
                      widgets: BackupFiles(files: ["relogio.widget.vue": Data("<widget/>".utf8)]),
                      records: ["deskweb.registros.agua": #"{"2026-12-28":[[1,200]]}"#], settings: settings,
                      accounts: [Account(id: "1", service: .github, name: "Teste", url: "https://github.com", key: "chave-ficticia")])
    }

    private func encrypted(_ password: String = "senha comprida") throws -> Data {
        try BackupFile.encode(sample(), password: password, iterations: 1000)
    }

    /// O mesmo arquivo nos dois sistemas: o do Windows vem de core/src/backup.rs, e o do Mac é aberto por ele.
    func testOpensTheFileMadeOnWindows() throws {
        let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../contract/fixtures")
        if ProcessInfo.processInfo.environment["DESKWEB_REFAZER_EXEMPLOS"] != nil {
            try encrypted().write(to: fixtures.appendingPathComponent("mac.deskwebbackup"))
        }
        let data = try Data(contentsOf: fixtures.appendingPathComponent("windows.deskwebbackup"))
        let backup = try BackupFile.decode(data, password: "senha comprida")
        XCTAssertEqual(backup.sections, BackupSection.allCases)
        XCTAssertEqual(backup.profiles?.active, "casa")
        XCTAssertEqual(backup.profiles?.profiles[1].urls["A"], "https://a.test")
        XCTAssertEqual(backup.settings?.agents.token, "")
        XCTAssertEqual(backup.accounts?.first?.key, "chave-ficticia")
        XCTAssertEqual(backup.records?["deskweb.registros.agua"], #"{"2026-12-28":[[1,200]]}"#)
    }

    /// O arquivo só pede um app mais novo quando leva registros, e nada fora do prefixo deles entra na página.
    func testRecordsRaiseTheFormatAndStayUnderTheirPrefix() throws {
        func format(_ backup: Backup) throws -> Int? {
            let zip = try ZipArchive.read(BackupFile.encode(backup, password: nil, allowsPlainAccounts: true))
            let manifest = try XCTUnwrap(zip.first { $0.name == "backup.json" }).data
            return (try JSONSerialization.jsonObject(with: manifest) as? [String: Any])?["format"] as? Int
        }
        XCTAssertEqual(try format(sample()), 2)
        XCTAssertEqual(try format(sample().keeping([.widgets])), 1)
        let evil = Backup(appVersion: "1", records: ["deskweb.kanban.me": "x"])
        XCTAssertThrowsError(try BackupFile.decode(BackupFile.encode(evil, password: nil)))
    }

    // MARK: ZIP

    func testZipRoundTripAndCRC() throws {
        XCTAssertEqual(ZipArchive.crc32(Data("123456789".utf8)), 0xCBF4_3926)
        let entries = [ZipArchive.Entry(name: "ação/a.txt", data: Data("oi".utf8)), .init(name: "vazio", data: Data())]
        XCTAssertEqual(try ZipArchive.read(ZipArchive.write(entries)), entries)
        XCTAssertEqual(try ZipArchive.read(ZipArchive.write([])), [])
    }

    func testZipOpensWithSystemUnzip() throws {
        let file = folder.appendingPathComponent("a.zip")
        try ZipArchive.write([.init(name: "pasta/a.txt", data: Data("oi".utf8))]).write(to: file)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-tqq", file.path]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }

    func testDamagedZipNeverCrashes() throws {
        let good = try ZipArchive.write([.init(name: "a", data: Data("conteudo".utf8))])
        for length in 0..<good.count { XCTAssertThrowsError(try ZipArchive.read(good.prefix(length))) }
        for index in good.indices {
            var bad = good
            bad[index] ^= 0xFF
            _ = try? ZipArchive.read(bad) // pode dar erro, não pode derrubar o app
        }
    }

    // MARK: Arquivo

    func testEncryptedRoundTrip() throws {
        let data = try encrypted()
        XCTAssertTrue(BackupFile.isEncrypted(data))
        XCTAssertNil(data.range(of: Data("chave-ficticia".utf8)))
        XCTAssertEqual(try BackupFile.decode(data, password: "senha comprida"), sample())
    }

    func testPasswordErrors() throws {
        let data = try encrypted()
        XCTAssertThrowsError(try BackupFile.decode(data)) { XCTAssertEqual($0 as? BackupError, .passwordRequired) }
        XCTAssertThrowsError(try BackupFile.decode(data, password: "outra")) { XCTAssertEqual($0 as? BackupError, .wrongPassword) }
        var tampered = data
        tampered[tampered.count - 20] ^= 1
        XCTAssertThrowsError(try BackupFile.decode(tampered, password: "senha comprida"))
    }

    func testSamePasswordInAnotherUnicodeForm() throws {
        let data = try encrypted("caf\u{E9} forte")
        XCTAssertNoThrow(try BackupFile.decode(data, password: "cafe\u{301} forte"))
    }

    func testAccountsNeverLeaveWithoutPassword() throws {
        XCTAssertThrowsError(try BackupFile.encode(sample(), password: nil)) { XCTAssertEqual($0 as? BackupError, .accountsNeedPassword) }
        XCTAssertThrowsError(try BackupFile.encode(sample(), password: "")) { XCTAssertEqual($0 as? BackupError, .accountsNeedPassword) }
        XCTAssertEqual(try BackupFile.decode(BackupFile.encode(sample(), password: nil, allowsPlainAccounts: true)), sample())
    }

    func testPartialBackupAndAgentToken() throws {
        let part = sample().keeping([.widgets, .settings])
        XCTAssertEqual(part.sections, [.widgets, .settings])
        let data = try BackupFile.encode(part, password: nil)
        XCTAssertNil(data.range(of: Data("dw_segredo".utf8)))
        XCTAssertEqual(try BackupFile.decode(data), part)
    }

    func testSaveChecksTheFile() throws {
        let url = folder.appendingPathComponent("a.deskwebbackup")
        try BackupFile.save(sample(), password: "senha comprida", to: url)
        XCTAssertEqual(try BackupFile.decode(Data(contentsOf: url), password: "senha comprida").sections, sample().sections)
        // Sem senha, com contas: falha antes de tocar no arquivo que já existe.
        let before = try Data(contentsOf: url)
        XCTAssertThrowsError(try BackupFile.save(sample(), password: nil, to: url))
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testUndoCopyExpires() throws {
        let undo = RestoreUndo(file: folder.appendingPathComponent("antes.deskwebbackup"))
        XCTAssertFalse(try undo.purge())
        try Data("x".utf8).write(to: undo.file)
        XCTAssertFalse(try undo.purge(now: Date().addingTimeInterval(RestoreUndo.lifetime - 60)))
        XCTAssertTrue(undo.exists)
        XCTAssertTrue(try undo.purge(now: Date().addingTimeInterval(RestoreUndo.lifetime + 60)))
        XCTAssertFalse(undo.exists)
    }

    func testInvalidFiles() throws {
        for data in [Data(), Data("texto".utf8), Data("DWBK".utf8), try ZipArchive.write([.init(name: "a", data: Data())])] {
            XCTAssertThrowsError(try BackupFile.decode(data, password: "x")) { XCTAssertEqual($0 as? BackupError, .invalidFile) }
        }
        let newer = #"{"format":99,"appVersion":"9","createdAt":"2030-01-01T00:00:00Z","sections":[]}"#
        XCTAssertThrowsError(try BackupFile.decode(ZipArchive.write([.init(name: "backup.json", data: Data(newer.utf8))]))) {
            XCTAssertEqual($0 as? BackupError, .newerVersion)
        }
    }

    func testRejectsPathsOutsideTheLibrary() throws {
        for name in ["../fora.widget.vue", "a/b.widget.vue", ".oculto.widget.vue", "script.sh"] {
            XCTAssertFalse(BackupFolder.isSafe(name, extension: "widget.vue"), name)
            let evil = Backup(appVersion: "1", widgets: BackupFiles(files: [name: Data()]))
            XCTAssertThrowsError(try BackupFile.decode(BackupFile.encode(evil, password: nil)), name)
            XCTAssertThrowsError(try BackupFolder.replace(folder, extension: "widget.vue", with: [name: Data()]), name)
        }
    }

    // MARK: Pasta e ajustes

    func testReplaceKeepsOtherFiles() throws {
        try Data("velho".utf8).write(to: folder.appendingPathComponent("velho.widget.vue"))
        try Data("nota".utf8).write(to: folder.appendingPathComponent("leia.txt"))
        try BackupFolder.replace(folder, extension: "widget.vue", with: ["novo.widget.vue": Data("novo".utf8)])
        XCTAssertEqual(try BackupFolder.read(folder, extension: "widget.vue"), ["novo.widget.vue": Data("novo".utf8)])
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("leia.txt").path))
        XCTAssertEqual(try BackupFolder.read(folder.appendingPathComponent("nada"), extension: "widget.vue"), [:])
    }

    func testAdaptsToTheScreensOfAnotherMac() throws {
        let original = try XCTUnwrap(sample().profiles)
        let adapted = original.adapted(to: ["Z", "Y"])
        XCTAssertEqual(adapted.profiles[1].widgets["Z"]?.widgets.count, 1)
        XCTAssertEqual(adapted.profiles[1].urls["Z"], "https://a.test")
        XCTAssertNil(adapted.profiles[1].widgets["Y"])
        XCTAssertNotNil(adapted.profiles[1].widgets["A"]) // continua lá se o monitor voltar
        XCTAssertEqual(original.adapted(to: ["A"]), original)
        XCTAssertEqual(original.adapted(to: ["A", "Z"]), original)
    }

    func testStoreRestoresProfiles() throws {
        let suite = "backup-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ScreenStore(defaults: defaults)
        store.createProfile(name: "Velho", symbol: .moon, color: .red, copying: nil)
        store.restoreProfiles(try XCTUnwrap(sample().profiles), connected: ["Z"])
        XCTAssertEqual(store.profiles.map(\.name), ["Padrão", "Casa"])
        XCTAssertEqual(store.activeProfileID, "casa")
        XCTAssertEqual(store.widgets(for: "Z").widgets.first?.widget, "user:relogio")
        XCTAssertEqual(store.record(for: "A")?.name, "Interna")
        let again = ScreenStore(defaults: defaults).backupProfiles(connected: [BackupScreen(id: "Z", name: "Nova")])
        XCTAssertEqual(again.screens.map(\.id), ["Z", "A"])
    }
}
