import Foundation

/// Um papel de parede da Galeria, como está no `wallpapers/index.json` do repositório.
public struct WallpaperGalleryEntry: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var description: String
    public var category: WallpaperCategory
    public var version: String
    /// Arquivo dentro de `wallpapers/` (ex.: "ceu-estacao.wallpaper.vue").
    public var file: String
    /// SF Symbol
    public var icon: String
    public var network: Bool
    public var interactive: Bool
    public var capabilities: [WallpaperCapability]
    /// Serve para a tela de bloqueio (o manifesto tem `lockScreen`).
    public var lockScreen: Bool
    public var changes: String?
    public var author: String?
    public var github: String?
    public var preview: String?
    public var localized: [String: GalleryText]?

    public init(id: String, name: String, description: String, category: WallpaperCategory, version: String,
                file: String, icon: String = "photo", network: Bool = false, interactive: Bool = false,
                capabilities: [WallpaperCapability] = [], lockScreen: Bool = false, changes: String? = nil, author: String? = nil,
                github: String? = nil, preview: String? = nil, localized: [String: GalleryText]? = nil) {
        self.id = id
        self.name = name
        self.description = description
        self.category = category
        self.version = version
        self.file = file
        self.icon = icon
        self.network = network
        self.interactive = interactive
        self.capabilities = capabilities
        self.lockScreen = lockScreen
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
        description = try c.decodeIfPresent(String.self, forKey: .description) ?? ""
        category = try c.decode(WallpaperCategory.self, forKey: .category)
        version = try c.decode(String.self, forKey: .version)
        file = try c.decode(String.self, forKey: .file)
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "photo"
        network = try c.decodeIfPresent(Bool.self, forKey: .network) ?? false
        interactive = try c.decodeIfPresent(Bool.self, forKey: .interactive) ?? false
        capabilities = try c.decodeIfPresent([WallpaperCapability].self, forKey: .capabilities) ?? []
        lockScreen = try c.decodeIfPresent(Bool.self, forKey: .lockScreen) ?? false
        changes = try c.decodeIfPresent(String.self, forKey: .changes)
        author = try c.decodeIfPresent(String.self, forKey: .author)
        github = try c.decodeIfPresent(String.self, forKey: .github)
        preview = try c.decodeIfPresent(String.self, forKey: .preview)
        localized = try? c.decodeIfPresent([String: GalleryText].self, forKey: .localized)
    }

    /// Com nome, descrição e novidades no idioma (código de `AppLocalization`), quando o index traz.
    public func translated(to language: String) -> WallpaperGalleryEntry {
        guard let text = localized?[language] else { return self }
        var copy = self
        copy.name = text.name ?? name
        copy.description = text.description ?? description
        copy.changes = text.changes ?? changes
        return copy
    }

    /// Só nomes simples de arquivo: nada de pastas, `..` ou caminhos absolutos vindos da rede.
    public var isSafe: Bool {
        GalleryEntry.isSafeName(file)
            && id.range(of: #"^[a-z0-9][a-z0-9-]{0,59}$"#, options: .regularExpression) != nil
            && file.lowercased().hasSuffix(".\(WallpaperLibrary.fileExtension)")
            && AppVersion(version) != nil
    }

    public var authorURL: URL? { GitHubProfile.url(from: github) }
}

/// O `wallpapers/index.json`: entradas inválidas ou com categoria desconhecida são puladas.
public struct WallpaperGalleryIndex: Equatable {
    public var wallpapers: [WallpaperGalleryEntry]

    public init(wallpapers: [WallpaperGalleryEntry]) {
        self.wallpapers = wallpapers
    }

    public static func decode(_ data: Data) throws -> WallpaperGalleryIndex {
        struct Raw: Decodable { var wallpapers: [Lenient] }
        struct Lenient: Decodable {
            var entry: WallpaperGalleryEntry?
            init(from decoder: Decoder) throws { entry = try? WallpaperGalleryEntry(from: decoder) }
        }
        let raw = try JSONDecoder().decode(Raw.self, from: data)
        var seen = Set<String>()
        let entries = raw.wallpapers.compactMap(\.entry)
            .filter { $0.isSafe && seen.insert($0.id).inserted }
            .map { entry -> WallpaperGalleryEntry in
                var clean = entry
                clean.preview = GalleryEntry.safePreview(entry.preview)
                return clean
            }
        return WallpaperGalleryIndex(wallpapers: entries)
    }
}

public enum WallpaperGalleryPolicy {
    public static func status(of entry: WallpaperGalleryEntry, install: GalleryInstall?, currentHash: String?) -> GalleryStatus {
        guard let install, let currentHash else { return .notInstalled }
        let edited = currentHash != install.sha256
        guard let available = AppVersion(entry.version), let installed = AppVersion(install.version),
              available > installed, install.skippedVersion != entry.version else {
            return .installed(edited: edited)
        }
        return .updateAvailable(edited: edited)
    }

    /// O que a atualização automática pode instalar sozinha: só versão nova de arquivo que não foi editado
    /// (editado pede escolha na Galeria) e que não foi dispensada.
    public static func automaticUpdates(_ entries: [WallpaperGalleryEntry], status: (WallpaperGalleryEntry) -> GalleryStatus) -> [WallpaperGalleryEntry] {
        entries.filter { status($0) == .updateAvailable(edited: false) }
    }

    public static func filter(_ entries: [WallpaperGalleryEntry], category: WallpaperCategory?, installedOnly: Bool,
                              query: String, status: (WallpaperGalleryEntry) -> GalleryStatus) -> [WallpaperGalleryEntry] {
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

/// Registra papéis de parede instalados da Galeria no UserDefaults (separado dos widgets).
public final class WallpaperGalleryInstalls {
    private let defaults: UserDefaults
    private let key = "wallpaperGallery.installs"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var all: [String: GalleryInstall] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: GalleryInstall].self, from: data) else { return [:] }
        return decoded
    }

    public func install(for id: String) -> GalleryInstall? { all[id] }
    public func install(forFile file: String) -> GalleryInstall? { all.values.first { $0.file == file } }

    public func record(_ install: GalleryInstall) {
        var map = all
        map[install.id] = install
        save(map)
    }

    public func remove(id: String) {
        var map = all
        map.removeValue(forKey: id)
        save(map)
    }

    public func skip(version: String, for id: String) {
        var map = all
        guard var current = map[id] else { return }
        current.skippedVersion = version
        map[id] = current
        save(map)
    }

    /// Restauração de backup: o registro passa a ser exatamente este.
    public func replace(with installs: [GalleryInstall]) {
        save(Dictionary(installs.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last }))
    }

    private func save(_ map: [String: GalleryInstall]) {
        if let data = try? JSONEncoder().encode(map) { defaults.set(data, forKey: key) }
    }
}
