import Foundation

/// Um tema: papel de parede, widgets e posições num arquivo `.deskwebtheme` (JSON), igual no Mac e no Windows.
/// Nunca leva contas, chaves, textos, cidade, URLs nem caminhos deste computador.
public struct Theme: Codable, Equatable {
    public static let fileExtension = "deskwebtheme"
    /// Soma das fotos e dos vídeos que cabem num arquivo.
    public static let mediaLimit = 100 << 20
    static let fileLimit = 200 << 20
    static let widgetLimit = 60
    static let format = "deskweb-theme"
    static let version = 1

    public struct Scene: Codable, Equatable {
        public var id: String
        public var options: [String: WallpaperOptionValue]
    }

    /// Foto ou vídeo dentro do arquivo (base64). O nome é nosso: o original pode dizer algo de quem fez.
    public struct Media: Codable, Equatable {
        public var name: String
        public var data: Data

        public init(name: String, data: Data) {
            self.name = name
            self.data = data
        }
    }

    public enum Failure: LocalizedError, Equatable {
        case notATheme, newer, tooBig

        public var errorDescription: String? {
            switch self {
            case .notATheme: return String(localized: "Este arquivo não é um tema do DeskWeb.", bundle: .ui)
            case .newer: return String(localized: "Este tema foi feito numa versão mais nova do DeskWeb. Atualize o app para abrir.", bundle: .ui)
            case .tooBig: return String(localized: "O tema é grande demais.", bundle: .ui)
            }
        }
    }

    public var name: String
    public var author: String
    public var symbol: ProfileSymbol
    public var color: ProfileColor
    public var wallpaper: Scene?
    /// A mesma disposição em todas as telas; cada uma ajusta à própria grade.
    public var layout: ScreenWidgets
    /// Código dos widgets e papéis de parede que não são da Galeria, pelo nome do arquivo.
    public var widgetFiles: [String: String]
    public var wallpaperFiles: [String: String]
    public var media: [Media]

    private enum CodingKeys: String, CodingKey {
        case format, version, name, author, symbol, color, wallpaper, layout, widgetFiles, wallpaperFiles, media
    }

    public init(name: String, author: String = "", symbol: ProfileSymbol = .star, color: ProfileColor = .blue, wallpaper: Scene? = nil,
                layout: ScreenWidgets = ScreenWidgets(), widgetFiles: [String: String] = [:], wallpaperFiles: [String: String] = [:],
                media: [Media] = []) {
        self.name = name
        self.author = author
        self.symbol = symbol
        self.color = color
        self.wallpaper = wallpaper
        self.layout = layout
        self.widgetFiles = widgetFiles
        self.wallpaperFiles = wallpaperFiles
        self.media = media
    }

    // MARK: - Arquivo

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard try c.decode(String.self, forKey: .format) == Self.format else { throw Failure.notATheme }
        guard try c.decode(Int.self, forKey: .version) <= Self.version else { throw Failure.newer }
        let text = { (key: CodingKeys) in
            String(((try? c.decode(String.self, forKey: key)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        }
        var layout = try c.decode(ScreenWidgets.self, forKey: .layout)
        layout.widgets = Array(layout.widgets.filter { $0.widget.hasPrefix(LibraryWidget.prefix) }.prefix(Self.widgetLimit))
        let safe = { (key: CodingKeys, suffix: String) in
            ((try? c.decode([String: String].self, forKey: key)) ?? [:]).filter { GalleryEntry.isSafeName($0.key) && $0.key.hasSuffix(".\(suffix)") }
        }
        self.init(name: text(.name), author: text(.author),
                  symbol: (try? c.decode(ProfileSymbol.self, forKey: .symbol)) ?? .star,
                  color: (try? c.decode(ProfileColor.self, forKey: .color)) ?? .blue,
                  wallpaper: try c.decodeIfPresent(Scene.self, forKey: .wallpaper), layout: layout,
                  widgetFiles: safe(.widgetFiles, WidgetLibrary.fileExtension),
                  wallpaperFiles: safe(.wallpaperFiles, WallpaperLibrary.fileExtension),
                  media: ((try? c.decode([Media].self, forKey: .media)) ?? []).filter { MediaFiles.isMedia($0.name) })
        guard !name.isEmpty else { throw Failure.notATheme }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.format, forKey: .format)
        try c.encode(Self.version, forKey: .version)
        try c.encode(name, forKey: .name)
        try c.encode(author, forKey: .author)
        try c.encode(symbol, forKey: .symbol)
        try c.encode(color, forKey: .color)
        try c.encodeIfPresent(wallpaper, forKey: .wallpaper)
        try c.encode(layout, forKey: .layout)
        if !widgetFiles.isEmpty { try c.encode(widgetFiles, forKey: .widgetFiles) }
        if !wallpaperFiles.isEmpty { try c.encode(wallpaperFiles, forKey: .wallpaperFiles) }
        if !media.isEmpty { try c.encode(media, forKey: .media) }
    }

    public static func read(_ url: URL) throws -> Theme {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= fileLimit else { throw Failure.tooBig }
        return try parse(Data(contentsOf: url))
    }

    public static func parse(_ data: Data) throws -> Theme {
        do {
            return try JSONDecoder().decode(Theme.self, from: data)
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure.notATheme
        }
    }

    public func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    // MARK: - Compartilhar

    /// O tema da mesa: `page` e `layout` de um perfil. `isFromGallery` diz quais arquivos quem recebe pode baixar da Galeria;
    /// dos outros vai o código. Widget apagado, com erro ou atalho de app e pasta fica de fora.
    public static func share(name: String, author: String, profile: Profile, layout: ScreenWidgets, wallpaper: LibraryWallpaper?,
                             widgets: [LibraryWidget], isFromGallery: (URL) -> Bool, media: [Media]) throws -> Theme {
        guard media.reduce(0, { $0 + $1.data.count }) <= mediaLimit else { throw Failure.tooBig }
        var theme = Theme(name: name, author: author, symbol: profile.symbol, color: profile.color, layout: layout, media: media)
        theme.layout.widgets = try layout.widgets.compactMap { item in
            guard let widget = widgets.first(where: { $0.id == item.widget }), let manifest = widget.compiled?.manifest else { return nil }
            if !isFromGallery(widget.file) { theme.widgetFiles[widget.fileName] = try String(contentsOf: widget.file, encoding: .utf8) }
            var item = item
            item.options = item.options.map(manifest.shareable)
            return item
        }
        if let wallpaper, let manifest = wallpaper.compiled?.manifest {
            theme.wallpaper = Scene(id: wallpaper.id, options: manifest.shareable(profile.page.wallpaperOptions ?? [:]))
            if !isFromGallery(wallpaper.file) {
                theme.wallpaperFiles[wallpaper.fileName] = try String(contentsOf: wallpaper.file, encoding: .utf8)
            }
        }
        return theme
    }

    // MARK: - Usar

    /// Troca o nome dos arquivos que entraram com outro (`de.widget.vue` → `de-2.widget.vue`).
    public func renaming(widgets: [String: String], wallpapers: [String: String]) -> Theme {
        var copy = self
        copy.layout.widgets = layout.widgets.map { item in
            var item = item
            if let new = widgets[item.widget] { item.widget = new }
            return item
        }
        if let id = wallpaper?.id, let new = wallpapers[id] { copy.wallpaper?.id = new }
        return copy
    }

    /// Perfil com o tema em todas as `screens`. `base` é a página de agora: dela ficam a cidade e o que o tema não decide.
    /// O que não há neste Mac fica de fora. As opções passam pelo mesmo filtro da exportação: um arquivo recebido não escolhe
    /// caminhos nem para onde vão as chamadas com as contas daqui.
    public func profile(id: String, base: PageSettings, screens: [String], wallpaper: WallpaperManifest?,
                        widgets: [String: WidgetManifest], mediaFolder: String?) -> Profile {
        var page = base
        if let scene = self.wallpaper, let manifest = wallpaper {
            page.wallpaperId = scene.id
            var options = (base.wallpaperOptions ?? [:]).filter { $0.value.city != nil }
            options.merge(manifest.shareable(scene.options)) { _, new in new }
            for spec in manifest.options where spec.type == .media { options[spec.key] = .list(mediaFolder.map { [$0] } ?? []) }
            page.wallpaperOptions = options
        }
        let items = layout.widgets.filter { widgets[$0.widget] != nil }
        let layers = screens.map { screen -> (String, ScreenWidgets) in
            var layer = layout
            layer.widgets = items.map { item in
                WidgetPlacement(widget: item.widget, x: item.x, y: item.y, w: item.w, h: item.h,
                                options: item.options.flatMap { widgets[item.widget]?.shareable($0) })
            }
            return (screen, layer)
        }
        return Profile(id: id, name: name, symbol: symbol, color: color, page: page, widgets: Dictionary(uniqueKeysWithValues: layers))
    }
}

extension WidgetManifest {
    /// Só escolhas de aparência. Texto fica de fora sempre: é onde estão chaves, endereços, contas e o que a pessoa escreveu.
    func shareable(_ options: [String: WidgetOptionValue]) -> [String: WidgetOptionValue] {
        let kinds: [WidgetOptionType] = [.number, .toggle, .choice, .color]
        return self.options.filter { kinds.contains($0.type) }.reduce(into: [:]) { result, spec in
            if let value = options[spec.key] { result[spec.key] = spec.resolve(value) }
        }
    }
}

extension WallpaperManifest {
    /// Só escolhas de aparência: sem texto, cidade nem caminhos de fotos.
    func shareable(_ options: [String: WallpaperOptionValue]) -> [String: WallpaperOptionValue] {
        let kinds: [WallpaperOptionType] = [.toggle, .number, .range, .select, .multiselect, .color]
        let resolved = resolve(options)
        return self.options.filter { kinds.contains($0.type) && options[$0.key] != nil }.reduce(into: [:]) { $0[$1.key] = resolved[$1.key] }
    }
}

/// Temas recebidos (`~/Library/Application Support/DeskWeb/temas`): o arquivo sem as fotos, que ficam numa pasta com o mesmo nome.
public struct ThemeStore {
    public let folder: URL
    public init(folder: URL) { self.folder = folder }

    public struct Item: Equatable, Identifiable {
        /// Nome do arquivo, sem a extensão.
        public var id: String
        public var theme: Theme
    }

    public func items() -> [Item] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] // ainda sem a pasta
        return files.filter { $0.pathExtension == Theme.fileExtension }.sorted { $0.path < $1.path }.compactMap { file in
            (try? Theme.read(file)).map { Item(id: file.deletingPathExtension().lastPathComponent, theme: $0) }
        }
    }

    public func add(_ theme: Theme) throws -> Item {
        let slug = WidgetLibrary.slug(theme.name)
        let id = ([slug] + (2...999).map { "\(slug)-\($0)" }).first { !FileManager.default.fileExists(atPath: file($0).path) } ?? UUID().uuidString
        var light = theme
        light.media = []
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if !theme.media.isEmpty {
            let target = folder.appendingPathComponent(id)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            for (index, media) in theme.media.enumerated() {
                let name = String(format: "%04d.%@", index + 1, (media.name as NSString).pathExtension.lowercased())
                try media.data.write(to: target.appendingPathComponent(name), options: .atomic)
            }
        }
        try light.data().write(to: file(id), options: .atomic)
        return Item(id: id, theme: light)
    }

    /// Pasta das fotos que vieram no tema.
    public func media(of id: String) -> String? {
        let path = folder.appendingPathComponent(id).path
        return MediaFiles.isFolder(path) ? path : nil
    }

    /// `keepsMedia`: um perfil ainda mostra as fotos dele.
    public func delete(_ id: String, keepsMedia: Bool) throws {
        try FileManager.default.removeItem(at: file(id))
        if !keepsMedia, let media = media(of: id) { try FileManager.default.removeItem(atPath: media) }
    }

    private func file(_ id: String) -> URL { folder.appendingPathComponent("\(id).\(Theme.fileExtension)") }
}
