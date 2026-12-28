import AppKit
import DeskWebCore

/// Faz o backup automático na hora escolhida (`AutoBackup`), um de cada vez.
final class AutoBackupController: ObservableObject {
    @Published private(set) var settings: AutoBackup
    @Published private(set) var isWorking = false
    @Published private(set) var error: String?

    private let store: ScreenStore
    private unowned let manager: WallpaperManager
    private var timer: Timer?
    private var retry = Date.distantPast

    init(store: ScreenStore, manager: WallpaperManager) {
        self.store = store
        self.manager = manager
        settings = store.autoBackup
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.runIfDue() }
        runIfDue()
    }

    /// Uma mudança pode ser o conserto de uma falha: tenta na hora.
    func update(_ change: (inout AutoBackup) -> Void) {
        change(&settings)
        store.autoBackup = settings
        error = nil
        retry = .distantPast
        runIfDue()
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Usar esta pasta", bundle: .ui)
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        update { $0.use(folder: url.path) }
    }

    private func runIfDue() {
        guard !isWorking, Date() >= retry, settings.isDue() else { return }
        isWorking = true
        let folder = URL(fileURLWithPath: settings.folder, isDirectory: true)
        Task { @MainActor in
            do {
                let now = Date()
                finish(try await write("auto", in: folder, at: now), in: folder, at: now)
            } catch {
                NSLog("DeskWeb: backup automático falhou: \(error.localizedDescription)")
                self.error = String(localized: "Não foi possível criar o backup: \(error.localizedDescription)", bundle: .ui)
                retry = Date().addingTimeInterval(AutoBackup.retryAfter)
            }
            isWorking = false
        }
    }

    /// A pedido de um agente. Fica fora da conta dos automáticos: repetir o pedido não apaga nenhum.
    @MainActor
    func createForAgent(folder asked: String?) async throws -> URL {
        let folder = URL(fileURLWithPath: try settings.agentFolder(asked), isDirectory: true)
        guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
            throw DeskActionError("Folder not found: \(folder.path). Ask the user for an existing folder.")
        }
        return folder.appendingPathComponent(try await write("mcp", in: folder, at: Date()))
    }

    @MainActor
    private func write(_ kind: String, in folder: URL, at now: Date) async throws -> String {
        let backup = try await manager.fullBackup().keeping(Set(BackupSection.allCases).subtracting([.accounts]))
        return try await Task.detached { // o disco pode ser lento (rede, iCloud)
            let name = AutoBackup.name(kind, at: now) { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
            try BackupController.write(backup, password: nil, to: folder.appendingPathComponent(name))
            return name
        }.value
    }

    private func finish(_ name: String, in folder: URL, at date: Date) {
        error = nil
        guard settings.folder == folder.path else { return } // a pessoa trocou a pasta no meio
        settings.finish(name, at: date) { old in
            do {
                try FileManager.default.removeItem(at: folder.appendingPathComponent(old))
                return true
            } catch {
                return (error as? CocoaError)?.code == .fileNoSuchFile
            }
        }
        store.autoBackup = settings
    }
}
