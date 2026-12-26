import AppKit
import Combine
import DeskWebCore

/// Avisa quando há versão nova no GitHub Releases e, quando a pessoa pede, baixa, confere a assinatura e instala.
/// Consulta ao abrir e uma vez por dia (se "Procurar atualizações automaticamente" estiver ligado).
final class UpdateChecker: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate(Date)
        case available(GitHubRelease)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var isInstalling = false
    @Published private(set) var installError: String?
    @Published var automatic: Bool {
        didSet { defaults.set(automatic, forKey: Keys.automatic) }
    }

    private let defaults: UserDefaults
    private let session: URLSession
    private var timer: Timer?
    private var backupObserver: NSObjectProtocol?

    enum Keys {
        static let automatic = "updates.automatic"
        static let lastCheck = "updates.lastCheck"
    }

    /// "dono/repositório" no GitHub (Info.plist › DeskWebRepository).
    static var repository: String {
        Bundle.main.object(forInfoDictionaryKey: "DeskWebRepository") as? String ?? "FernandoWahl/deskweb"
    }

    /// Instalado pelo Homebrew: quem atualiza é o `brew`, senão ele perde a conta da versão.
    static let isFromHomebrew = ["/opt/homebrew", "/usr/local"].contains { FileManager.default.fileExists(atPath: "\($0)/Caskroom/deskweb") }

    static var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases")! }

    var available: GitHubRelease? {
        if case .available(let release) = state { return release }
        return nil
    }

    init(defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.defaults = defaults
        self.session = session
        automatic = defaults.object(forKey: Keys.automatic) as? Bool ?? true
        backupObserver = NotificationCenter.default.addObserver(forName: .deskwebBackupRestored, object: nil, queue: .main) { [weak self] _ in
            self?.automatic = defaults.object(forKey: Keys.automatic) as? Bool ?? true
        }
    }

    deinit {
        if let backupObserver { NotificationCenter.default.removeObserver(backupObserver) }
    }

    /// Começa as consultas automáticas (a cada hora vê se já passou um dia desde a última).
    func start() {
        checkIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in self?.checkIfDue() }
    }

    private func checkIfDue() {
        guard automatic, UpdatePolicy.isDue(lastCheck: defaults.object(forKey: Keys.lastCheck) as? Date) else { return }
        check()
    }

    func check() {
        guard state != .checking, !isInstalling, let url = UpdatePolicy.latestURL(repository: Self.repository) else { return }
        state = .checking
        installError = nil
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DeskWeb/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { [weak self] data, response, error in
            let result = Self.interpret(data: data, response: response, error: error)
            DispatchQueue.main.async {
                guard let self else { return }
                self.defaults.set(Date(), forKey: Keys.lastCheck)
                self.state = result
            }
        }.resume()
    }

    private static func interpret(data: Data?, response: URLResponse?, error: Error?) -> State {
        if let error { return .failed(error.localizedDescription) }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return .upToDate(Date()) } // nenhum release publicado ainda
        guard status == 200, let data else {
            return .failed(String(localized: "O GitHub respondeu \(status).", bundle: .ui))
        }
        do {
            let release = try GitHubRelease.decode(data)
            return UpdatePolicy.isNewer(release, than: AppInfo.version) ? .available(release) : .upToDate(Date())
        } catch {
            return .failed(String(localized: "Resposta inesperada do GitHub.", bundle: .ui))
        }
    }

    /// Baixa a versão nova, confere que foi assinada por quem publica o DeskWeb, troca o app e reabre.
    func install() {
        guard !isInstalling, let release = available, let version = release.version else { return }
        isInstalling = true
        installError = nil
        let file = UpdatePackage.fileName(version: version)
        let address = "https://github.com/\(Self.repository)/releases/download/\(release.tagName)/\(file)"
        let key = Bundle.main.object(forInfoDictionaryKey: "DeskWebUpdateKey") as? String ?? ""
        let app = Bundle.main.bundleURL.resolvingSymlinksInPath()
        Task.detached { [session] in
            let result: Result<Void, Error>
            do {
                let signature = String(decoding: try await Self.download(address + ".sig", with: session), as: UTF8.self)
                let data = try await Self.download(address, with: session)
                try UpdatePackage.verify(file: file, data: data, signature: signature, key: key)
                let dmg = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).dmg")
                defer { try? FileManager.default.removeItem(at: dmg) }
                try data.write(to: dmg)
                try UpdatePackage.install(dmg: dmg, over: app)
                result = .success(())
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                self.isInstalling = false
                switch result {
                case .success: MoveToApplications.relaunch(at: app)
                case .failure(let error): self.installError = Self.describe(error)
                }
            }
        }
    }

    private static func download(_ address: String, with session: URLSession) async throws -> Data {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 60))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    private static func describe(_ error: Error) -> String {
        switch error as? UpdatePackage.Failure {
        case .notGenuine?: return String(localized: "A assinatura não confere, e nada foi instalado. Baixe pela página do release.", bundle: .ui)
        case .cannotOpen?: return String(localized: "Não deu para abrir o arquivo baixado.", bundle: .ui)
        case nil: return error.localizedDescription
        }
    }

    func openRelease() {
        NSWorkspace.shared.open(available?.htmlURL ?? Self.releasesPage)
    }
}
