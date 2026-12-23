import Combine
import DeskWebCore
import Foundation

/// Galeria de widgets: lê o `index.json` da pasta `gallery/` do repositório, instala e atualiza os `.widget.vue`
/// na pasta de widgets e lembra a versão e o hash de cada um (para avisar de versão nova e de arquivo editado).
final class GalleryService: ObservableObject {
    /// Pasta `gallery/` no GitHub. `defaults write me.fwahl.deskweb galleryURL <url>` troca (para testar outra fonte).
    static var defaultBase: URL {
        URL(string: "https://raw.githubusercontent.com/\(UpdateChecker.repository)/main/gallery/")!
    }

    /// A lista no idioma do app; `all` guarda como veio do index.
    @Published private(set) var entries: [GalleryEntry] = []
    private var all: [GalleryEntry] = [] { didSet { translate() } }
    @Published private(set) var statuses: [String: GalleryStatus] = [:]
    @Published private(set) var loading = false
    @Published private(set) var lastUpdated: Date?
    /// Último erro ao buscar a lista (com a lista guardada ainda na tela).
    @Published private(set) var fetchError: String?
    /// Widgets baixando agora.
    @Published private(set) var busy: Set<String> = []

    /// "Baixar todos" em andamento (nil = parado).
    @Published private(set) var bulk: GalleryBulkInstall?

    let installs: GalleryInstalls
    private let library: WidgetLibrary
    private let defaults: UserDefaults
    private let session: URLSession
    private let libraryChanged: () -> Void
    private var timer: Timer?
    private var observer: NSObjectProtocol?
    private var languageObserver: NSObjectProtocol?

    private enum Keys {
        static let base = "galleryURL"
        static let lastCheck = "gallery.lastCheck"
        static let automatic = "updates.automatic"
    }

    init(library: WidgetLibrary, defaults: UserDefaults = .standard, session: URLSession = .shared, libraryChanged: @escaping () -> Void) {
        self.library = library
        self.defaults = defaults
        self.session = session
        self.libraryChanged = libraryChanged
        installs = GalleryInstalls(defaults: defaults)
        lastUpdated = defaults.object(forKey: Keys.lastCheck) as? Date
        if let data = try? Data(contentsOf: cacheFile), let index = try? GalleryIndex.decode(data) {
            all = index.widgets
        }
        translate() // no init o didSet de `all` não roda
        recompute()
        // Arquivo editado ou apagado na pasta: os selos mudam.
        observer = NotificationCenter.default.addObserver(forName: .deskwebWidgetLibraryChanged, object: nil, queue: .main) { [weak self] _ in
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

    /// Guardada ao lado da pasta de widgets: a galeria abre sem rede com a última lista.
    private var cacheFile: URL {
        library.folder.deletingLastPathComponent().appendingPathComponent("gallery-index.json")
    }

    func status(_ entry: GalleryEntry) -> GalleryStatus { statuses[entry.id] ?? .notInstalled }
    func entry(id: String) -> GalleryEntry? { entries.first { $0.id == id } }
    var updates: [GalleryEntry] { entries.filter { status($0).hasUpdate } }
    var missing: [GalleryEntry] { entries.filter { !status($0).isInstalled } }

    /// O widget da galeria por trás de um arquivo da Biblioteca (nil = não veio da galeria).
    func origin(ofFile file: String) -> (install: GalleryInstall, entry: GalleryEntry?)? {
        guard let install = installs.install(forFile: file) else { return nil }
        return (install, entry(id: install.id))
    }

    func previewURL(_ entry: GalleryEntry) -> URL? { entry.preview.map { base.appendingPathComponent($0) } }

    /// Código no GitHub (na fonte padrão) ou o próprio arquivo (em outra fonte).
    func sourceURL(_ entry: GalleryEntry) -> URL {
        guard base == Self.defaultBase else { return base.appendingPathComponent(entry.file) }
        return URL(string: "https://github.com/\(UpdateChecker.repository)/blob/main/gallery/\(entry.file)")!
    }

    // MARK: Lista

    /// Na abertura do app e a cada hora: busca se passou um dia, junto com a busca de atualização do app.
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
            switch result.flatMap({ data in Result { (data, try GalleryIndex.decode(data)) } }) {
            case .success(let (data, index)):
                self.all = index.widgets
                self.fetchError = nil
                self.lastUpdated = Date()
                self.defaults.set(self.lastUpdated, forKey: Keys.lastCheck)
                try? FileManager.default.createDirectory(at: self.cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: self.cacheFile, options: .atomic)
                self.recompute()
            case .failure(let error):
                self.fetchError = Self.describe(error)
            }
        }
    }

    // MARK: Instalar e atualizar

    /// Baixa, confere que compila e grava na pasta. Numa atualização, sobrescreve o mesmo arquivo:
    /// o widget continua nas telas, no lugar e com as opções.
    func install(_ entry: GalleryEntry, completion: @escaping (Result<URL, Error>) -> Void = { _ in }) {
        guard !busy.contains(entry.id) else { return }
        download(entry) { [weak self] result in
            if case .success = result { self?.libraryChanged() }
            completion(result)
        }
    }

    /// Baixa todos os que faltam, um de cada vez. A Biblioteca recarrega uma vez só, no fim.
    func installMissing(completion: @escaping (GalleryBulkInstall) -> Void) {
        guard bulk == nil else { return }
        bulk = GalleryBulkInstall(entries: entries, status: status)
        installNext(completion: completion)
    }

    /// O que está baixando agora termina; os seguintes não começam.
    func cancelBulk() { bulk?.cancel() }

    private func installNext(completion: @escaping (GalleryBulkInstall) -> Void) {
        guard let entry = bulk?.next() else {
            guard let result = bulk else { return }
            bulk = nil
            if result.installed > 0 { libraryChanged() }
            completion(result)
            return
        }
        // Instalado pelo botão do cartão enquanto a fila andava.
        guard !busy.contains(entry.id), !status(entry).isInstalled else {
            bulk?.succeeded()
            installNext(completion: completion)
            return
        }
        download(entry) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success: self.bulk?.succeeded()
            // Sem conexão, os outros também falhariam, cada um depois de 20 s de espera.
            case .failure(let error as URLError): self.bulk?.stop(reason: Self.describe(error))
            case .failure: self.bulk?.failed(entry)
            }
            self.installNext(completion: completion)
        }
    }

    private func download(_ entry: GalleryEntry, completion: @escaping (Result<URL, Error>) -> Void) {
        busy.insert(entry.id)
        fetch(base.appendingPathComponent(entry.file)) { [weak self] result in
            guard let self else { return }
            self.busy.remove(entry.id)
            let written = result.flatMap { data in Result { try self.write(data, for: entry) } }
            self.recompute()
            completion(written)
        }
    }

    /// Atualiza um widget que a pessoa editou, guardando antes uma cópia dele com " (minha)" no nome.
    func updateKeepingCopy(_ entry: GalleryEntry, completion: @escaping (Result<URL, Error>) -> Void = { _ in }) {
        do {
            if let install = installs.install(for: entry.id) {
                let current = library.folder.appendingPathComponent(install.file)
                let source = try String(contentsOf: current, encoding: .utf8)
                let name = WidgetLibrary.manifestName(in: source) ?? entry.name
                let copy = library.uniqueFile(for: WidgetLibrary.slug("\(WidgetLibrary.baseName(of: current))-minha"))
                try WidgetLibrary.renamed(source, to: String(localized: "\(name) (minha)", bundle: .ui))
                    .write(to: copy, atomically: true, encoding: .utf8)
            }
            install(entry, completion: completion)
        } catch {
            completion(.failure(error))
        }
    }

    /// "Manter a minha e não avisar desta versão".
    func skip(_ entry: GalleryEntry) {
        guard var install = installs.install(for: entry.id) else { return }
        install.skippedVersion = entry.version
        installs.save(install)
        recompute()
    }

    private func write(_ data: Data, for entry: GalleryEntry) throws -> URL {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("deskweb-gallery-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let candidate = temp.appendingPathComponent(entry.file)
        try data.write(to: candidate)
        if case .failure(let error) = library.inspect(candidate) {
            throw WidgetCompileError(message: String(localized: "O arquivo da galeria não compilou: \(error.text)", bundle: .ui))
        }
        let target: URL
        if let install = installs.install(for: entry.id),
           FileManager.default.fileExists(atPath: library.folder.appendingPathComponent(install.file).path) {
            target = library.folder.appendingPathComponent(install.file)
        } else {
            target = library.uniqueFile(for: entry.id)
        }
        try library.ensureFolder()
        try data.write(to: target, options: .atomic)
        installs.save(GalleryInstall(id: entry.id, version: entry.version, file: target.lastPathComponent, sha256: GalleryPolicy.sha256(data)))
        return target
    }

    // MARK: Auxiliares

    private func recompute() {
        var result: [String: GalleryStatus] = [:]
        let all = installs.all
        for entry in entries {
            let install = all[entry.id]
            let hash = install.flatMap { try? Data(contentsOf: library.folder.appendingPathComponent($0.file)) }.map(GalleryPolicy.sha256)
            result[entry.id] = GalleryPolicy.status(of: entry, install: install, currentHash: hash)
        }
        if result != statuses { statuses = result }
    }

    private func fetch(_ url: URL, completion: @escaping (Result<Data, Error>) -> Void) {
        if url.isFileURL {
            let result = Result { try Data(contentsOf: url) }
            DispatchQueue.main.async { completion(result) }
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("DeskWeb/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { data, response, error in
            let result: Result<Data, Error>
            if let error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result = .failure(WidgetCompileError(message: String(localized: "O GitHub respondeu \(http.statusCode)", bundle: .ui)))
            } else {
                result = .success(data ?? Data())
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }

    static func describe(_ error: Error) -> String {
        if let compile = error as? WidgetCompileError { return compile.text }
        if error is DecodingError { return String(localized: "A lista da galeria veio num formato que esta versão não entende", bundle: .ui) }
        return error.localizedDescription
    }
}
