import AppKit
import DeskWebCore
import UniformTypeIdentifiers

/// Ajustes › Temas: usar um tema pronto ou recebido (vira um perfil) e compartilhar a mesa num arquivo.
final class ThemesController: ObservableObject {
    struct Choice: Identifiable, Equatable {
        /// Pronto: o nome do arquivo no app. Recebido: `r-` e o nome do arquivo na pasta de temas. nil: aberto e ainda não guardado.
        var key: String?
        var theme: Theme
        var isBuiltIn: Bool { key != nil && key?.hasPrefix("r-") == false }
        var profileID: String? { key.map { "theme-\($0)" } }
        var id: String { key ?? "novo" }
    }

    struct Notice: Equatable {
        var text: String
        /// Perfil de antes, para voltar.
        var previous: String?
    }

    @Published private(set) var builtIn: [Choice] = []
    @Published private(set) var received: [Choice] = []
    @Published private(set) var activeProfile: String
    /// O tema aberto na folha de confirmação.
    @Published var reviewing: Choice?
    @Published var isSharing = false
    @Published private(set) var isWorking = false
    @Published private(set) var notice: Notice?
    @Published var error: String?

    let store: ScreenStore
    private let manager: WallpaperManager
    private let themes = ThemeStore(folder: WidgetLibrary.defaultFolder.deletingLastPathComponent().appendingPathComponent("temas"))
    private var observer: NSObjectProtocol?

    private static let contentType = UTType("me.fwahl.deskweb.theme") ?? UTType(filenameExtension: Theme.fileExtension) ?? .json

    init(store: ScreenStore, manager: WallpaperManager) {
        self.store = store
        self.manager = manager
        activeProfile = store.activeProfileID
        let folder = Bundle.main.url(forResource: "themes", withExtension: nil)
        let names = ["minimalista": String(localized: "Minimalista", bundle: .ui), "foco": String(localized: "Foco", bundle: .ui)]
        builtIn = ["dev", "minimalista", "foco"].compactMap { key in
            guard let file = folder?.appendingPathComponent("\(key).\(Theme.fileExtension)"), var theme = try? Theme.read(file) else { return nil }
            theme.name = names[key] ?? theme.name
            return Choice(key: key, theme: theme)
        }
        reload()
        observer = NotificationCenter.default.addObserver(forName: .deskwebProfilesChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.activeProfile = self.store.activeProfileID
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private func reload() { received = themes.items().map { Choice(key: "r-\($0.id)", theme: $0.theme) } }

    // MARK: - Mostrar

    func previewURL(_ theme: Theme) -> URL? {
        theme.wallpaper.flatMap { manager.wallpaperGallery.entry(id: $0.id) }.flatMap(manager.wallpaperGallery.previewURL)
    }

    /// Nome do papel de parede e dos widgets, sem repetir.
    func contents(_ theme: Theme) -> [String] {
        let wallpaper = theme.wallpaper.map { scene in
            manager.wallpaperGallery.entry(id: scene.id)?.name ?? manager.wallpaperLibrary.wallpaper(id: scene.id)?.title ?? scene.id
        }
        var names = [wallpaper].compactMap { $0 }
        for item in theme.layout.widgets {
            let base = String(item.widget.dropFirst(LibraryWidget.prefix.count))
            let name = manager.library.widget(id: item.widget)?.title ?? manager.gallery.entry(id: base)?.name ?? base
            if !names.contains(name) { names.append(name) }
        }
        return names
    }

    /// Código que não é da Galeria e ainda não está neste Mac: só entra com o aceite da pessoa.
    func unknownFiles(_ theme: Theme) -> [(name: String, source: String)] {
        let widgets = theme.widgetFiles.filter { !Self.has($0.value, named: $0.key, in: manager.library.folder) }
        let scenes = theme.wallpaperFiles.filter { !Self.has($0.value, named: $0.key, in: manager.wallpaperLibrary.folder) }
        return (widgets.map { ($0.key, $0.value) } + scenes.map { ($0.key, $0.value) }).sorted { $0.0 < $1.0 }
    }

    private static func has(_ source: String, named name: String, in folder: URL) -> Bool {
        (try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) == source
    }

    // MARK: - Abrir e usar

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [Self.contentType]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    func open(_ url: URL) {
        error = nil
        isWorking = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in // com fotos, o arquivo pode ter 100 MB
            let result = Result { try Theme.read(url) }
            DispatchQueue.main.async {
                self?.isWorking = false
                switch result {
                case .success(let theme): self?.reviewing = Choice(key: nil, theme: theme)
                case .failure(let failure): self?.error = failure.localizedDescription
                }
            }
        }
    }

    /// Guarda em Recebidos, se ainda não está. Devolve o item guardado.
    @discardableResult
    func keep(_ choice: Choice) -> Choice? {
        guard choice.key == nil else { return choice }
        do {
            let item = try themes.add(choice.theme)
            reload()
            return Choice(key: "r-\(item.id)", theme: item.theme)
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    func delete(_ choice: Choice) {
        guard let key = choice.key, !choice.isBuiltIn else { return }
        let id = String(key.dropFirst(2))
        let media = themes.media(of: id)
        let inUse = store.profiles.contains { profile in
            (profile.page.wallpaperOptions ?? [:]).values.contains { value in media.map { value.list?.contains($0) == true } ?? false }
        }
        do {
            try themes.delete(id, keepsMedia: inUse)
        } catch {
            self.error = error.localizedDescription
        }
        reload()
    }

    /// Põe o tema em uso num perfil só dele. `accepted`: arquivos de fora da Galeria que a pessoa quis incluir.
    /// `completion` recebe o que ficou de fora; não é chamada quando dá erro.
    func use(_ choice: Choice, accepted: Set<String>, completion: (([String]) -> Void)? = nil) {
        guard let choice = keep(choice), let profileID = choice.profileID else { return }
        error = nil
        let previous = store.activeProfileID
        if store.profile(profileID) != nil { // já usado: volta como a pessoa deixou
            manager.activateProfile(profileID)
            finished(choice.theme, previous: previous, missing: [])
            completion?([])
            return
        }
        let theme: Theme
        do {
            theme = try installFiles(of: choice.theme, accepted: accepted)
        } catch {
            self.error = error.localizedDescription
            return
        }
        isWorking = true
        manager.installFromGallery(widgets: theme.layout.widgets.map(\.widget), wallpaper: theme.wallpaper?.id) { [weak self] in
            guard let self else { return }
            self.isWorking = false
            let media = choice.isBuiltIn ? nil : self.themes.media(of: String((choice.key ?? "").dropFirst(2)))
            var manifests: [String: WidgetManifest] = [:]
            for item in theme.layout.widgets { manifests[item.widget] = self.manager.library.widget(id: item.widget)?.compiled?.manifest }
            let wallpaper = theme.wallpaper.flatMap { self.manager.wallpaperLibrary.wallpaper(id: $0.id) }
            let screens = Set(self.manager.connected.map(\.id)).union(self.store.records().keys)
            self.store.addProfile(theme.profile(id: profileID, base: self.store.pageSettings, screens: Array(screens),
                                                wallpaper: wallpaper?.compiled?.manifest, widgets: manifests, mediaFolder: media))
            self.manager.activateProfile(profileID)
            var missing = Set(theme.layout.widgets.map(\.widget)).subtracting(manifests.keys).map { String($0.dropFirst(LibraryWidget.prefix.count)) }
            if let id = theme.wallpaper?.id, wallpaper?.compiled == nil { missing.append(id) }
            self.finished(theme, previous: previous, missing: missing.sorted())
            completion?(missing.sorted())
        }
    }

    private func finished(_ theme: Theme, previous: String, missing: [String]) {
        var text = String(localized: "O tema “\(theme.name)” está em uso, num perfil com o nome dele.", bundle: .ui)
        if !missing.isEmpty {
            text += " " + String(localized: "Ficou de fora, por não estar neste computador nem na Galeria: \(missing.joined(separator: ", ")).", bundle: .ui)
        }
        notice = Notice(text: text, previous: previous == store.activeProfileID ? nil : previous)
    }

    func goBack() {
        guard let previous = notice?.previous else { return }
        manager.activateProfile(previous)
        notice = nil
    }

    /// Grava os arquivos aceitos, sem passar por cima de outro com o mesmo nome.
    private func installFiles(of theme: Theme, accepted: Set<String>) throws -> Theme {
        var widgets: [String: String] = [:], scenes: [String: String] = [:]
        for (name, source) in theme.widgetFiles where accepted.contains(name) && !Self.has(source, named: name, in: manager.library.folder) {
            let base = WidgetLibrary.baseName(of: URL(fileURLWithPath: name))
            let target = manager.library.uniqueFile(for: WidgetLibrary.slug(base))
            try source.write(to: target, atomically: true, encoding: .utf8)
            widgets[LibraryWidget.prefix + base] = LibraryWidget.prefix + WidgetLibrary.baseName(of: target)
        }
        for (name, source) in theme.wallpaperFiles where accepted.contains(name) && !Self.has(source, named: name, in: manager.wallpaperLibrary.folder) {
            let base = String(name.dropLast(WallpaperLibrary.fileExtension.count + 1))
            let slug = WidgetLibrary.slug(base)
            let names = [slug] + (2...999).map { "\(slug)-\($0)" }
            let folder = manager.wallpaperLibrary.folder
            let free = names.first { !FileManager.default.fileExists(atPath: folder.appendingPathComponent("\($0).\(WallpaperLibrary.fileExtension)").path) }
            guard let free else { continue }
            try source.write(to: folder.appendingPathComponent("\(free).\(WallpaperLibrary.fileExtension)"), atomically: true, encoding: .utf8)
            scenes[base] = free
        }
        if !widgets.isEmpty { manager.reloadLibrary() }
        if !scenes.isEmpty { manager.reloadWallpaperLibrary() }
        // O que a pessoa não aceitou não pode virar outro widget daqui que só tem o mesmo nome.
        var theme = theme
        let refused = unknownFiles(theme).map(\.name).filter { !accepted.contains($0) }
        theme.layout.widgets.removeAll { refused.contains("\($0.widget.dropFirst(LibraryWidget.prefix.count)).\(WidgetLibrary.fileExtension)") }
        if let id = theme.wallpaper?.id, refused.contains("\(id).\(WallpaperLibrary.fileExtension)") { theme.wallpaper = nil }
        return theme.renaming(widgets: widgets, wallpapers: scenes)
    }

    // MARK: - Compartilhar

    /// A mesa que vai no arquivo: a da primeira tela sem URL própria.
    private var sharedScreen: String? { (manager.connected.first { store.effectiveURL(for: $0.id) == nil } ?? manager.connected.first)?.id }

    /// O que a mesa tem de fotos e vídeos.
    var sharedMedia: [String] {
        let page = store.pageSettings
        let manifest = page.wallpaperId.flatMap { manager.wallpaperLibrary.wallpaper(id: $0) }?.compiled?.manifest
        return MediaFiles.expand(manifest?.mediaSources(in: page.wallpaperOptions) ?? [])
    }

    func draft(name: String = "", author: String = "", media: [Theme.Media] = []) throws -> Theme {
        let page = store.pageSettings
        return try Theme.share(
            name: name, author: author, profile: store.activeProfile, layout: sharedScreen.map { store.widgets(for: $0) } ?? ScreenWidgets(),
            wallpaper: page.wallpaperId.flatMap { manager.wallpaperLibrary.wallpaper(id: $0) }, widgets: manager.library.widgets,
            isFromGallery: { [manager] file in
                let installs = Array(manager.gallery.installs.all.values) + Array(manager.wallpaperGallery.installs.all.values)
                guard let data = try? Data(contentsOf: file) else { return false }
                return installs.contains { $0.file == file.lastPathComponent && $0.sha256 == GalleryPolicy.sha256(data) }
            },
            media: media
        )
    }

    func share(name: String, author: String, includesMedia: Bool) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Self.contentType]
        panel.nameFieldStringValue = "\(WidgetLibrary.slug(name)).\(Theme.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        error = nil
        isWorking = true
        let paths = includesMedia ? sharedMedia : []
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let media = Result { try Self.load(paths) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isWorking = false
                do {
                    try self.draft(name: name, author: author, media: media.get()).data().write(to: url, options: .atomic)
                    self.isSharing = false
                    self.notice = Notice(text: String(localized: "Tema salvo em “\(url.lastPathComponent)”. Quem receber abre com dois cliques.", bundle: .ui))
                } catch {
                    self.error = error.localizedDescription
                }
            }
        }
    }

    private static func load(_ paths: [String]) throws -> [Theme.Media] {
        var total = 0
        return try paths.enumerated().map { index, path in
            total += (try FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
            guard total <= Theme.mediaLimit else { throw Theme.Failure.tooBig }
            return Theme.Media(name: "\(index + 1).\((path as NSString).pathExtension.lowercased())", data: try Data(contentsOf: URL(fileURLWithPath: path)))
        }
    }
}
