import Combine
import DeskWebCore
import Foundation

extension Notification.Name {
    static let deskwebWallpaperLibraryChanged = Notification.Name("deskwebWallpaperLibraryChanged")
}

/// Galeria de papéis de parede animados: lê `wallpapers/index.json` do repositório,
/// instala e atualiza os `.wallpaper.vue` na pasta de papéis de parede e rastreia versão + SHA-256.
final class WallpaperGalleryService: ObservableObject {
    /// Pasta `wallpapers/` no GitHub. `defaults write me.fwahl.deskweb wallpaperGalleryURL <url>` troca para testar localmente.
    static var defaultBase: URL {
        URL(string: "https://raw.githubusercontent.com/\(UpdateChecker.repository)/main/wallpapers/")!
    }

    /// A lista no idioma do app; `all` guarda como veio do index.
    @Published private(set) var entries: [WallpaperGalleryEntry] = []
    private var all: [WallpaperGalleryEntry] = [] { didSet { translate() } }
    @Published private(set) var statuses: [String: GalleryStatus] = [:]
    @Published private(set) var loading = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var fetchError: String?
    @Published private(set) var busy: Set<String> = []
    /// Instala sozinho a versão nova dos papéis de parede instalados (os editados à mão ficam para a Galeria).
    @Published var autoUpdate: Bool {
        didSet { defaults.set(autoUpdate, forKey: Keys.autoUpdate) }
    }

    let installs: WallpaperGalleryInstalls
    private let library: WallpaperLibrary
    private let defaults: UserDefaults
    private let session: URLSession
    private let libraryChanged: () -> Void
    private var timer: Timer?
    private var observer: NSObjectProtocol?
    private var languageObserver: NSObjectProtocol?

    private enum Keys {
        static let base = "wallpaperGalleryURL"
        static let lastCheck = "wallpaperGallery.lastCheck"
        static let automatic = "updates.automatic"
        static let autoUpdate = "wallpaperGallery.autoUpdate"
    }

    init(library: WallpaperLibrary, defaults: UserDefaults = .standard, session: URLSession = .shared, libraryChanged: @escaping () -> Void) {
        self.library = library
        self.defaults = defaults
        self.session = session
        self.libraryChanged = libraryChanged
        installs = WallpaperGalleryInstalls(defaults: defaults)
        autoUpdate = defaults.object(forKey: Keys.autoUpdate) as? Bool ?? true
        lastUpdated = defaults.object(forKey: Keys.lastCheck) as? Date
        if let data = try? Data(contentsOf: cacheFile), let index = try? WallpaperGalleryIndex.decode(data) {
            all = index.wallpapers
        }
        translate() // no init o didSet de `all` não roda
        recompute()
        observer = NotificationCenter.default.addObserver(forName: .deskwebWallpaperLibraryChanged, object: nil, queue: .main) { [weak self] _ in
            self?.recompute()
        }
        languageObserver = NotificationCenter.default.addObserver(forName: AppLocalization.didChange, object: nil, queue: .main) { [weak self] _ in
            self?.translate()
        }
    }

    deinit {
        [observer, languageObserver].compactMap { $0 }.forEach(NotificationCenter.default.removeObserver)
    }

    private func translate() {
        entries = all.map { $0.translated(to: AppLocalization.code) }
    }

    var base: URL {
        defaults.string(forKey: Keys.base).flatMap { URL(string: $0.hasSuffix("/") ? $0 : $0 + "/") } ?? Self.defaultBase
    }

    private var cacheFile: URL {
        library.folder.deletingLastPathComponent().appendingPathComponent("wallpapers-index.json")
    }

    func status(_ entry: WallpaperGalleryEntry) -> GalleryStatus { statuses[entry.id] ?? .notInstalled }
    func entry(id: String) -> WallpaperGalleryEntry? { entries.first { $0.id == id } }
    var updates: [WallpaperGalleryEntry] { entries.filter { status($0).hasUpdate } }

    func previewURL(_ entry: WallpaperGalleryEntry) -> URL? { entry.preview.map { base.appendingPathComponent($0) } }

    func sourceURL(_ entry: WallpaperGalleryEntry) -> URL {
        guard base == Self.defaultBase else { return base.appendingPathComponent(entry.file) }
        return URL(string: "https://github.com/\(UpdateChecker.repository)/blob/main/wallpapers/\(entry.file)")!
    }

    func start() {
        refreshIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in self?.refreshIfDue() }
    }

    private func refreshIfDue() {
        let automatic = defaults.object(forKey: Keys.automatic) as? Bool ?? true
        guard automatic, UpdatePolicy.isDue(lastCheck: lastUpdated) else { return }
        refresh()
    }

    func refresh() {
        guard !loading else { return }
        loading = true
        fetch(base.appendingPathComponent("index.json")) { [weak self] result in
            guard let self else { return }
            self.loading = false
            switch result.flatMap({ data in Result { (data, try WallpaperGalleryIndex.decode(data)) } }) {
            case .success(let (data, index)):
                self.all = index.wallpapers
                self.fetchError = nil
                self.lastUpdated = Date()
                self.defaults.set(self.lastUpdated, forKey: Keys.lastCheck)
                try? FileManager.default.createDirectory(at: self.cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: self.cacheFile, options: .atomic)
                self.recompute()
                self.installAutomaticUpdates()
            case .failure(let error):
                self.fetchError = GalleryService.describe(error)
            }
        }
    }

    /// Depois de ler a lista: instala as versões novas que podem ir sozinhas (ver `automaticUpdates`).
    func installAutomaticUpdates() {
        guard autoUpdate else { return }
        for entry in WallpaperGalleryPolicy.automaticUpdates(all, status: status) {
            install(entry) { result in
                if case .failure(let error) = result {
                    NSLog("DeskWeb: atualização automática de %@ falhou: %@", entry.id, GalleryService.describe(error))
                }
            }
        }
    }

    func install(_ entry: WallpaperGalleryEntry, completion: @escaping (Result<URL, Error>) -> Void = { _ in }) {
        guard !busy.contains(entry.id) else { return }
        busy.insert(entry.id)
        fetch(base.appendingPathComponent(entry.file)) { [weak self] result in
            guard let self else { return }
            self.busy.remove(entry.id)
            let written = result.flatMap { data in Result { try self.write(data, for: entry) } }
            if case .success = written { self.libraryChanged() }
            self.recompute()
            completion(written)
        }
    }

    func updateKeepingCopy(_ entry: WallpaperGalleryEntry, completion: @escaping (Result<URL, Error>) -> Void = { _ in }) {
        do {
            if let install = installs.install(for: entry.id) {
                let current = library.folder.appendingPathComponent(install.file)
                if FileManager.default.fileExists(atPath: current.path) {
                    try FileManager.default.copyItem(at: current, to: backupURL(for: current))
                }
            }
        } catch {
            completion(.failure(error))
            return
        }
        install(entry, completion: completion)
    }

    func remove(_ entry: WallpaperGalleryEntry) {
        let file = installs.install(for: entry.id)?.file ?? entry.file
        let target = library.folder.appendingPathComponent(file)
        try? FileManager.default.removeItem(at: target)
        installs.remove(id: entry.id)
        libraryChanged()
        recompute()
    }

    func skip(_ entry: WallpaperGalleryEntry) {
        installs.skip(version: entry.version, for: entry.id)
        recompute()
    }

    private func write(_ data: Data, for entry: WallpaperGalleryEntry) throws -> URL {
        guard let source = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "DeskWeb", code: 1, userInfo: [NSLocalizedDescriptionKey: "UTF-8 inválido"])
        }
        if case .failure(let error) = library.compile(source: source, filename: entry.file) {
            throw error
        }
        try FileManager.default.createDirectory(at: library.folder, withIntermediateDirectories: true)
        let file = installs.install(for: entry.id)?.file ?? entry.file
        let target = library.folder.appendingPathComponent(file)
        try data.write(to: target, options: .atomic)
        installs.record(GalleryInstall(id: entry.id, version: entry.version, file: file, sha256: GalleryPolicy.sha256(data)))
        return target
    }

    private func backupURL(for url: URL) -> URL {
        let baseName = WallpaperLibrary.baseName(of: url)
        var n = 0
        while true {
            let suffix = n == 0 ? " (meu)" : " (meu \(n + 1))"
            let candidate = url.deletingLastPathComponent().appendingPathComponent("\(baseName)\(suffix).\(WallpaperLibrary.fileExtension)")
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            n += 1
        }
    }

    private func recompute() {
        var next: [String: GalleryStatus] = [:]
        for entry in entries {
            let install = installs.install(for: entry.id)
            let file = install?.file ?? entry.file
            let url = library.folder.appendingPathComponent(file)
            let hash = (try? Data(contentsOf: url)).map(GalleryPolicy.sha256)
            next[entry.id] = WallpaperGalleryPolicy.status(of: entry, install: install, currentHash: hash)
        }
        statuses = next
    }

    private func fetch(_ url: URL, completion: @escaping (Result<Data, Error>) -> Void) {
        if url.isFileURL {
            DispatchQueue.main.async {
                completion(Result { try Data(contentsOf: url) })
            }
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("DeskWeb", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { data, response, error in
            let result: Result<Data, Error>
            if let error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result = .failure(NSError(domain: "HTTP", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"]))
            } else if let data {
                result = .success(data)
            } else {
                result = .failure(NSError(domain: "DeskWeb", code: 2, userInfo: [NSLocalizedDescriptionKey: "Resposta vazia"]))
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }
}
