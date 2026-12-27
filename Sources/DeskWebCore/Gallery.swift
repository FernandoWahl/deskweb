import CryptoKit
import Foundation

/// Categoria antiga (`category`): continua na lista porque as versões até a 0.34.0 só conhecem estas. A tela usa `GalleryGroup`.
public enum GalleryCategory: String, CaseIterable, Codable {
    case mac, sky, time, productivity
}

/// Categorias e subcategorias do menu da Galeria, na ordem dele (campo `group` do index.json). A subcategoria tem ponto.
/// As mesmas de `GROUPS`, em web/src/settings/gallery.ts.
public enum GalleryGroup: String, CaseIterable {
    case computer
    case computerPerformance = "computer.performance"
    case computerNetwork = "computer.network"
    case computerSystem = "computer.system"
    case computerDeskWeb = "computer.deskweb"
    case development
    case developmentGitHub = "development.github"
    case developmentGitLab = "development.gitlab"
    case developmentKanban = "development.kanban"
    case developmentAgents = "development.agents"
    case time
    case timeClocks = "time.clocks"
    case timeCalendar = "time.calendar"
    case weather
    case weatherForecast = "weather.forecast"
    case weatherSky = "weather.sky"
    case productivity
    case health
    case music
    case information

    public var isSubgroup: Bool { rawValue.contains(".") }

    public func contains(_ group: String?) -> Bool {
        group.map { $0 == rawValue || $0.hasPrefix(rawValue + ".") } ?? false
    }

    /// A categoria e a subcategoria de um widget. Subcategoria que esta versão não conhece fica só com a categoria.
    public static func path(of group: String?) -> [GalleryGroup] { allCases.filter { $0.contains(group) } }
}

/// Nome, descrição e novidades em outro idioma (campo `localized` do index.json, por código: "en", "es").
/// O que faltar fica em português.
public struct GalleryText: Codable, Equatable {
    public var name: String?
    public var description: String?
    public var changes: String?

    public init(name: String? = nil, description: String? = nil, changes: String? = nil) {
        self.name = name
        self.description = description
        self.changes = changes
    }
}

/// Um widget da galeria, como está no `gallery/index.json` do repositório.
public struct GalleryEntry: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var description: String
    public var category: GalleryCategory
    /// Lugar no menu: "computer.network" (ver `GalleryGroup`).
    public var group: String?
    public var version: String
    /// Arquivo dentro da pasta da galeria ("memoria.widget.vue").
    public var file: String
    /// SF Symbol
    public var icon: String
    /// Tamanho padrão [colunas, linhas]
    public var size: [Int]
    public var network: Bool
    /// O que mudou nesta versão (opcional).
    public var changes: String?
    public var author: String?
    /// Usuário do GitHub de quem fez o widget (opcional): "FernandoWahl" ou o endereço do perfil.
    public var github: String?
    /// Imagem de prévia dentro da pasta da galeria (opcional).
    public var preview: String?
    public var localized: [String: GalleryText]?
    /// Só funciona neste sistema ("mac" ou "windows"); nil = funciona nos dois.
    public var platform: String?

    public init(id: String, name: String, description: String, category: GalleryCategory, version: String, file: String,
                icon: String, size: [Int], network: Bool = false, changes: String? = nil, author: String? = nil, github: String? = nil,
                preview: String? = nil, localized: [String: GalleryText]? = nil) {
        self.id = id
        self.name = name
        self.description = description
        self.category = category
        self.version = version
        self.file = file
        self.icon = icon
        self.size = size
        self.network = network
        self.changes = changes
        self.author = author
        self.github = github
        self.preview = preview
        self.localized = localized
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        description = try c.decode(String.self, forKey: .description)
        category = try c.decode(GalleryCategory.self, forKey: .category)
        group = try c.decodeIfPresent(String.self, forKey: .group)
        version = try c.decode(String.self, forKey: .version)
        file = try c.decode(String.self, forKey: .file)
        icon = try c.decode(String.self, forKey: .icon)
        size = try c.decode([Int].self, forKey: .size)
        network = try c.decode(Bool.self, forKey: .network)
        changes = try c.decodeIfPresent(String.self, forKey: .changes)
        author = try c.decodeIfPresent(String.self, forKey: .author)
        github = try c.decodeIfPresent(String.self, forKey: .github)
        preview = try c.decodeIfPresent(String.self, forKey: .preview)
        platform = try c.decodeIfPresent(String.self, forKey: .platform)
        // Tradução malformada não tira o widget da lista: só fica em português.
        localized = try? c.decodeIfPresent([String: GalleryText].self, forKey: .localized)
    }

    /// Com nome, descrição e novidades no idioma (código de `AppLocalization`), quando o index traz.
    public func translated(to language: String) -> GalleryEntry {
        guard let text = localized?[language] else { return self }
        var copy = self
        copy.name = text.name ?? name
        copy.description = text.description ?? description
        copy.changes = text.changes ?? changes
        return copy
    }

    /// Só nomes simples de arquivo: nada de pastas, `..` ou caminhos absolutos vindos da rede.
    public var isSafe: Bool {
        Self.isSafeName(file)
            && id.range(of: #"^[a-z0-9][a-z0-9-]{0,59}$"#, options: .regularExpression) != nil
            && file.lowercased().hasSuffix(".widget.vue") && AppVersion(version) != nil
    }

    /// Prévia só como `previews/<nome>.png`; qualquer outra coisa é ignorada (o widget continua na lista).
    static func safePreview(_ path: String?) -> String? {
        guard let path, path.range(of: #"^previews/[A-Za-z0-9][A-Za-z0-9._-]{0,99}\.png$"#, options: .regularExpression) != nil,
              !path.contains("..") else { return nil }
        return path
    }

    static func isSafeName(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$"#, options: .regularExpression) != nil && !name.contains("..")
    }

    /// Perfil do autor no GitHub, só com um usuário válido.
    public var authorURL: URL? { GitHubProfile.url(from: github) }

    public var columns: Int { size.first ?? 1 }
    public var rows: Int { size.count > 1 ? size[1] : 1 }
}

/// O `index.json`: entradas inválidas, de outro sistema ou com categoria desconhecida são puladas, não derrubam a lista.
public struct GalleryIndex: Equatable {
    public var widgets: [GalleryEntry]

    public init(widgets: [GalleryEntry]) {
        self.widgets = widgets
    }

    public static func decode(_ data: Data) throws -> GalleryIndex {
        struct Raw: Decodable { var widgets: [Lenient] }
        struct Lenient: Decodable {
            var entry: GalleryEntry?
            init(from decoder: Decoder) throws { entry = try? GalleryEntry(from: decoder) }
        }
        let raw = try JSONDecoder().decode(Raw.self, from: data)
        var seen = Set<String>()
        let entries = raw.widgets.compactMap(\.entry).filter { $0.isSafe && WidgetPlatform.runsHere($0.platform) && seen.insert($0.id).inserted }.map { entry -> GalleryEntry in
            var clean = entry
            clean.preview = GalleryEntry.safePreview(entry.preview)
            return clean
        }
        return GalleryIndex(widgets: entries)
    }
}

/// O que o app lembra de um widget instalado da galeria.
public struct GalleryInstall: Codable, Equatable {
    public var id: String
    public var version: String
    /// Nome do arquivo na pasta de widgets.
    public var file: String
    /// SHA-256 do arquivo como foi instalado: diferente do atual = a pessoa editou.
    public var sha256: String
    /// Versão que a pessoa pediu para não avisar.
    public var skippedVersion: String?

    public init(id: String, version: String, file: String, sha256: String, skippedVersion: String? = nil) {
        self.id = id
        self.version = version
        self.file = file
        self.sha256 = sha256
        self.skippedVersion = skippedVersion
    }
}

public enum GalleryStatus: Equatable {
    case notInstalled
    /// Em dia (ou a versão nova foi dispensada). `edited`: o arquivo mudou desde a instalação.
    case installed(edited: Bool)
    case updateAvailable(edited: Bool)

    public var isInstalled: Bool { self != .notInstalled }
    public var hasUpdate: Bool { if case .updateAvailable = self { return true } else { return false } }
    public var isEdited: Bool {
        switch self {
        case .notInstalled: return false
        case .installed(let edited), .updateAvailable(let edited): return edited
        }
    }
}

public enum GalleryPolicy {
    /// `currentHash`: SHA-256 do arquivo na pasta agora (nil = apagado ou sem registro).
    public static func status(of entry: GalleryEntry, install: GalleryInstall?, currentHash: String?) -> GalleryStatus {
        guard let install, let currentHash else { return .notInstalled }
        let edited = currentHash != install.sha256
        guard let available = AppVersion(entry.version), let installed = AppVersion(install.version),
              available > installed, install.skippedVersion != entry.version else {
            return .installed(edited: edited)
        }
        return .updateAvailable(edited: edited)
    }

    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Filtro da lista: categoria (nil = todas), só instalados, e busca no nome e na descrição.
    public static func filter(_ entries: [GalleryEntry], category: GalleryCategory?, installedOnly: Bool,
                              query: String, status: (GalleryEntry) -> GalleryStatus) -> [GalleryEntry] {
        let words = query.split(separator: " ").map { $0.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }
        return entries.filter { entry in
            if let category, entry.category != category { return false }
            if installedOnly && !status(entry).isInstalled { return false }
            guard !words.isEmpty else { return true }
            let haystack = "\(entry.name) \(entry.description)".folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            return words.allSatisfy { haystack.contains($0) }
        }
    }
}

/// "Baixar todos": a fila dos widgets que faltam, um de cada vez, e o que já aconteceu com ela.
public struct GalleryBulkInstall: Equatable {
    public let total: Int
    public private(set) var installed = 0
    /// Nomes dos que não deram certo (a fila segue sem eles).
    public private(set) var failed: [String] = []
    /// Por que parou antes do fim (sem conexão, por exemplo).
    public private(set) var stopReason: String?
    public private(set) var cancelled = false
    private var pending: [GalleryEntry]

    /// Só entram os que não estão instalados: os outros (inclusive os editados pela pessoa) não são tocados.
    public init(entries: [GalleryEntry], status: (GalleryEntry) -> GalleryStatus) {
        pending = entries.filter { !status($0).isInstalled }
        total = pending.count
    }

    public var processed: Int { installed + failed.count }
    public var isFinished: Bool { pending.isEmpty || cancelled || stopReason != nil }

    /// O próximo da fila (nil = acabou, foi cancelada ou parou).
    public mutating func next() -> GalleryEntry? { isFinished ? nil : pending.removeFirst() }

    public mutating func succeeded() { installed += 1 }
    public mutating func failed(_ entry: GalleryEntry) { failed.append(entry.name) }
    public mutating func stop(reason: String) { stopReason = reason }
    public mutating func cancel() { cancelled = true }
}

/// Registro dos instalados, no UserDefaults do app (chave `galleryInstalls`).
public final class GalleryInstalls {
    static let key = "galleryInstalls"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var all: [String: GalleryInstall] {
        guard let data = defaults.data(forKey: Self.key),
              let list = try? JSONDecoder().decode([GalleryInstall].self, from: data) else { return [:] }
        return Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
    }

    public func install(for id: String) -> GalleryInstall? { all[id] }

    /// Pelo arquivo na pasta de widgets (para os selos da Biblioteca).
    public func install(forFile file: String) -> GalleryInstall? {
        all.values.first { $0.file == file }
    }

    public func save(_ install: GalleryInstall) {
        var current = all
        current[install.id] = install
        write(current)
    }

    public func remove(_ id: String) {
        var current = all
        current[id] = nil
        write(current)
    }

    /// Restauração de backup: o registro passa a ser exatamente este.
    public func replace(with installs: [GalleryInstall]) {
        write(Dictionary(installs.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last }))
    }

    private func write(_ installs: [String: GalleryInstall]) {
        let list = installs.values.sorted { $0.id < $1.id }
        if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: Self.key) }
    }
}
