import AppKit
import DeskWebCore

/// Estado editável da tela de ajustes. Nada é gravado até "Salvar".
final class SettingsModel: ObservableObject {
    struct ScreenRow: Identifiable, Equatable {
        let id: String
        let name: String
        var url: String
        var error: String?
    }

    @Published var defaultURL = ""
    @Published var defaultError: String?
    @Published var connected: [ScreenRow] = []
    @Published var saved: [ScreenRow] = []
    @Published var page = PageSettings()
    @Published var metrics = SystemSettings()
    /// "Usar a localização do Mac" (vale para todos os perfis).
    @Published var followsLocation = false
    @Published var contexts: [String: DeskContext] = [:]
    /// Widgets gravados por tela. Ao contrário do resto, mudam na hora (como ao arrastar na página).
    @Published private(set) var widgetLayers: [String: ScreenWidgets] = [:]
    @Published var widgetMessage: String?
    /// Widgets de arquivo (com o exemplo) e os modelos de "Novo widget".
    @Published private(set) var library: [LibraryWidget] = []
    @Published private(set) var templates: [WidgetTemplate] = []
    @Published private(set) var specs: [String: WidgetSpec] = [:]
    @Published private(set) var installedWallpapers: [LibraryWallpaper] = []
    private var widgetObserver: NSObjectProtocol?
    private var libraryObserver: NSObjectProtocol?
    private var wallpaperLibraryObserver: NSObjectProtocol?
    private var profilesObserver: NSObjectProtocol?
    private var pageObserver: NSObjectProtocol?
    private var backupObserver: NSObjectProtocol?
    /// Perfil que as seções Página padrão, Widgets e Telas e URLs mostram e gravam (pode não ser o ativo).
    @Published private(set) var editingProfile: String
    @Published private(set) var profiles: [Profile] = []
    @Published private(set) var activeProfile: String
    @Published var status: String?
    /// O idioma do app mudou: os Ajustes e o menu só mudam ao reabrir (as páginas já mudaram).
    @Published var pane: SettingsPane? = .wallpapers

    private let store: ScreenStore
    private let manager: WallpaperManager

    let updates: UpdateChecker
    /// Ajustes › Backup: criar e restaurar.
    let backup: BackupController
    let themes: ThemesController

    init(store: ScreenStore, manager: WallpaperManager, updates: UpdateChecker) {
        self.store = store
        self.manager = manager
        self.updates = updates
        backup = BackupController(manager: manager)
        themes = ThemesController(store: store, manager: manager)
        editingProfile = store.activeProfileID
        activeProfile = store.activeProfileID
        profiles = store.profiles
        widgetObserver = NotificationCenter.default.addObserver(forName: .deskwebWidgetsChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.widgetLayers = store.allWidgets(in: self.editingProfile)
            self.profiles = store.profiles
        }
        profilesObserver = NotificationCenter.default.addObserver(forName: .deskwebProfilesChanged, object: nil, queue: .main) { [weak self] _ in
            self?.profilesChanged()
        }
        pageObserver = NotificationCenter.default.addObserver(forName: .deskwebPageChanged, object: nil, queue: .main) { [weak self] _ in
            self?.pageChangedOutside()
        }
        libraryObserver = NotificationCenter.default.addObserver(forName: .deskwebWidgetLibraryChanged, object: nil, queue: .main) { [weak self] _ in
            self?.refreshLibrary()
        }
        wallpaperLibraryObserver = NotificationCenter.default.addObserver(forName: .deskwebWallpaperLibraryChanged, object: nil, queue: .main) { [weak self] _ in
            self?.refreshWallpaperLibrary()
        }
        backupObserver = NotificationCenter.default.addObserver(forName: .deskwebBackupRestored, object: nil, queue: .main) { [weak self] _ in
            self?.resetToActiveProfile()
        }
        refreshLibrary()
        refreshWallpaperLibrary()
    }

    deinit {
        for observer in [widgetObserver, libraryObserver, wallpaperLibraryObserver, profilesObserver, pageObserver, backupObserver].compactMap({ $0 }) { NotificationCenter.default.removeObserver(observer) }
    }

    /// Lê a configuração gravada, descartando o que não foi salvo.
    func reload() {
        if store.profile(editingProfile) == nil { editingProfile = store.activeProfileID }
        reloadAccounts()
        profiles = store.profiles
        activeProfile = store.activeProfileID
        defaultURL = store.defaultURL(in: editingProfile) ?? ""
        defaultError = nil
        page = store.pageSettings(in: editingProfile)
        metrics = store.systemSettings
        followsLocation = store.followsLocation
        contexts = manager.currentContexts()
        let records = store.records(in: editingProfile)
        let connectedIDs = Set(manager.connected.map(\.id))
        connected = manager.connected.map { ScreenRow(id: $0.id, name: $0.name, url: records[$0.id]?.url ?? "") }
        saved = records
            .filter { !connectedIDs.contains($0.key) }
            .map { ScreenRow(id: $0.key, name: $0.value.name, url: $0.value.url ?? "") }
            .sorted { $0.name < $1.name }
        status = nil
        widgetLayers = store.allWidgets(in: editingProfile)
        widgetMessage = nil
        desktopIcons = DesktopIcons.visible
        interactionPinned = manager.isInteractionPinned
    }

    var hasChanges: Bool {
        if defaultURL.trimmed != (store.defaultURL(in: editingProfile) ?? "") { return true }
        if page != store.pageSettings(in: editingProfile) { return true }
        if metrics != store.systemSettings { return true }
        if followsLocation != store.followsLocation { return true }
        return (connected + saved).contains { $0.url.trimmed != (store.record(for: $0.id, in: editingProfile)?.url ?? "") }
    }

    /// Valida tudo; só grava se não houver erro.
    func save() {
        defaultError = Self.validationError(defaultURL)
        connected = connected.map { var row = $0; row.error = Self.validationError(row.url); return row }
        saved = saved.map { var row = $0; row.error = Self.validationError(row.url); return row }

        let hasError = defaultError != nil || (connected + saved).contains { $0.error != nil }
        guard !hasError else {
            status = String(localized: "Corrija as URLs marcadas.", bundle: .ui)
            return
        }

        store.setDefaultURL(defaultURL, in: editingProfile)
        for row in connected + saved { store.setURL(row.url, for: row.id, in: editingProfile) }
        page.opacity = (page.opacity * 100).rounded() / 100 // grava em passos de 1%
        page.widgetOpacity = (page.widgetOpacity * 100).rounded() / 100
        store.setPageSettings(page, in: editingProfile)
        AppLanguagePreference.apply(page.formats) // troca o idioma de tudo na hora
        store.systemSettings = metrics
        store.followsLocation = followsLocation
        manager.applySystemSettings()
        manager.refreshContexts() // opacidade e `deskweb:change` nas páginas abertas
        manager.applyURLs()
        reload()
        status = String(localized: "Salvo.", bundle: .ui)
    }

    /// "Tela 1 · Mesa 2 de 6"
    func meta(for id: String) -> String {
        guard let context = contexts[id] else { return "" }
        var parts = [String(localized: "Tela \(context.screen.index)", bundle: .ui)]
        if let space = context.space {
            if space.fullscreen {
                parts.append(String(localized: "Tela cheia", bundle: .ui))
            } else if let index = space.index {
                if let count = space.count, count > 1 {
                    parts.append(String(localized: "Mesa \(index) de \(count)", bundle: .ui))
                } else {
                    parts.append(String(localized: "Mesa \(index)", bundle: .ui))
                }
            }
        }
        return parts.joined(separator: " · ")
    }

    var monitor: SystemMonitor { manager.monitor }
    var agenda: AgendaMonitor { manager.agenda }
    var nowPlaying: NowPlayingMonitor { manager.nowPlaying }
    var lab: LabServer { manager.lab }

    // MARK: - Contas

    /// Ajustes › Contas. Gravadas na hora (não esperam o Salvar dos outros ajustes).
    @Published private(set) var accounts: [Account] = []

    func reloadAccounts() {
        accounts = store.accounts
    }

    func saveAccount(_ account: Account) {
        store.saveAccount(account)
        reloadAccounts()
        manager.ntfy.reload()
        manager.refreshContexts() // os widgets montam links com o endereço da conta
    }

    func removeAccount(_ account: Account) {
        store.removeAccount(id: account.id)
        reloadAccounts()
        manager.ntfy.reload()
        manager.refreshContexts()
    }

    func accountUsage(_ account: Account) -> Int {
        store.accountUsage(account.id)
    }

    func testAccount(_ account: Account, completion: @escaping (AccountsClient.TestResult) -> Void) {
        manager.accounts.test(account, completion: completion)
    }
    var weather: WeatherMonitor { manager.weather }
    var location: LocationMonitor { manager.location }
    var energy: EnergyController { manager.energy }
    var lockScreen: LockScreenController { manager.lockScreen }
    var gallery: GalleryService { manager.gallery }
    var wallpaperGallery: WallpaperGalleryService { manager.wallpaperGallery }
    var agents: AgentsController { manager.agents }
    var ntfy: NtfyController { manager.ntfy }
    /// Widget da galeria a abrir em detalhe (vindo da Biblioteca, "Ver na galeria").
    @Published var galleryFocus: String?
    /// Clima ligado nos ajustes salvos (o que o monitor está seguindo).
    var savedWeather: Bool { store.pageSettings.weather }

    // MARK: - Perfis

    var isEditingActiveProfile: Bool { editingProfile == activeProfile }

    func profile(_ id: String) -> Profile? {
        profiles.first { $0.id == id }
    }

    /// Ao abrir os Ajustes: volta a mostrar o perfil ativo e relê tudo (descarta o que não foi salvo, como antes).
    func resetToActiveProfile() {
        editingProfile = store.activeProfileID
        reload()
    }

    /// Mostra outro perfil nas seções. Com alterações não salvas, não troca (a barra pede Salvar ou Reverter).
    func editProfile(_ id: String) {
        guard id != editingProfile, store.profile(id) != nil, !hasChanges else { return }
        editingProfile = id
        reload()
    }

    func activateProfile(_ id: String) {
        manager.activateProfile(id) // avisa por notificação; profilesChanged atualiza o resto
    }

    // MARK: - Troca automática de perfil e reuniões (gravam na hora, como nome e ícone)

    var automation: ProfileAutomationController { manager.automation }
    var agendaMonitor: AgendaMonitor { manager.agenda }
    /// Regras de Wi-Fi e de horário (Ajustes › Perfis › Trocar o perfil sozinho).
    var schedule: ProfileSchedule { store.schedule }

    func updateSchedule(_ plan: ProfileSchedule) {
        guard plan != store.schedule else { return }
        store.schedule = plan
        automationChanged()
    }

    func updateMeeting(_ id: String, _ meeting: MeetingSettings) {
        store.updateProfile(id) { $0.meeting = meeting }
        profiles = store.profiles
        automationChanged()
    }

    /// A agenda pode passar a ser lida (reuniões, feriados) e a decisão é refeita na hora.
    private func automationChanged() {
        objectWillChange.send()
        manager.applySystemSettings()
        manager.automation.configure()
    }

    @discardableResult
    func createProfile(name: String, symbol: ProfileSymbol, color: ProfileColor, copying source: String?, activate: Bool) -> Profile {
        let created = store.createProfile(name: Self.profileName(name), symbol: symbol, color: color, copying: source)
        if activate { manager.activateProfile(created.id) }
        NotificationCenter.default.post(name: .deskwebProfilesChanged, object: nil)
        return created
    }

    /// Nome, ícone e cor valem na hora (não esperam o Salvar).
    func updateProfile(_ id: String, name: String? = nil, symbol: ProfileSymbol? = nil, color: ProfileColor? = nil) {
        store.updateProfile(id) { profile in
            if let name { profile.name = Self.profileName(name) }
            if let symbol { profile.symbol = symbol }
            if let color { profile.color = color }
        }
        NotificationCenter.default.post(name: .deskwebProfilesChanged, object: nil)
    }

    /// Apaga (o Padrão não). Se era o ativo, o Padrão volta a valer nas telas.
    func deleteProfile(_ id: String) {
        let wasActive = store.activeProfileID == id
        guard store.deleteProfile(id) else { return }
        if wasActive {
            manager.applySystemSettings()
            manager.refreshContexts()
            manager.applyURLs()
        }
        NotificationCenter.default.post(name: .deskwebProfilesChanged, object: nil)
    }

    /// Lista, perfil ativo e, se a pessoa estava no ativo sem alterações, passa a mostrar o novo ativo.
    /// Papel de parede trocado pelo menu da mesa: a tela aberta mostra o novo, sem perder o resto que não foi salvo.
    private func pageChangedOutside() {
        guard editingProfile == store.activeProfileID else { return }
        let saved = store.pageSettings(in: editingProfile)
        page.wallpaperId = saved.wallpaperId
        page.wallpaperOptions = saved.wallpaperOptions
    }

    private func profilesChanged() {
        let followActive = editingProfile == activeProfile && !hasChanges
        profiles = store.profiles
        activeProfile = store.activeProfileID
        if followActive || store.profile(editingProfile) == nil {
            editingProfile = activeProfile
            reload()
        }
    }

    private static func profileName(_ text: String) -> String {
        let trimmed = text.trimmed
        return trimmed.isEmpty ? String(localized: "Sem nome", bundle: .ui) : String(trimmed.prefix(40))
    }
    var isEnabled: Bool { manager.isEnabled }

    func binding(for group: MetricGroup) -> Bool {
        metrics.groups.contains(group)
    }

    func setGroup(_ group: MetricGroup, on: Bool) {
        if on { metrics.groups.insert(group) } else { metrics.groups.remove(group) }
    }

    func setAllGroups(_ on: Bool) {
        metrics.groups = on ? Set(MetricGroup.allCases) : []
    }

    // MARK: - Widgets

    func widgets(for id: String) -> ScreenWidgets {
        widgetLayers[id] ?? ScreenWidgets()
    }

    func grid(for id: String) -> WidgetGrid? {
        manager.grid(for: id, profile: editingProfile)
    }

    /// A camada só aparece na página padrão (Céu ou Painel), conforme o que está gravado.
    func widgetsBlockedReason(for id: String) -> String? {
        if store.effectiveURL(for: id, in: editingProfile) != nil { return String(localized: "Esta tela mostra uma URL: os widgets só aparecem na página padrão.", bundle: .ui) }
        if store.pageSettings(in: editingProfile).template == .classic { return String(localized: "O Relógio clássico não tem camada de widgets: use o Céu ao vivo ou o Painel do Mac.", bundle: .ui) }
        return nil
    }

    /// Põe o widget na tela e devolve a instância nova (nil sem espaço), para abrir as opções dela em seguida.
    @discardableResult
    func addWidget(_ widget: String, to id: String) -> WidgetPlacement? {
        let title = specs[widget]?.title ?? widget
        guard let instance = manager.addWidget(widget, to: id, profile: editingProfile) else {
            widgetMessage = String(localized: "Não há espaço livre para \(title) nessa tela.", bundle: .ui)
            return nil
        }
        widgetMessage = nil
        return store.widgets(for: id, in: editingProfile).widgets.first { $0.id == instance }
    }

    /// Opacidade dos widgets (Ajustes › Widgets, que não tem Salvar): grava na hora só esse ajuste, sem levar
    /// junto o que estiver pendente em outras telas dos Ajustes.
    func setWidgetOpacity(_ value: Double) {
        let rounded = (value * 100).rounded() / 100
        page.widgetOpacity = rounded
        var saved = store.pageSettings(in: editingProfile)
        guard saved.widgetOpacity != rounded else { return }
        saved.widgetOpacity = rounded
        store.setPageSettings(saved, in: editingProfile)
    }

    func setOptions(_ options: [String: WidgetOptionValue]?, for instance: String, on id: String) {
        manager.setOptions(options, for: instance, on: id, profile: editingProfile)
    }

    // MARK: - Biblioteca de widgets de arquivo

    var widgetFolder: URL { manager.library.folder }

    func libraryWidget(_ id: String) -> LibraryWidget? {
        library.first { $0.id == id }
    }

    /// Opções que a instância pode ter (só widgets de arquivo que compilaram).
    func optionSpecs(for widget: String) -> [WidgetOptionSpec] {
        libraryWidget(widget)?.compiled?.manifest.options ?? []
    }

    func screensUsing(_ widget: String) -> Int {
        manager.screensUsing(widget)
    }

    private func refreshLibrary() {
        library = manager.library.widgets
        templates = manager.library.templates
        specs = manager.widgetSpecs()
    }

    private func refreshWallpaperLibrary() {
        installedWallpapers = manager.wallpaperLibrary.wallpapers
    }

    func selectWallpaper(id: String) {
        page.wallpaperId = id
        if let manifest = installedWallpapers.first(where: { $0.id == id })?.compiled?.manifest {
            page.wallpaperOptions = manifest.resolvedOptions(from: page.wallpaperOptions)
        }
    }

    func openWallpaperFolder() {
        try? FileManager.default.createDirectory(at: manager.wallpaperLibrary.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(manager.wallpaperLibrary.folder)
    }

    func reloadLibrary() {
        manager.reloadLibrary()
        widgetMessage = String(localized: "Biblioteca relida: \(library.filter { $0.kind == .user }.count) widget(s) seus.", bundle: .ui)
    }

    func plannedFile(for name: String) -> String {
        manager.library.plannedFile(for: name)
    }

    /// Cria a partir de um modelo; devolve o arquivo (ou nil com a mensagem em `widgetMessage`).
    @discardableResult
    func createWidget(name: String, from template: WidgetTemplate, openInEditor: Bool) -> URL? {
        do {
            let url = try manager.library.create(name: name, from: template)
            manager.reloadLibrary()
            widgetMessage = String(localized: "Criado \(url.lastPathComponent).", bundle: .ui)
            if openInEditor { self.openInEditor(url) }
            return url
        } catch {
            widgetMessage = String(localized: "Não foi possível criar o widget: \(Self.describe(error))", bundle: .ui)
            return nil
        }
    }

    struct ImportPreview: Identifiable {
        let id = UUID()
        let source: URL
        let result: Result<CompiledWidget, WidgetCompileError>
        /// Nome do arquivo na pasta (com -2, -3... se já existir).
        let target: String
        let renamed: Bool
        /// Já há um widget com o mesmo nome na biblioteca.
        let sameName: Bool
    }

    func previewImport(_ url: URL) -> ImportPreview {
        let result = manager.library.inspect(url)
        let target = manager.library.plannedImport(for: url).lastPathComponent
        let name = (try? result.get())?.manifest.name
        return ImportPreview(source: url, result: result, target: target,
                             renamed: target != "\(WidgetLibrary.slug(WidgetLibrary.baseName(of: url))).\(WidgetLibrary.fileExtension)",
                             sameName: name != nil && library.contains { $0.kind == .user && $0.compiled?.manifest.name == name })
    }

    func importWidget(_ preview: ImportPreview) {
        do {
            let url = try manager.library.importFile(preview.source)
            manager.reloadLibrary()
            widgetMessage = String(localized: "Importado como \(url.lastPathComponent).", bundle: .ui)
        } catch {
            widgetMessage = String(localized: "Não foi possível importar: \(Self.describe(error))", bundle: .ui)
        }
    }

    func deleteWidget(_ widget: LibraryWidget) {
        do {
            try manager.deleteLibraryWidget(widget)
            widgetMessage = String(localized: "\(widget.title) foi para o Lixo.", bundle: .ui)
        } catch {
            widgetMessage = String(localized: "Não foi possível apagar: \(Self.describe(error))", bundle: .ui)
        }
    }

    func openFolder() {
        try? manager.library.ensureFolder()
        NSWorkspace.shared.open(widgetFolder)
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Abre no app padrão para `.vue`; sem um, no TextEdit.
    func openInEditor(_ url: URL) {
        if NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
            NSWorkspace.shared.open(url)
            return
        }
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        NSWorkspace.shared.open([url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            guard let error else { return }
            DispatchQueue.main.async { self?.widgetMessage = String(localized: "Não foi possível abrir o arquivo: \(error.localizedDescription)", bundle: .ui) }
        }
    }

    /// Salva uma cópia do arquivo onde o usuário escolher.
    func export(_ widget: LibraryWidget) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = widget.fileName
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let target = panel.url else { return }
        do {
            if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) } // o painel já confirmou
            try FileManager.default.copyItem(at: widget.file, to: target)
            widgetMessage = String(localized: "Exportado para \(target.path).", bundle: .ui)
        } catch {
            widgetMessage = String(localized: "Não foi possível exportar: \(error.localizedDescription)", bundle: .ui)
        }
    }

    /// Escolher um arquivo para importar.
    func chooseImportFile() -> URL? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = String(localized: "Escolha um arquivo .widget.vue", bundle: .ui)
        panel.prompt = String(localized: "Escolher", bundle: .ui)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        guard url.lastPathComponent.lowercased().hasSuffix(".vue") else {
            widgetMessage = String(localized: "Escolha um arquivo .widget.vue (ou .vue).", bundle: .ui)
            return nil
        }
        return url
    }

    private static func describe(_ error: Error) -> String {
        (error as? WidgetCompileError)?.text ?? error.localizedDescription
    }

    func removeWidget(_ instance: String, from id: String) {
        manager.removeWidget(instance, from: id, profile: editingProfile)
    }

    func setRows(_ rows: Int?, for id: String) {
        manager.setRows(rows, for: id, profile: editingProfile)
    }

    func setCellLimits(min low: Int?, max high: Int?, for id: String) {
        manager.setCellLimits(min: low, max: high, for: id, profile: editingProfile)
    }

    func setIconArea(columns: Int, rows: Int?, for id: String) {
        manager.setIconArea(columns: columns, rows: rows, for: id, profile: editingProfile)
    }

    /// Ícones na mesa (ajuste do Finder).
    @Published private(set) var desktopIcons = DesktopIcons.visible

    func setDesktopIcons(_ visible: Bool) {
        do {
            let wasPinned = manager.isInteractionPinned
            try manager.setDesktopIconsVisible(visible)
            desktopIcons = DesktopIcons.visible
            interactionPinned = manager.isInteractionPinned // mostrar os ícones desliga o modo fixo
            if wasPinned && !interactionPinned {
                let alert = NSAlert()
                alert.messageText = String(localized: "O modo interação sempre ligado foi desligado", bundle: .ui)
                alert.informativeText = String(localized: "Com os ícones do Finder na mesa, a página volta para trás deles. Para ligar de novo, use Ajustes › Geral e Sobre (os ícones saem da mesa).", bundle: .ui)
                alert.runModal()
            }
            widgetMessage = nil
        } catch {
            desktopIcons = DesktopIcons.visible
            widgetMessage = String(localized: "Não foi possível mudar os ícones da mesa: \(error.localizedDescription)", bundle: .ui)
        }
    }

    /// Modo interação fixo (vale para todos os perfis).
    @Published private(set) var interactionPinned = false

    /// Ligar pede para tirar os ícones do Finder da mesa (a página ficaria por cima deles).
    func setInteractionPinned(_ pinned: Bool) {
        defer { interactionPinned = manager.isInteractionPinned }
        guard pinned else { return manager.setInteractionPinned(false) }
        if DesktopIcons.visible {
            let alert = NSAlert()
            alert.messageText = String(localized: "Tirar os ícones do Finder da mesa?", bundle: .ui)
            alert.informativeText = String(localized: "No modo interação sempre ligado, a página fica por cima da mesa e recebe os cliques. Os ícones do Finder ficariam cobertos e sem clique, por isso eles saem da mesa. Os arquivos continuam na pasta Mesa, e o Finder reinicia (as janelas dele voltam sozinhas).", bundle: .ui)
            alert.addButton(withTitle: String(localized: "Tirar os ícones e ligar", bundle: .ui))
            alert.addButton(withTitle: String(localized: "Cancelar", bundle: .ui))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            setDesktopIcons(false)
            guard !DesktopIcons.visible else { // não deu para mudar o Finder: avisa aqui (a mensagem dos widgets fica em outra seção)
                let failure = NSAlert()
                failure.messageText = widgetMessage ?? String(localized: "Não foi possível mudar os ícones da mesa.", bundle: .ui)
                failure.runModal()
                return
            }
        }
        manager.setInteractionPinned(true)
    }

    var isEditingWidgets: Bool { manager.isEditingWidgets }

    func editWidgets() {
        manager.setEditingWidgets(true)
        objectWillChange.send()
    }

    func reloadScreen(id: String) {
        manager.reload(id: id)
    }

    func forget(id: String) {
        store.forget(id: id)
        saved.removeAll { $0.id == id }
    }

    private static func validationError(_ text: String) -> String? {
        let value = text.trimmed
        guard !value.isEmpty, URLInput.normalize(value) == nil else { return nil }
        return String(localized: "URL inválida", bundle: .ui)
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
