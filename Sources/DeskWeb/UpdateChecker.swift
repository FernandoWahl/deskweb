import AppKit
import Combine
import DeskWebCore

/// Avisa quando há versão nova no GitHub Releases. Não baixa nada: abre a página do release.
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
        guard state != .checking, let url = UpdatePolicy.latestURL(repository: Self.repository) else { return }
        state = .checking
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

    func openRelease() {
        NSWorkspace.shared.open(available?.htmlURL ?? Self.releasesPage)
    }
}
