import AppKit
import DeskWebCore
import UniformTypeIdentifiers

/// Criar e restaurar backups. Os Ajustes e a apresentação têm cada um o seu, com o próprio andamento.
final class BackupController: ObservableObject {
    /// Passos da restauração.
    enum Phase: Equatable {
        case idle
        case password(wrong: Bool)
        case choose(Backup)
        case working
        case done
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var fileName = ""
    @Published var selection: Set<BackupSection> = []
    @Published private(set) var isCreating = false
    @Published private(set) var createdFile: URL?
    @Published var createError: String?
    @Published private(set) var canUndo = false

    var auto: AutoBackupController { manager.autoBackup }

    private let manager: WallpaperManager
    private var data = Data()
    /// Muda a cada arquivo aberto ou cancelado: a resposta de uma leitura antiga é ignorada.
    private var request = 0
    private var undoObserver: NSObjectProtocol?

    init(manager: WallpaperManager) {
        self.manager = manager
        canUndo = Self.undoCopy.exists
        // Os Ajustes e a apresentação têm cada um o seu controlador: o que um faz com a cópia aparece no outro.
        undoObserver = NotificationCenter.default.addObserver(forName: .deskwebUndoChanged, object: nil, queue: .main) { [weak self] _ in
            self?.canUndo = Self.undoCopy.exists
        }
    }

    deinit {
        if let undoObserver { NotificationCenter.default.removeObserver(undoObserver) }
    }

    static let contentType = UTType("me.fwahl.deskweb.backup") ?? UTType(filenameExtension: BackupFile.fileExtension) ?? .data

    /// Cópia do estado de antes da última restauração. Fica só neste Mac, como os próprios ajustes.
    private static let undoCopy = RestoreUndo(
        file: WidgetLibrary.defaultFolder.deletingLastPathComponent().appendingPathComponent("antes-da-restauracao.\(BackupFile.fileExtension)")
    )

    private static func undoChanged() { NotificationCenter.default.post(name: .deskwebUndoChanged, object: nil) }

    /// Apaga a cópia vencida (o app chama ao abrir e de tempos em tempos).
    static func purgeUndo() {
        do {
            if try undoCopy.purge() { undoChanged() }
        } catch {
            NSLog("DeskWeb: não foi possível apagar a cópia do Desfazer: \(error.localizedDescription)")
        }
    }

    func deleteUndo() {
        do {
            try Self.undoCopy.delete()
        } catch {
            phase = .failed(String(localized: "Não foi possível apagar a cópia: \(error.localizedDescription)", bundle: .ui))
        }
        Self.undoChanged()
    }

    /// O que há neste Mac para guardar (contagens da lista).
    @MainActor
    func available() async -> Backup? { try? await manager.fullBackup() }

    /// Os registros vão antes: os widgets que o app remonta em seguida já leem os novos.
    @MainActor
    private func apply(_ backup: Backup) async throws {
        if let records = backup.records { try await WidgetRecordsPage.replace(with: records) }
        try manager.apply(backup)
    }

    // MARK: - Criar

    func create(_ sections: Set<BackupSection>, password: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.contentType]
        panel.nameFieldStringValue = "DeskWeb \(Self.day()).\(BackupFile.fileExtension)"
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        createError = nil
        isCreating = true
        Task { @MainActor in
            do {
                save(try await manager.fullBackup().keeping(sections), password: password, to: url)
            } catch {
                isCreating = false
                createError = Self.saveMessage(error)
            }
        }
    }

    private func save(_ backup: Backup, password: String, to url: URL) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in // derivar a chave leva uma fração de segundo
            let result = Result {
                try Self.write(backup, password: password, to: url)
            }
            DispatchQueue.main.async {
                self?.isCreating = false
                switch result {
                case .success: self?.createdFile = url
                case .failure(let error): self?.createError = Self.saveMessage(error)
                }
            }
        }
    }

    func finishCreating() { createdFile = nil }

    private static func day() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    static func write(_ backup: Backup, password: String?, to url: URL) throws {
        try BackupFile.save(backup, password: password, to: url)
        protect(url)
    }

    private static func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        protect(url)
    }

    private static func protect(_ url: URL) {
        // Só o dono lê. Em disco externo sem permissões (exFAT) isto pode falhar, e o arquivo já está salvo.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func saveMessage(_ error: Error) -> String {
        String(localized: "Não foi possível criar o backup: \(error.localizedDescription)", bundle: .ui)
    }

    // MARK: - Restaurar

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [Self.contentType]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    func open(_ url: URL) {
        guard phase != .working else { return }
        reset()
        fileName = url.lastPathComponent
        do {
            data = try Data(contentsOf: url)
        } catch {
            phase = .failed(error.localizedDescription)
            return
        }
        if BackupFile.isEncrypted(data) { phase = .password(wrong: false) } else { unlock("") }
    }

    func unlock(_ password: String) {
        request += 1
        let current = request, data = self.data
        phase = .working
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try BackupFile.decode(data, password: password) }
            DispatchQueue.main.async {
                guard let self, self.request == current else { return }
                switch result {
                case .success(let backup):
                    self.selection = Set(backup.sections.filter { backup.count($0) != 0 }) // parte vazia não apaga o que há aqui
                    self.phase = .choose(backup)
                case .failure(let error): self.phase = Self.phase(for: error)
                }
            }
        }
    }

    private static func phase(for error: Error) -> Phase {
        switch error as? BackupError {
        case .passwordRequired: return .password(wrong: false)
        case .wrongPassword: return .password(wrong: true)
        case .newerVersion: return .failed(String(localized: "Este backup foi feito por uma versão mais nova do DeskWeb. Atualize o app e tente de novo.", bundle: .ui))
        case .invalidFile, .accountsNeedPassword, nil:
            return .failed(String(localized: "O arquivo não é um backup do DeskWeb ou está danificado. Nada mudou neste Mac.", bundle: .ui))
        }
    }

    func reset() {
        request += 1
        data = Data()
        selection = []
        phase = .idle
    }

    /// Guarda o estado atual e só então troca. Se algo falhar no meio, volta ao que era.
    func restore(_ backup: Backup) {
        let wanted = backup.keeping(selection)
        guard !wanted.sections.isEmpty else { return }
        phase = .working
        Task { @MainActor in
            let before: Backup
            do {
                before = try await manager.fullBackup()
                try Self.write(BackupFile.encode(before, password: nil, allowsPlainAccounts: true), to: Self.undoCopy.file)
            } catch {
                phase = .failed(String(localized: "Não foi possível guardar o estado atual, então nada foi restaurado: \(error.localizedDescription)", bundle: .ui))
                return
            }
            Self.undoChanged()
            do {
                try await apply(wanted)
                data = Data()
                phase = .done
            } catch {
                NSLog("DeskWeb: restauração falhou: \(error.localizedDescription)")
                do {
                    try await apply(before)
                    phase = .failed(String(localized: "A restauração falhou, e o DeskWeb voltou ao que era: \(error.localizedDescription)", bundle: .ui))
                } catch {
                    phase = .failed(String(localized: "A restauração falhou no meio. Use Desfazer restauração para voltar ao que era: \(error.localizedDescription)", bundle: .ui))
                }
            }
        }
    }

    /// Volta ao estado de antes da última restauração.
    func undo() {
        guard phase != .working else { return }
        phase = .working
        Task { @MainActor in
            do {
                try await apply(BackupFile.decode(Data(contentsOf: Self.undoCopy.file)))
                try Self.undoCopy.delete()
                reset()
            } catch {
                phase = .failed(String(localized: "Não foi possível desfazer: \(error.localizedDescription)", bundle: .ui))
            }
            Self.undoChanged()
        }
    }
}

extension WallpaperManager {
    /// `currentBackup` com os registros dos widgets, que ficam na página.
    @MainActor
    func fullBackup() async throws -> Backup {
        var backup = try currentBackup()
        backup.records = try await WidgetRecordsPage.read()
        return backup
    }
}

extension BackupSection {
    var title: String {
        switch self {
        case .profiles: return String(localized: "Perfis", bundle: .ui)
        case .wallpapers: return String(localized: "Papéis de parede", bundle: .ui)
        case .widgets: return String(localized: "Widgets", bundle: .ui)
        case .records: return String(localized: "Registros dos widgets", bundle: .ui)
        case .settings: return String(localized: "Ajustes do app", bundle: .ui)
        case .accounts: return String(localized: "Contas", bundle: .ui)
        }
    }

    var detail: String {
        switch self {
        case .profiles: return String(localized: "Cena, cidade, widgets na mesa, telas e regras de troca.", bundle: .ui)
        case .wallpapers: return String(localized: "As cenas instaladas e as que você criou.", bundle: .ui)
        case .widgets: return String(localized: "Os da galeria e os seus.", bundle: .ui)
        case .records: return String(localized: "O que você anotou neles, como água, hábitos e remédios.", bundle: .ui)
        case .settings: return String(localized: "Monitoramento, energia, idioma, agentes e atualizações.", bundle: .ui)
        case .accounts: return String(localized: "GitHub, GitLab, Kanbanize e ntfy, com as chaves de acesso.", bundle: .ui)
        }
    }

    var symbol: String {
        switch self {
        case .profiles: return "person.crop.rectangle.stack"
        case .wallpapers: return "photo.on.rectangle.angled"
        case .widgets: return "square.grid.2x2"
        case .records: return "checklist"
        case .settings: return "slider.horizontal.3"
        case .accounts: return "person.badge.key"
        }
    }
}
