import AppKit
import DeskWebCore

struct ConnectedScreen {
    let id: String          // chave no ScreenStore (UUID, com sufixo se repetido)
    let displayUUID: String // UUID real do monitor, usado para achar o Space
    let name: String
    let index: Int          // 1 = tela principal
    let size: CGSize        // em pontos, para a grade de widgets
}

extension Notification.Name {
    /// Widgets de alguma tela mudaram (arrastados na página ou editados nos Ajustes).
    static let deskwebWidgetsChanged = Notification.Name("deskwebWidgetsChanged")
    /// A biblioteca de widgets de arquivo foi relida (arquivo criado, editado, importado ou apagado).
    static let deskwebWidgetLibraryChanged = Notification.Name("deskwebWidgetLibraryChanged")
    /// Perfil ativo trocado, ou perfis criados, renomeados ou apagados.
    static let deskwebProfilesChanged = Notification.Name("deskwebProfilesChanged")
}

/// Mantém um ScreenWallpaper por tela conectada, em sincronia com o ScreenStore e com o Space ativo.
final class WallpaperManager {
    private let store: ScreenStore
    private(set) var wallpapers: [String: ScreenWallpaper] = [:]
    private(set) var connected: [ConnectedScreen] = []
    private(set) var isInteractive = false
    /// Modo "Editar widgets": como o modo interação, mais a grade na página padrão.
    private(set) var isEditingWidgets = false
    private(set) var isEnabled: Bool
    private var spaceObserver: NSObjectProtocol?
    let monitor = SystemMonitor()
    let weather = WeatherMonitor()
    /// "Usar a localização do Mac": a cidade da página e dos papéis de parede segue o Mac.
    let location = LocationMonitor()
    /// Calendários e Lembretes do Mac, só com o ajuste ligado (pede permissão do macOS).
    let agenda = AgendaMonitor()
    /// Retângulo da tela conectada (nil se não há janela nela).
    func screenFrame(for id: String) -> NSRect? { wallpapers[id]?.frame }
    /// Gravado para a tela (perfil ativo): o painel de Opções lê a instância daqui.
    func placements(for id: String) -> [WidgetPlacement] { store.widgets(for: id).widgets }
    var accountList: [Account] { store.accounts }
    /// Tela de Opções aberta pelo modo de edição, por cima da mesa.
    private(set) lazy var widgetOptions = WidgetOptionsPanel(manager: self)
    /// Abre uma seção dos Ajustes (o AppDelegate liga ao controlador da janela).
    var openSettings: ((SettingsPane) -> Void)?
    /// Chamadas dos widgets com a chave de uma conta (Ajustes › Contas) e o botão Testar.
    private(set) lazy var accounts = AccountsClient(store: store)
    /// Ajustes › Energia: quando pausar as páginas e reduzir o movimento.
    let energy = EnergyController()
    private var lastReducedMotion = false
    /// Widgets de arquivo (`~/Library/Application Support/DeskWeb/widgets`) e os modelos de Novo widget.
    let library = WidgetLibrary(
        folder: WidgetLibrary.defaultFolder,
        templatesFolder: Bundle.main.url(forResource: "widget-templates", withExtension: nil),
        compilerScript: Bundle.main.url(forResource: "widget-compiler", withExtension: "js")
    )
    private var libraryWatcher: FolderWatcher?
    /// Galeria de widgets (instala na pasta da biblioteca).
    private(set) lazy var gallery = GalleryService(library: library) { [weak self] in self?.reloadLibrary() }
    /// Papéis de parede animados (`~/Library/Application Support/DeskWeb/wallpapers`).
    let wallpaperLibrary = WallpaperLibrary(
        folder: WallpaperLibrary.defaultFolder,
        compilerScript: Bundle.main.url(forResource: "widget-compiler", withExtension: "js")
    )
    private var wallpaperLibraryWatcher: FolderWatcher?
    /// Galeria de papéis de parede animados (`wallpapers/` no repositório).
    private(set) lazy var wallpaperGallery = WallpaperGalleryService(library: wallpaperLibrary) { [weak self] in self?.reloadWallpaperLibrary() }
    /// Ajustes › Agentes: servidor local, sessões dos agentes, cards e MCP.
    private(set) lazy var agents = AgentsController(store: store, manager: self)
    /// Ajustes › Tela de bloqueio: foto parada do papel de parede como papel de parede do macOS.
    let lockScreen = LockScreenController()
    /// O que a última foto usou por tela; mudou, refaz.
    private var lockScreenContent: [String: WallpaperPageDefinition] = [:]
    /// Ajustes › Perfis: troca de perfil sozinha (Wi-Fi e horário) e o que fazer durante reuniões.
    private(set) lazy var automation = ProfileAutomationController(store: store, manager: self) { [weak self] in
        self?.agenda.calendar.events ?? []
    }

    init(store: ScreenStore) {
        self.store = store
        self.isEnabled = store.isEnabled
        startLibrary()
        startWallpaperLibrary()
        monitor.onUpdate = { [weak self] snapshot in
            self?.wallpapers.values.forEach { $0.updateSystem(snapshot) }
        }
        weather.onUpdate = { [weak self] _ in
            self?.refreshContexts() // `deskweb:change` com o novo `weather`, sem recarregar
        }
        location.onChange = { [weak self] in
            self?.applySystemSettings() // clima e foto da tela de bloqueio na nova cidade
            self?.refreshContexts()     // `deskweb:change` com a nova cidade, sem recarregar
        }
        agenda.onUpdate = { [weak self] in
            self?.refreshContexts()
            self?.automation.evaluate() // reuniões e feriados vêm da agenda
        }
        energy.settings = store.pageSettings.energy
        lastReducedMotion = energy.reducedMotion
        energy.onChange = { [weak self] in self?.applyEnergy() }
        startLockScreen()
        DispatchQueue.main.async { [weak self] in self?.automation.start() }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshContexts()
        }
    }

    deinit {
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
    }

    /// Desativado: fecha janelas e páginas (o app continua na barra de menu). Ativado: recria tudo.
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        if !enabled { setEditingWidgets(false); setInteractive(false) }
        isEnabled = enabled
        store.isEnabled = enabled
        if enabled {
            syncScreens()
        } else {
            wallpapers.values.forEach { $0.close() }
            wallpapers.removeAll()
        }
        applySystemSettings()
    }

    /// Liga, desliga ou reconfigura a coleta de métricas conforme os ajustes e o estado do app.
    func applySystemSettings() {
        let system = store.systemSettings
        monitor.apply(system, running: isEnabled)
        // A agenda também é lida para reuniões e feriados da troca automática de perfis (sem ir para a página).
        agenda.apply(calendar: system.calendar || automation.needsCalendar, reminders: system.reminders, running: isEnabled)
        location.apply(wanted: isEnabled && store.followsLocation)
        let page = livePage
        energy.settings = page.energy
        if let id = page.wallpaperId, !id.isEmpty,
           let item = wallpaperLibrary.wallpaper(id: id),
           let manifest = item.compiled?.manifest {
            let resolved = manifest.resolve(page.wallpaperOptions)
            let weatherOn = manifest.capabilities.contains(.weather) && (resolved["weather"]?.bool ?? false)
            let city = resolved["city"]?.city
            weather.apply(enabled: isEnabled && weatherOn,
                          latitude: city?.lat ?? page.latitude,
                          longitude: city?.lon ?? page.longitude)
        } else {
            weather.apply(enabled: false, latitude: page.latitude, longitude: page.longitude)
        }
        lockScreen.settings = page.lockScreen
        lockScreenContentMaybeChanged()
    }

    /// Registra as telas conectadas e, se ativado, cria janelas para as novas,
    /// ajusta as existentes e fecha as desconectadas.
    func syncScreens() {
        let spaces = Spaces.managedDisplays()
        var seen: [ConnectedScreen] = []
        var seenIDs = Set<String>()

        for (offset, screen) in NSScreen.screens.enumerated() {
            let uuid = screen.stableID
            let id = uniqueID(base: uuid, taken: seenIDs)
            let info = ConnectedScreen(id: id, displayUUID: uuid, name: screen.localizedName, index: offset + 1,
                                       size: screen.frame.size)
            seenIDs.insert(id)
            seen.append(info)
            store.register(id: id, name: info.name)
            guard isEnabled else { continue }

            let context = makeContext(for: info, spaces: spaces)
            if let existing = wallpapers[id] {
                existing.update(screen: screen)
                existing.updateContext(context)
            } else {
                let wallpaper = ScreenWallpaper(screen: screen, screenID: id, context: context)
                wallpaper.onMessage = { [weak self] message in self?.handle(message, from: id) }
                wallpaper.onAccountRequest = { [weak self] call, reply in self?.accounts.perform(call, reply: reply) }
                wallpaper.onCoveredChange = { [weak self] covered in self?.energy.setCovered(covered, screen: id) }
                if let latest = monitor.latest { wallpaper.updateSystem(latest) }
                wallpaper.load(resolvedURL(for: id))
                wallpaper.setInteractive(isInteractive)
                wallpapers[id] = wallpaper
            }
        }

        for id in wallpapers.keys where !seenIDs.contains(id) {
            wallpapers[id]?.close()
            wallpapers[id] = nil
            energy.forget(screen: id)
        }
        connected = seen
        applyEnergy()
        lockScreenContentMaybeChanged()
    }

    // MARK: - Tela de bloqueio

    private func startLockScreen() {
        lockScreen.settings = store.pageSettings.lockScreen
        lockScreen.jobs = { [weak self] in self?.lockScreenJobs() ?? [] }
        lockScreen.screens = { [weak self] in
            guard let self else { return [:] }
            return Dictionary(uniqueKeysWithValues: self.connected.compactMap { info in self.nsScreen(for: info).map { (info.id, $0) } })
        }
        lockScreen.system = { [weak self] in self?.monitor.latest }
        lockScreen.conditions = { [weak self] in
            guard let now = self?.energy.conditions else { return LockScreenConditions() }
            let lowBattery = now.onBattery && (now.percent ?? 100) < EnergySettings.lowBattery
            return LockScreenConditions(locked: now.away, displaysAsleep: now.away, saving: now.lowPowerMode || lowBattery)
        }
        lockScreen.start()
    }

    /// Telas com a página padrão e um papel de parede que serve para a tela de bloqueio, no modo da foto:
    /// sem widgets nem agenda, movimento reduzido e as opções de `lockScreen` (sem relógio, sem faixa...).
    private func lockScreenJobs() -> [LockScreenJob] {
        connected.compactMap { info in
            guard let screen = nsScreen(for: info), let wallpaper = lockScreenDefinition(for: info) else { return nil }
            let context = DeskContext(
                screen: .init(id: info.id, name: info.name, index: info.index),
                space: nil,
                interactive: false,
                settings: livePage,
                weather: weather.latest,
                format: store.pageSettings.formats.resolved(system: .current),
                reducedMotion: true,
                wallpaper: wallpaper
            )
            return LockScreenJob(screenID: info.id, screen: screen, context: context)
        }
    }

    private func lockScreenDefinition(for info: ConnectedScreen) -> WallpaperPageDefinition? {
        guard resolvedURL(for: info.id) == nil,
              let id = store.pageSettings.wallpaperId, !id.isEmpty,
              let item = wallpaperLibrary.wallpaper(id: id) else { return nil }
        return WallpaperPageDefinition.lockScreen(item, chosen: livePage.wallpaperOptions)
    }

    /// Papel de parede, opções, arquivo ou telas mudaram: a foto fica velha, refaz já (com a função ligada).
    private func lockScreenContentMaybeChanged() {
        var content: [String: WallpaperPageDefinition] = [:]
        for info in connected {
            if let definition = lockScreenDefinition(for: info) { content[info.id] = definition }
        }
        guard content != lockScreenContent else { return }
        lockScreenContent = content
        lockScreen.contentChanged()
    }

    /// `ConnectedScreen.index` é a posição em `NSScreen.screens` (1 = principal) da última sincronização;
    /// confere o UUID (dois monitores iguais podem ter o mesmo, por isso a posição vem antes).
    private func nsScreen(for info: ConnectedScreen) -> NSScreen? {
        let screens = NSScreen.screens
        if screens.indices.contains(info.index - 1), screens[info.index - 1].stableID == info.displayUUID {
            return screens[info.index - 1]
        }
        return screens.first { $0.stableID == info.displayUUID }
    }

    /// Pausa ou retoma cada tela conforme Ajustes › Energia; no modo interação, nunca pausa.
    /// Movimento reduzido mudou: avisa as páginas.
    private func applyEnergy() {
        let delay = energy.pauseDelay
        for (id, wallpaper) in wallpapers {
            wallpaper.setPaused(!isInteractive && energy.shouldPause(screen: id), delay: delay)
        }
        if energy.reducedMotion != lastReducedMotion {
            lastReducedMotion = energy.reducedMotion
            refreshContexts()
        }
    }

    /// Recalcula Space e modo interação e avisa as páginas (sem recarregar).
    func refreshContexts() {
        let spaces = Spaces.managedDisplays()
        for info in connected {
            wallpapers[info.id]?.updateContext(makeContext(for: info, spaces: spaces))
        }
    }

    /// Recarrega só as telas cuja URL efetiva mudou (após editar a configuração).
    func applyURLs() {
        for (id, wallpaper) in wallpapers {
            let url = resolvedURL(for: id)
            if url != wallpaper.currentURL { wallpaper.load(url) }
        }
    }

    func reload(id: String) {
        wallpapers[id]?.reload()
    }

    func reloadAll() {
        wallpapers.values.forEach { $0.reload() }
    }

    func toggleInteractive() {
        guard isEnabled else { return }
        setInteractive(!isInteractive)
    }

    func setInteractive(_ interactive: Bool) {
        isInteractive = interactive
        if !interactive { isEditingWidgets = false; widgetOptions.close() }
        wallpapers.values.forEach { $0.setInteractive(interactive) }
        applyEnergy()
        refreshContexts()
        guard interactive else { return }

        NSApp.activate(ignoringOtherApps: true)
        let mouse = NSEvent.mouseLocation
        let target = wallpapers.values.first { NSMouseInRect(mouse, $0.frame, false) } ?? wallpapers.values.first
        target?.makeKey()
    }

    func toggleEditingWidgets() {
        guard isEnabled else { return }
        setEditingWidgets(!isEditingWidgets)
    }

    /// Entra ou sai do modo "Editar widgets" (que sobe as janelas como o modo interação).
    func setEditingWidgets(_ editing: Bool) {
        if editing {
            setInteractive(true)
            isEditingWidgets = true
            refreshContexts()
        } else if isEditingWidgets {
            setInteractive(false) // também zera isEditingWidgets e avisa as páginas
        }
    }

    // MARK: - Perfis

    var profiles: [Profile] { store.profiles }
    var activeProfileID: String { store.activeProfileID }

    /// Ativa um perfil escolhido por você: vale por cima das regras até o trecho mudar.
    func activateProfile(_ id: String) {
        guard id != store.activeProfileID, store.profile(id) != nil else { return }
        applyProfile(id)
        automation.noteManual(id)
    }

    /// Troca pedida pelas regras (Wi-Fi, horário ou reunião).
    func switchProfileAutomatically(_ id: String) {
        guard id != store.activeProfileID, store.profile(id) != nil else { return }
        applyProfile(id)
    }

    /// As telas trocam de página, widgets e URL na hora.
    private func applyProfile(_ id: String) {
        store.activeProfileID = id
        applySystemSettings() // o clima depende da página do perfil
        refreshContexts()
        applyURLs()
        NotificationCenter.default.post(name: .deskwebProfilesChanged, object: nil)
    }

    // MARK: - Widgets
    // `profile` nil = perfil ativo. Os Ajustes podem mexer num perfil que não está ativo.

    /// Grade da tela conectada, com o quadro escolhido para ela no perfil.
    func grid(for id: String, profile: String? = nil) -> WidgetGrid? {
        guard let info = connected.first(where: { $0.id == id }) else { return nil }
        return WidgetGrid(width: info.size.width, height: info.size.height, layer: store.widgets(for: id, in: profile),
                          iconsVisible: DesktopIcons.visible)
    }

    /// Tamanhos de todos os widgets de arquivo que compilaram.
    func widgetSpecs() -> [String: WidgetSpec] {
        var specs: [String: WidgetSpec] = [:]
        for widget in library.widgets {
            if let manifest = widget.compiled?.manifest { specs[widget.id] = WidgetSpec(manifest: manifest, title: widget.title) }
        }
        return specs
    }

    /// Coloca um widget de arquivo na primeira posição livre. Devolve o id da instância nova, ou nil sem espaço.
    @discardableResult
    func addWidget(_ widget: String, to id: String, profile: String? = nil) -> String? {
        guard let grid = grid(for: id, profile: profile), let spec = widgetSpecs()[widget] else { return nil }
        var layer = store.widgets(for: id, in: profile)
        for size in [spec.defaultSize, spec.minSize] {
            if let spot = grid.firstFree(size, among: layer.widgets) {
                let placement = WidgetPlacement(widget: widget, x: spot.x, y: spot.y, w: size.w, h: size.h)
                layer.widgets.append(placement)
                saveWidgets(layer, for: id, profile: profile)
                return placement.id
            }
        }
        return nil
    }

    func removeWidget(_ instance: String, from id: String, profile: String? = nil) {
        var layer = store.widgets(for: id, in: profile)
        layer.widgets.removeAll { $0.id == instance }
        saveWidgets(layer, for: id, profile: profile)
    }

    /// Opções de uma instância (nil = voltar aos padrões do arquivo).
    func setOptions(_ options: [String: WidgetOptionValue]?, for instance: String, on id: String, profile: String? = nil) {
        var layer = store.widgets(for: id, in: profile)
        guard let index = layer.widgets.firstIndex(where: { $0.id == instance }) else { return }
        layer.widgets[index].options = options
        saveWidgets(layer, for: id, profile: profile)
    }

    /// Em quantas telas (gravadas, conectadas ou não, em todos os perfis) um widget aparece.
    func screensUsing(_ widget: String) -> Int {
        store.profiles.flatMap { $0.widgets.values }.filter { layer in layer.widgets.contains { $0.widget == widget } }.count
    }

    // MARK: - Biblioteca de widgets de arquivo

    private func startLibrary() {
        do {
            try library.ensureFolder()
        } catch {
            NSLog("DeskWeb: não foi possível criar a pasta de widgets: \(error)")
        }
        library.reload()
        libraryWatcher = FolderWatcher(url: library.folder) { [weak self] in self?.reloadLibrary() }
    }

    /// Relê a pasta (recompila o que mudou) e atualiza as páginas e os Ajustes.
    /// Relógio, CPU e o exemplo deixaram de vir no app: quem usava passa a usar o arquivo (copiado do app).
    func migrateRetiredWidgets() {
        let moved = RetiredWidgets.migrate(store: store, folder: library.folder, installs: gallery.installs) { move in
            let folder = move.galleryID == nil ? "widget-templates" : "retired-widgets"
            guard let url = Bundle.main.url(forResource: folder, withExtension: nil)?.appendingPathComponent(move.file) else { return nil }
            return try? Data(contentsOf: url)
        }
        if !moved.isEmpty {
            NSLog("DeskWeb: widgets antigos trocados pelos arquivos: \(moved.joined(separator: ", "))")
            library.reload()
        }
    }

    private func startWallpaperLibrary() {
        try? FileManager.default.createDirectory(at: wallpaperLibrary.folder, withIntermediateDirectories: true)
        wallpaperLibrary.reload()
        wallpaperLibraryWatcher = FolderWatcher(url: wallpaperLibrary.folder) { [weak self] in self?.reloadWallpaperLibrary() }
    }

    func reloadWallpaperLibrary() {
        wallpaperLibrary.reload()
        refreshContexts()
        lockScreenContentMaybeChanged()
        NotificationCenter.default.post(name: .deskwebWallpaperLibraryChanged, object: nil)
    }

    func reloadLibrary() {
        library.reload()
        refreshContexts()
        NotificationCenter.default.post(name: .deskwebWidgetLibraryChanged, object: nil)
    }

    /// Manda o arquivo para o Lixo e tira o widget de todas as telas.
    func deleteLibraryWidget(_ widget: LibraryWidget) throws {
        try library.delete(widget)
        for profile in store.profiles {
            for (id, var layer) in profile.widgets where layer.widgets.contains(where: { $0.widget == widget.id }) {
                layer.widgets.removeAll { $0.widget == widget.id }
                store.setWidgets(layer, for: id, in: profile.id)
            }
        }
        reloadLibrary()
        NotificationCenter.default.post(name: .deskwebWidgetsChanged, object: nil)
    }

    /// Espaço reservado aos ícones da mesa (colunas × linhas; nil = altura toda); quem estiver nele muda de lugar.
    func setIconArea(columns: Int, rows: Int?, for id: String, profile: String? = nil) {
        var layer = store.widgets(for: id, in: profile)
        layer.iconColumns = columns
        layer.iconRows = rows
        rearrange(&layer, for: id, profile: profile)
    }

    /// Liga ou desliga os ícones da mesa no Finder. Desligados, a área reservada some de todas as telas.
    func setDesktopIconsVisible(_ visible: Bool) throws {
        try DesktopIcons.setVisible(visible)
        for profile in store.profiles {
            for info in connected {
                var layer = store.widgets(for: info.id, in: profile.id)
                rearrange(&layer, for: info.id, profile: profile.id)
            }
        }
    }

    /// Linhas da grade (nil = automático); a disposição é reajustada à grade nova.
    func setRows(_ rows: Int?, for id: String, profile: String? = nil) {
        var layer = store.widgets(for: id, in: profile)
        layer.rows = rows
        rearrange(&layer, for: id, profile: profile)
    }

    private func rearrange(_ layer: inout ScreenWidgets, for id: String, profile: String? = nil) {
        if let info = connected.first(where: { $0.id == id }) {
            let grid = WidgetGrid(width: info.size.width, height: info.size.height, layer: layer, iconsVisible: DesktopIcons.visible)
            layer.widgets = grid.arrange(layer.widgets, specs: widgetSpecs())
        }
        saveWidgets(layer, for: id, profile: profile)
    }

    private func saveWidgets(_ layer: ScreenWidgets, for id: String, profile: String? = nil) {
        store.setWidgets(layer, for: id, in: profile)
        refreshContexts()
        NotificationCenter.default.post(name: .deskwebWidgetsChanged, object: id)
    }

    private func handle(_ message: PageMessage, from id: String) {
        switch message {
        case .doneEditing:
            setEditingWidgets(false)
        case .layout(let items):
            guard let grid = grid(for: id) else { return }
            var layer = store.widgets(for: id)
            layer.widgets = grid.arrange(items, specs: widgetSpecs()) // a página já valida; aqui é a garantia
            saveWidgets(layer, for: id)
        case .openOptions(let instance):
            guard isEditingWidgets else { return }
            widgetOptions.show(instance: instance, screen: id)
        case .removeWidget(let instance):
            guard isEditingWidgets else { return }
            if widgetOptions.instance == instance { widgetOptions.close() }
            removeWidget(instance, from: id)
        case .addWidget:
            guard isEditingWidgets else { return }
            showAddMenu(for: id)
        case .openWallpaperGallery:
            openSettings?(.wallpapers)
        }
    }

    /// Menu com os widgets da biblioteca, onde o mouse está. O escolhido entra na primeira posição livre e,
    /// se tiver opções, a tela de Opções abre na hora.
    private func showAddMenu(for id: String) {
        let menu = NSMenu()
        let files = library.widgets.filter { $0.compiled != nil }
        if files.isEmpty {
            menu.addItem(ClosureMenuItem(title: String(localized: "Abrir a Galeria de widgets", bundle: .ui)) { [weak self] in
                self?.setEditingWidgets(false)
                self?.openSettings?(.gallery)
            })
        }
        for widget in files {
            let item = ClosureMenuItem(title: widget.title) { [weak self] in self?.addFromEditMode(widget, to: id) }
            item.image = NSImage(systemSymbolName: widget.symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        NSApp.activate(ignoringOtherApps: true)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func addFromEditMode(_ widget: LibraryWidget, to id: String) {
        guard let instance = addWidget(widget.id, to: id) else {
            let alert = NSAlert()
            alert.messageText = String(localized: "Não há espaço livre para \(widget.title) nessa tela.", bundle: .ui)
            alert.informativeText = String(localized: "Diminua ou tire outro widget e tente de novo.", bundle: .ui)
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }
        if widget.compiled?.manifest.options.isEmpty == false {
            widgetOptions.show(instance: instance, screen: id)
        }
    }

    /// Contexto atual de cada tela conectada (mesmo com o DeskWeb desativado), para a tela de ajustes.
    func currentContexts() -> [String: DeskContext] {
        let spaces = Spaces.managedDisplays()
        return Dictionary(uniqueKeysWithValues: connected.map { ($0.id, makeContext(for: $0, spaces: spaces)) })
    }

    private func makeContext(for info: ConnectedScreen, spaces: [[String: Any]]) -> DeskContext {
        let layer = widgetLayer(for: info)
        let activeWallpaper = activeWallpaperDefinition(for: info)
        return DeskContext(
            screen: .init(id: info.id, name: info.name, index: info.index),
            space: SpaceResolver.current(in: spaces, displayUUID: info.displayUUID),
            interactive: isInteractive,
            settings: livePage,
            weather: weather.latest,
            widgets: layer,
            format: store.pageSettings.formats.resolved(system: .current),
            reducedMotion: energy.reducedMotion,
            calm: automation.calm,
            agents: agents.contextAgents,
            inbox: agents.contextInbox,
            // Agenda é dado pessoal: só a página padrão (a dos widgets) recebe; páginas por URL, não. Lida só
            // para a troca de perfis (Monitoramento › Calendários desligado), também não vai para a página.
            calendar: layer == nil || !store.systemSettings.calendar ? nil : agenda.calendar,
            reminders: layer == nil ? nil : agenda.reminders,
            wallpaper: activeWallpaper
        )
    }

    private func activeWallpaperDefinition(for info: ConnectedScreen) -> WallpaperPageDefinition? {
        guard resolvedURL(for: info.id) == nil,
              let id = store.pageSettings.wallpaperId, !id.isEmpty,
              let item = wallpaperLibrary.wallpaper(id: id) else { return nil }
        return WallpaperPageDefinition(item, chosen: livePage.wallpaperOptions)
    }

    /// Página do perfil ativo; com "Usar a localização do Mac" e o lugar já conhecido, na cidade onde o Mac está.
    private var livePage: PageSettings {
        let page = store.pageSettings
        guard store.followsLocation, let place = location.place else { return page }
        let manifest = page.wallpaperId.flatMap { wallpaperLibrary.wallpaper(id: $0) }?.compiled?.manifest
        return CurrentLocation.apply(place, to: page, cityKeys: manifest?.cityKeys ?? [])
    }

    /// Toda página padrão (host de papéis de parede da Galeria) tem a camada de widgets.
    private func widgetLayer(for info: ConnectedScreen) -> WidgetLayer? {
        guard resolvedURL(for: info.id) == nil else { return nil }
        let layer = store.widgets(for: info.id)
        let grid = WidgetGrid(width: info.size.width, height: info.size.height, layer: layer, iconsVisible: DesktopIcons.visible)
        let items = grid.arrange(layer.widgets, specs: widgetSpecs())
        return WidgetLayer(grid: grid, items: items, editing: isEditingWidgets, definitions: definitions(for: items))
    }

    /// Código compilado (ou o erro) de cada widget de arquivo usado nos itens.
    private func definitions(for items: [WidgetPlacement]) -> [String: WidgetPageDefinition] {
        var result: [String: WidgetPageDefinition] = [:]
        for id in Set(items.map(\.widget)) {
            if let widget = library.widget(id: id) {
                result[id] = WidgetPageDefinition(widget)
            } else {
                result[id] = WidgetPageDefinition(name: id, code: nil, css: nil, min: WidgetSize(w: 1, h: 1), max: WidgetSize(w: 12, h: 12),
                                                  error: String(localized: "Arquivo não encontrado (apagado ou renomeado)", bundle: .ui))
            }
        }
        return result
    }

    private func resolvedURL(for id: String) -> URL? {
        store.effectiveURL(for: id).flatMap(URLInput.normalize)
    }

    /// Dois monitores idênticos sem número de série podem ter o mesmo UUID.
    private func uniqueID(base: String, taken: Set<String>) -> String {
        var id = base
        var n = 2
        while taken.contains(id) {
            id = "\(base)#\(n)"
            n += 1
        }
        return id
    }
}
