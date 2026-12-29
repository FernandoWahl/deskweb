import AppKit
import DeskWebCore
import UniformTypeIdentifiers

struct ConnectedScreen {
    let id: String          // chave no ScreenStore (UUID, com sufixo se repetido)
    let displayUUID: String // UUID real do monitor, usado para achar o Space
    let name: String
    let index: Int          // 1 = tela principal
    let frame: CGRect       // posição entre os monitores, em pontos
    var desktop: SpaceResolver.Desktop? // só numa mesa com perfil próprio (`id` é um `DeskID`)
    var size: CGSize { frame.size } // para a grade de widgets
}

extension Notification.Name {
    /// Widgets de alguma tela mudaram (arrastados na página ou editados nos Ajustes).
    static let deskwebWidgetsChanged = Notification.Name("deskwebWidgetsChanged")
    /// A biblioteca de widgets de arquivo foi relida (arquivo criado, editado, importado ou apagado).
    static let deskwebWidgetLibraryChanged = Notification.Name("deskwebWidgetLibraryChanged")
    /// Perfil ativo trocado, ou perfis criados, renomeados ou apagados.
    static let deskwebProfilesChanged = Notification.Name("deskwebProfilesChanged")
    /// Papel de parede de um perfil (`object`, o id) trocado fora dos Ajustes (menu da mesa).
    static let deskwebPageChanged = Notification.Name("deskwebPageChanged")
    /// Um backup foi restaurado (ou desfeito): quem guarda cópia dos ajustes relê.
    static let deskwebBackupRestored = Notification.Name("deskwebBackupRestored")
    /// A cópia do "Desfazer restauração" foi criada, usada ou apagada.
    static let deskwebUndoChanged = Notification.Name("deskwebUndoChanged")
}

/// Mantém um ScreenWallpaper por tela conectada, em sincronia com o ScreenStore e com o Space ativo.
final class WallpaperManager {
    let store: ScreenStore
    private(set) var wallpapers: [String: ScreenWallpaper] = [:]
    private(set) var connected: [ConnectedScreen] = []
    /// Mesas com perfil diferente do da tela: cada uma tem a sua janela, por cima da que aparece em todas.
    private var desks: [ConnectedScreen] = []
    private var surfaces: [ConnectedScreen] { connected + desks }
    /// Modo interação ligado pelo atalho ou pelo menu (temporário).
    private var interactiveToggled = false
    /// Modo interação: temporário (atalho, menu, edição de widgets) ou fixo (Ajustes › Widgets).
    var isInteractive: Bool { isEnabled && (interactiveToggled || isInteractionPinned) }
    /// Modo interação fixo: a página fica sempre por cima dos ícones; vale também depois de reabrir o app.
    var isInteractionPinned: Bool { store.interactionPinned }
    /// Modo "Editar widgets": como o modo interação, mais a grade na página padrão.
    private(set) var isEditingWidgets = false
    private(set) var isEnabled: Bool
    private var spaceObserver: NSObjectProtocol?
    let monitor = SystemMonitor()
    /// Tempo na cidade do perfil ativo.
    let weather = WeatherMonitor()
    /// Tempo nas outras cidades, quando telas com perfil fixo usam papéis de parede de outro lugar.
    private var otherWeathers: [WeatherMonitor] = []
    let satellites = SatelliteMonitor()
    /// Música ou vídeo tocando (Ajustes › Monitoramento › Tocando agora).
    let nowPlaying = NowPlayingMonitor()
    /// Lab local da seção Desenvolvedor (Ajustes › Geral e Sobre).
    let lab = LabServer()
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
    private lazy var widgetPicker = WidgetPickerPanel(manager: self)
    /// Abre uma seção dos Ajustes (o AppDelegate liga ao controlador da janela).
    var openSettings: ((SettingsPane?) -> Void)?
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
    /// Fotos e vídeos do papel de parede em uso; as pastas são acompanhadas para o que entrar nelas aparecer sozinho.
    private var mediaSources = Set<String>()
    private var mediaWatchers: [FolderWatcher] = []
    /// Galeria de papéis de parede animados (`wallpapers/` no repositório).
    private(set) lazy var wallpaperGallery = WallpaperGalleryService(library: wallpaperLibrary) { [weak self] in self?.reloadWallpaperLibrary() }
    /// Ajustes › Agentes: servidor local, sessões dos agentes, cards e MCP.
    private(set) lazy var autoBackup = AutoBackupController(store: store, manager: self)
    private(set) lazy var agents = AgentsController(store: store, manager: self)
    /// Tópicos do ntfy assinados nas contas: cada mensagem vira card em Avisos na mesa.
    private(set) lazy var ntfy = NtfyController(store: store) { [weak self] input in _ = self?.agents.upsertCard(input) }
    /// Ajustes › Tela de bloqueio: foto parada do papel de parede como papel de parede do macOS.
    let lockScreen = LockScreenController()
    /// O que a última foto usou por tela; mudou, refaz.
    private var lockScreenContent: [String: WallpaperPageDefinition] = [:]
    /// Quadro escolhido em "Adicionar widget aqui…": o próximo widget adicionado nessa tela tenta ir para ele.
    private var pendingSpot: (screen: String, x: Int, y: Int)?
    private var carrying: Carry?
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
        nowPlaying.onUpdate = { [weak self] _ in
            self?.refreshContexts() // `deskweb:change` com o novo `nowPlaying`
        }
        satellites.onUpdate = { [weak self] _ in
            self?.refreshContexts() // `deskweb:change` com a órbita nova da ISS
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
            self?.spaceChanged()
        }
    }

    deinit {
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
    }

    /// Desativado: fecha janelas e páginas (o app continua na barra de menu). Ativado: recria tudo.
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        if !enabled { setEditingWidgets(false); setInteractive(false) } // o modo fixo volta ao ativar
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

    /// Apresentação: liga Calendários e/ou Lembretes; o pedido de permissão do macOS vem em seguida.
    func enableAgenda(calendar: Bool, reminders: Bool) {
        var system = store.systemSettings
        if calendar { system.calendar = true }
        if reminders { system.reminders = true }
        store.systemSettings = system
        applySystemSettings()
    }

    /// Apresentação: a cidade passa a seguir o Mac, o que pede a permissão de Localização.
    func enableFollowLocation() {
        store.followsLocation = true
        applySystemSettings()
    }

    /// Liga, desliga ou reconfigura a coleta de métricas conforme os ajustes e o estado do app.
    func applySystemSettings() {
        let system = store.systemSettings
        monitor.apply(system, running: isEnabled)
        // A agenda também é lida para reuniões e feriados da troca automática de perfis (sem ir para a página).
        agenda.apply(calendar: system.calendar || automation.needsCalendar, reminders: system.reminders, running: isEnabled)
        location.apply(wanted: isEnabled && store.followsLocation)
        nowPlaying.apply(enabled: isEnabled && system.nowPlaying)
        let page = live(store.pageSettings)
        energy.settings = page.energy
        let place = weatherPlace(page)
        weather.apply(enabled: isEnabled && place != nil,
                      latitude: place?.latitude ?? page.latitude, longitude: place?.longitude ?? page.longitude)
        applyOtherWeathers()
        // Os Céus mostram a ISS passando: a órbita só é buscada com um deles em alguma tela.
        satellites.apply(enabled: isEnabled && pagesInUse.contains { manifest(of: $0)?.category == .sky })
        lockScreen.settings = page.lockScreen
        lockScreenContentMaybeChanged()
    }

    private struct Place: Hashable {
        let latitude: Double
        let longitude: Double
    }

    /// Onde o papel de parede da página quer saber o tempo; nil quando ele não mostra.
    private func weatherPlace(_ page: PageSettings) -> Place? {
        guard let manifest = manifest(of: page), manifest.capabilities.contains(.weather) else { return nil }
        let resolved = manifest.resolve(page.wallpaperOptions)
        guard resolved["weather"]?.bool == true else { return nil }
        let city = resolved["city"]?.city
        return Place(latitude: city?.lat ?? page.latitude, longitude: city?.lon ?? page.longitude)
    }

    private func applyOtherWeathers() {
        let main = weatherPlace(live(store.pageSettings))
        let places = isEnabled ? Set(pagesInUse.compactMap(weatherPlace)).subtracting([main].compactMap { $0 }) : []
        let sorted = places.sorted { ($0.latitude, $0.longitude) < ($1.latitude, $1.longitude) }
        while otherWeathers.count < sorted.count {
            let file = WeatherCache.defaultFile.deletingLastPathComponent().appendingPathComponent("weather-\(otherWeathers.count + 2).json")
            let monitor = WeatherMonitor(cache: WeatherCache(file: file))
            monitor.onUpdate = { [weak self] _ in self?.refreshContexts() }
            otherWeathers.append(monitor)
        }
        for (index, monitor) in otherWeathers.enumerated() {
            let place = sorted.indices.contains(index) ? sorted[index] : nil
            monitor.apply(enabled: place != nil, latitude: place?.latitude ?? 0, longitude: place?.longitude ?? 0)
        }
    }

    private func weather(for page: PageSettings) -> WeatherSnapshot? {
        guard let place = weatherPlace(page) else { return weather.latest }
        return ([weather] + otherWeathers).first { $0.serves(latitude: place.latitude, longitude: place.longitude) }?.latest
    }

    private func manifest(of page: PageSettings) -> WallpaperManifest? {
        page.wallpaperId.flatMap { wallpaperLibrary.wallpaper(id: $0) }?.compiled?.manifest
    }

    /// A página do perfil ativo e a de cada tela conectada.
    private var pagesInUse: [PageSettings] {
        [live(store.pageSettings)] + surfaces.map { livePage(on: $0.id) }
    }

    /// Registra as telas conectadas e, se ativado, cria janelas para as novas,
    /// ajusta as existentes e fecha as desconectadas.
    func syncScreens() {
        followMedia()
        let spaces = Spaces.managedDisplays()
        var seen: [ConnectedScreen] = []
        var seenIDs = Set<String>()
        var showing = Set<String>()
        var pinned: [ConnectedScreen] = []

        for (offset, screen) in NSScreen.screens.enumerated() {
            let uuid = screen.stableID
            let id = uniqueID(base: uuid, taken: seenIDs)
            let info = ConnectedScreen(id: id, displayUUID: uuid, name: screen.localizedName, index: offset + 1,
                                       frame: screen.frame)
            seenIDs.insert(id)
            seen.append(info)
            store.register(id: id, name: info.name)
            let own = customDesks(of: info, spaces: spaces)
            pinned += own
            guard isEnabled else { continue }
            // "Nada": sem janela, aparece o papel de parede do macOS.
            for surface in [info] + own where store.content(for: surface.id).kind != .nothing {
                showing.insert(surface.id)
                show(surface, on: screen, context: makeContext(for: surface, spaces: spaces))
            }
            let empty = own.filter { store.content(for: $0.id).kind == .nothing }
            wallpapers[id]?.hide(on: Set(empty.compactMap { $0.desktop?.id }))
        }

        for id in wallpapers.keys where !showing.contains(id) {
            wallpapers[id]?.close()
            wallpapers[id] = nil
            energy.forget(screen: id)
        }
        let changed = surfaces.map(\.id) != (seen + pinned).map(\.id)
        connected = seen
        desks = pinned
        if changed { applySystemSettings() } // uma tela com perfil fixo pode pedir o tempo de outra cidade
        applyEnergy()
        lockScreenContentMaybeChanged()
    }

    /// Mesas da tela com um perfil que não é o dela.
    private func customDesks(of info: ConnectedScreen, spaces: [[String: Any]]) -> [ConnectedScreen] {
        SpaceResolver.desktops(in: spaces, displayUUID: info.displayUUID).compactMap { desktop in
            let id = DeskID.make(screen: info.id, desktop: desktop.uuid)
            guard store.profileID(for: id) != store.profileID(for: info.id) else { return nil }
            return ConnectedScreen(id: id, displayUUID: info.displayUUID, name: info.name, index: info.index,
                                   frame: info.frame, desktop: desktop)
        }
    }

    /// Mesas de cada tela conectada, para os Ajustes.
    func desktops(of screen: ConnectedScreen) -> [SpaceResolver.Desktop] {
        SpaceResolver.desktops(in: Spaces.managedDisplays(), displayUUID: screen.displayUUID)
    }

    /// Mesas da tela com perfil fixo, para os agentes. O `id` é um `DeskID`.
    func fixedDesks(of screen: ConnectedScreen) -> [(id: String, index: Int, inView: Bool)] {
        let spaces = Spaces.managedDisplays()
        let current = currentDesk(of: screen, spaces: spaces)
        return SpaceResolver.desktops(in: spaces, displayUUID: screen.displayUUID).compactMap { desktop in
            let id = DeskID.make(screen: screen.id, desktop: desktop.uuid)
            return store.fixedProfileID(for: id) == nil ? nil : (id, desktop.index, id == current)
        }
    }

    /// Trocou de mesa. Uma mesa com perfil pode ter sido criada, apagada ou levada para outra tela.
    private func spaceChanged() {
        carrying = nil // o destino pode ser outra mesa; o próximo movimento do ponteiro refaz
        let spaces = Spaces.managedDisplays()
        if connected.flatMap({ customDesks(of: $0, spaces: spaces) }).map(\.id) == desks.map(\.id) {
            refreshContexts()
        } else {
            syncScreens()
        }
    }

    /// Cria a janela da tela (ou da mesa) ou atualiza a que já existe.
    private func show(_ info: ConnectedScreen, on screen: NSScreen, context: DeskContext) {
        let id = info.id
        if let existing = wallpapers[id] {
            existing.update(screen: screen)
            existing.updateContext(context)
            return
        }
        let wallpaper = ScreenWallpaper(screen: screen, screenID: id, space: info.desktop?.id, context: context)
        wallpaper.onMessage = { [weak self] message in self?.handle(message, from: id) }
        wallpaper.onAccountRequest = { [weak self] call, reply in self?.accounts.perform(call, reply: reply) }
        wallpaper.onCoveredChange = { [weak self] covered in self?.energy.setCovered(covered, screen: id) }
        wallpaper.onPausedClick = { [weak self] in self?.energy.resumeNow() }
        wallpaper.mediaSources = { [weak self] in self?.mediaSources ?? [] }
        wallpaper.onFileDrop = { [weak self] urls, point in self?.dropFiles(urls, at: point, on: id) ?? false }
        wallpaper.contextMenu = { [weak self] point in
            guard let self else { return nil }
            return DesktopMenu(manager: self, screen: id, point: point).items()
        }
        if let latest = monitor.latest { wallpaper.updateSystem(latest) }
        wallpaper.load(resolvedURL(for: id))
        wallpaper.setInteractive(isInteractive)
        wallpapers[id] = wallpaper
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
            let page = livePage(on: info.id)
            let context = DeskContext(
                screen: .init(id: info.id, name: info.name, index: info.index),
                space: nil,
                interactive: false,
                settings: page,
                weather: weather(for: page),
                format: page.formats.resolved(system: .current),
                reducedMotion: true,
                wallpaper: wallpaper
            )
            return LockScreenJob(screenID: info.id, screen: screen, context: context)
        }
    }

    private func lockScreenDefinition(for info: ConnectedScreen) -> WallpaperPageDefinition? {
        guard let (item, options) = wallpaperInUse(on: info.id) else { return nil }
        return WallpaperPageDefinition.lockScreen(item, chosen: options)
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

    /// Pausa ou retoma cada tela conforme Ajustes › Energia. No modo interação temporário (e editando widgets),
    /// nunca pausa; no fixo, pausa como sempre e um clique na tela pausada a retoma.
    /// Movimento reduzido mudou: avisa as páginas.
    private func applyEnergy() {
        let delay = energy.pauseDelay
        let neverPause = interactiveToggled || isEditingWidgets
        for (id, wallpaper) in wallpapers {
            wallpaper.setPaused(!neverPause && energy.shouldPause(screen: id), delay: delay)
        }
        if energy.reducedMotion != lastReducedMotion {
            lastReducedMotion = energy.reducedMotion
            refreshContexts()
        }
    }

    /// Recalcula Space e modo interação e avisa as páginas (sem recarregar).
    func refreshContexts() {
        followMedia()
        let spaces = Spaces.managedDisplays()
        for info in surfaces {
            wallpapers[info.id]?.updateContext(makeContext(for: info, spaces: spaces))
        }
    }

    /// Recarrega só as telas cuja URL efetiva mudou (após editar a configuração) e abre ou fecha as que passaram a mostrar ou não algo.
    func applyURLs() {
        syncScreens()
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

    /// Com o modo fixo, o atalho não desliga nada.
    func toggleInteractive() {
        guard isEnabled, !isInteractionPinned else { return }
        setInteractive(!interactiveToggled)
    }

    /// Liga ou desliga o modo temporário; com o modo fixo, as janelas continuam por cima.
    func setInteractive(_ wanted: Bool) {
        interactiveToggled = wanted
        if !wanted { isEditingWidgets = false; carrying = nil; widgetOptions.close(); widgetPicker.close() }
        let interactive = isInteractive
        wallpapers.values.forEach { $0.setInteractive(interactive) }
        applyEnergy()
        refreshContexts()
        guard wanted else { return }

        NSApp.activate(ignoringOtherApps: true)
        let mouse = NSEvent.mouseLocation
        // Só as da mesa à vista: focar outra faria o macOS trocar de mesa.
        let visible = wallpapers.values.filter(\.isOnActiveSpace).sorted { $0.isPinned && !$1.isPinned }
        let target = visible.first { NSMouseInRect(mouse, $0.frame, false) } ?? visible.first
        target?.makeKey()
    }

    /// Liga ou desliga o modo interação fixo (quem chama já tirou os ícones do Finder da mesa).
    func setInteractionPinned(_ pinned: Bool) {
        guard pinned != store.interactionPinned else { return }
        store.interactionPinned = pinned
        let interactive = isInteractive
        wallpapers.values.forEach { $0.setInteractive(interactive) }
        applyEnergy()
        refreshContexts()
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
            applyEnergy()
            refreshContexts()
        } else if isEditingWidgets {
            setInteractive(false) // também zera isEditingWidgets e avisa as páginas
        }
    }

    // MARK: - Backup

    /// Tudo o que há neste Mac, para o backup e para o "Desfazer restauração". Os registros dos widgets ficam na página:
    /// quem os lê e troca é o `BackupController`.
    func currentBackup() throws -> Backup {
        let defaults = UserDefaults.standard
        let screens = connected.map { BackupScreen(id: $0.id, name: $0.name) }
        return Backup(
            appVersion: AppInfo.version,
            profiles: store.backupProfiles(connected: screens),
            wallpapers: BackupFiles(files: try BackupFolder.read(wallpaperLibrary.folder, extension: WallpaperLibrary.fileExtension),
                                    installs: Array(wallpaperGallery.installs.all.values)),
            widgets: BackupFiles(files: try BackupFolder.read(library.folder, extension: WidgetLibrary.fileExtension),
                                 installs: Array(gallery.installs.all.values)),
            settings: BackupSettings(metrics: store.systemSettings, formats: store.formats, energy: store.energy, agents: agents.settings,
                                     followsLocation: store.followsLocation,
                                     checksUpdates: defaults.object(forKey: UpdateChecker.Keys.automatic) as? Bool ?? true,
                                     updatesWallpapers: wallpaperGallery.autoUpdate),
            accounts: store.accounts
        )
    }

    /// Troca o que há neste Mac pelo que veio no backup (só as partes presentes) e atualiza tudo na hora.
    /// Os arquivos vão primeiro: são a única parte que pode falhar.
    func apply(_ backup: Backup) throws {
        setEditingWidgets(false)
        if let widgets = backup.widgets {
            try BackupFolder.replace(library.folder, extension: WidgetLibrary.fileExtension, with: widgets.files)
            gallery.installs.replace(with: widgets.installs)
        }
        if let wallpapers = backup.wallpapers {
            try BackupFolder.replace(wallpaperLibrary.folder, extension: WallpaperLibrary.fileExtension, with: wallpapers.files)
            wallpaperGallery.installs.replace(with: wallpapers.installs)
        }
        if let profiles = backup.profiles { store.restoreProfiles(profiles, connected: connected.map(\.id)) }
        if let accounts = backup.accounts { store.accounts = accounts }
        if let settings = backup.settings {
            store.systemSettings = settings.metrics
            store.formats = settings.formats
            store.energy = settings.energy
            store.followsLocation = settings.followsLocation
            UserDefaults.standard.set(settings.checksUpdates, forKey: UpdateChecker.Keys.automatic)
            wallpaperGallery.autoUpdate = settings.updatesWallpapers
            agents.update { current in
                let token = current.token // o token continua o deste Mac
                current = settings.agents
                current.token = token
            }
            AppLanguagePreference.apply(store.formats)
        }
        reloadLibrary()
        reloadWallpaperLibrary()
        applySystemSettings()
        automation.configure()
        ntfy.reload()
        refreshContexts()
        applyURLs()
        NotificationCenter.default.post(name: .deskwebProfilesChanged, object: nil)
        NotificationCenter.default.post(name: .deskwebWidgetsChanged, object: nil)
        NotificationCenter.default.post(name: .deskwebBackupRestored, object: nil)
    }

    // MARK: - Perfis

    var profiles: [Profile] { store.profiles }
    var activeProfileID: String { store.activeProfileID }

    /// Ativa um perfil escolhido por você: vale por cima das regras até o trecho mudar.
    func activateProfile(_ id: String) {
        let previous = store.activeProfileID
        guard id != previous, store.profile(id) != nil else { return }
        applyProfile(id)
        automation.noteManual(id, from: previous)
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

    /// Perfil fixo da tela (nil = volta a acompanhar o ativo) ou da mesa (nil = volta a ser igual à tela), na hora.
    func setProfile(_ profile: String?, on screen: String) {
        store.screenProfiles[screen] = profile
        applySystemSettings()
        refreshContexts()
        applyURLs()
        NotificationCenter.default.post(name: .deskwebProfilesChanged, object: nil)
    }

    /// Pedido de um widget de perfil na tela ou mesa `surface`.
    private func handle(_ command: ProfileCommand, from surface: String) {
        let screen = DeskID.screen(of: surface)
        let info = connected.first { $0.id == screen }
        let desk = DeskID.isDesk(surface) ? surface : info.flatMap { currentDesk(of: $0, spaces: Spaces.managedDisplays()) }
        switch command {
        case .settings:
            openSettings?(.profiles)
        case .resume:
            automation.resumeAutomatic()
        case .follow:
            setProfile(nil, on: desk.flatMap(store.fixedProfileID) != nil ? desk ?? screen : screen)
        case .activate(let id, let place, let widget):
            guard store.profile(id) != nil else { return }
            if let widget, !store.widgets(for: screen, in: id).widgets.contains(where: { $0.widget == widget }) {
                addWidget(widget, to: screen, profile: id)
            }
            if place == .desk {
                if let desk { setProfile(id, on: desk) }
                return
            }
            // Quem clicou quer ver a troca aqui: um perfil fixo mais específico deixa de valer.
            if let desk { store.screenProfiles[desk] = nil }
            setProfile(place == .screen ? id : nil, on: screen)
            if place == .all { activateProfile(id) }
        }
    }

    /// Id da mesa à vista na tela; nil num app em tela cheia.
    private func currentDesk(of info: ConnectedScreen, spaces: [[String: Any]]) -> String? {
        let current = SpaceResolver.current(in: spaces, displayUUID: info.displayUUID)?.id
        return SpaceResolver.desktops(in: spaces, displayUUID: info.displayUUID).first { $0.id == current }
            .map { DeskID.make(screen: info.id, desktop: $0.uuid) }
    }

    /// O que os widgets de perfil mostram na tela ou mesa.
    private func profileFeed(for info: ConnectedScreen, spaces: [[String: Any]]) -> ProfileFeed {
        let screen = DeskID.screen(of: info.id)
        let desk = info.desktop == nil ? currentDesk(of: info, spaces: spaces) : info.id
        let current = store.profileID(for: info.id)
        let onDesk = desk.flatMap(store.fixedProfileID) == current
        let list = store.profiles.map { profile in
            let shows = [.wallpaper, .media].contains(store.content(for: screen, in: profile.id).kind)
            return ProfileFeed.Item(profile, widgets: shows ? store.widgets(for: screen, in: profile.id).widgets.map(\.widget) : nil)
        }
        return ProfileFeed(
            list: list, current: current, active: store.activeProfileID,
            fixed: onDesk ? "desk" : store.fixedProfileID(for: screen) != nil ? "screen" : nil,
            desks: desk != nil && SpaceResolver.desktops(in: spaces, displayUUID: info.displayUUID).count > 1,
            automatic: store.schedule.enabled, chosen: automation.hasManualChoice, reason: automation.reason,
            history: automation.history, plan: automation.plan
        )
    }

    private let identify = IdentifyScreens()

    /// Mostra em cada monitor o número, o nome e o perfil dele.
    func identifyScreens() {
        identify.show(connected.map { screen in
            (screen.frame, screen.index, title(of: screen), store.profile(store.profileID(for: screen.id))?.name ?? "")
        })
    }

    /// O apelido da tela ou, sem ele, o nome do monitor.
    func title(of screen: ConnectedScreen) -> String { store.aliases[screen.id] ?? screen.name }

    // MARK: - Widgets
    // `profile` nil = o que vale na tela. Os Ajustes podem mexer num perfil que não está ativo.

    /// Grade da tela conectada, com o quadro escolhido para ela no perfil.
    func grid(for id: String, profile: String? = nil) -> WidgetGrid? {
        guard let info = connected.first(where: { $0.id == DeskID.screen(of: id) }) else { return nil }
        return WidgetGrid(width: info.size.width, height: info.size.height, layer: store.widgets(for: id, in: profile),
                          iconsVisible: DesktopIcons.visible)
    }

    /// Tamanhos de todos os widgets de arquivo que compilaram e dos atalhos (app, pasta, arquivo).
    func widgetSpecs() -> [String: WidgetSpec] {
        var specs: [String: WidgetSpec] = [:]
        for kind in DeskShortcut.Kind.allCases { specs[kind.widget] = DeskShortcut.spec }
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
        if let spot = pendingSpot, spot.screen == id, profile == nil {
            pendingSpot = nil
            for size in [spec.defaultSize, spec.minSize] {
                let placement = WidgetPlacement(widget: widget, x: spot.x, y: spot.y, w: size.w, h: size.h)
                if grid.fits(placement, among: layer.widgets) {
                    layer.widgets.append(placement)
                    saveWidgets(layer, for: id, profile: profile)
                    return placement.id
                }
            }
        }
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

    // MARK: - Menu da mesa (botão direito no modo interação)

    /// Grade e widgets da tela como a página os mostra; nil em tela com URL própria (sem camada de widgets).
    func layout(for id: String) -> (grid: WidgetGrid, items: [WidgetPlacement])? {
        guard resolvedURL(for: id) == nil, let grid = grid(for: id) else { return nil }
        return (grid, grid.arrange(store.widgets(for: id).widgets, specs: widgetSpecs()))
    }

    /// Põe um widget de arquivo no quadro `spot` (se couber) ou na primeira posição livre; abre as opções dele.
    func addWidgetHere(_ widget: String, on id: String, at spot: (x: Int, y: Int)?) {
        pendingSpot = spot.map { (id, $0.x, $0.y) }
        guard let instance = addWidget(widget, to: id) else { return NSSound.beep() }
        if library.widget(id: widget)?.compiled?.manifest.options.isEmpty == false {
            widgetOptions.show(instance: instance, screen: id)
        }
    }

    /// Abre a lista de widgets; com `spot`, o primeiro adicionado tenta ir para esse quadro.
    func showWidgetPicker(screen id: String, spot: (x: Int, y: Int)? = nil) {
        pendingSpot = spot.map { (id, $0.x, $0.y) }
        setEditingWidgets(true)
        widgetPicker.show(screen: id)
    }

    func resizeWidget(_ instance: String, to size: WidgetSize, on id: String) {
        guard let grid = grid(for: id) else { return }
        var layer = store.widgets(for: id)
        guard let index = layer.widgets.firstIndex(where: { $0.id == instance }) else { return }
        var changed = layer.widgets[index]
        changed.w = size.w
        changed.h = size.h
        guard grid.fits(changed, among: layer.widgets) else { return }
        layer.widgets[index] = changed
        saveWidgets(layer, for: id)
    }

    /// Cópia com as mesmas opções na primeira posição livre. Devolve false sem espaço.
    @discardableResult
    func duplicateWidget(_ instance: String, on id: String) -> Bool {
        guard let grid = grid(for: id) else { return false }
        var layer = store.widgets(for: id)
        guard let original = layer.widgets.first(where: { $0.id == instance }),
              let spot = grid.firstFree(WidgetSize(w: original.w, h: original.h), among: layer.widgets) else { return false }
        layer.widgets.append(WidgetPlacement(widget: original.widget, x: spot.x, y: spot.y, w: original.w, h: original.h,
                                             options: original.options))
        saveWidgets(layer, for: id)
        return true
    }

    // MARK: - Levar um widget para outra tela

    /// Widget arrastado para fora da tela dele, com o ponteiro sobre outra.
    private struct Carry {
        let item: WidgetPlacement
        let from: String
        let to: String
        let grid: WidgetGrid
        var spot = (x: -1, y: -1)
        var landing: WidgetPlacement?
    }

    /// As outras telas com widgets (a mesa à vista de cada uma), para o menu "Mover para".
    func moveTargets(for instance: String, on id: String) -> [(id: String, title: String, hasRoom: Bool)] {
        guard let item = layout(for: id)?.items.first(where: { $0.id == instance }) else { return [] }
        let spaces = Spaces.managedDisplays()
        return connected.filter { $0.id != DeskID.screen(of: id) }.compactMap { info in
            guard let target = widgetSurface(of: info, spaces: spaces) else { return nil }
            return (target, title(of: info), landing(of: item, on: target) != nil)
        }
    }

    /// Leva o widget, com tamanho e opções, para o perfil que vale na outra tela: perto de `spot` ou na primeira
    /// posição livre. Devolve false sem espaço.
    @discardableResult
    func moveWidget(_ instance: String, from source: String, to target: String, near spot: (x: Int, y: Int)? = nil) -> Bool {
        guard let item = layout(for: source)?.items.first(where: { $0.id == instance }),
              let landed = landing(of: item, on: target, near: spot) else { return false }
        if widgetOptions.instance == instance { widgetOptions.close() }
        // Primeiro entra lá, depois sai daqui: uma falha no meio duplica, não perde.
        var layer = store.widgets(for: target)
        layer.widgets.append(landed)
        saveWidgets(layer, for: target)
        removeWidget(instance, from: source)
        return true
    }

    private func landing(of item: WidgetPlacement, on target: String, near spot: (x: Int, y: Int)? = nil) -> WidgetPlacement? {
        grid(for: target)?.landing(of: item, spec: widgetSpecs()[item.widget], near: spot, among: store.widgets(for: target).widgets)
    }

    /// A tela ou a mesa à vista nela que recebe widgets; nil com uma URL ou "Nada".
    private func widgetSurface(of info: ConnectedScreen, spaces: [[String: Any]]) -> String? {
        let desk = currentDesk(of: info, spaces: spaces)
        let id = desks.first { $0.id == desk }?.id ?? info.id
        return wallpapers[id] != nil && resolvedURL(for: id) == nil ? id : nil
    }

    /// O ponteiro (em pontos da página `source`) saiu da tela com um widget: mostra na outra onde ele cairia.
    private func carry(_ instance: String, from source: String, x: Double, y: Double, grab: (x: Double, y: Double)) {
        guard isEditingWidgets, let frame = wallpapers[source]?.frame else { return }
        let point = NSPoint(x: frame.minX + x, y: frame.maxY - y)
        guard let info = connected.first(where: { $0.id != DeskID.screen(of: source) && NSMouseInRect(point, $0.frame, false) }) else {
            return setCarrying(nil)
        }
        var next: Carry
        if let current = carrying, current.item.id == instance, DeskID.screen(of: current.to) == info.id {
            next = current
        } else {
            let spaces = Spaces.managedDisplays()
            // Com um app em tela cheia ali, os widgets não aparecem: não há onde soltar.
            guard SpaceResolver.current(in: spaces, displayUUID: info.displayUUID)?.fullscreen != true,
                  let target = widgetSurface(of: info, spaces: spaces), let grid = grid(for: target),
                  let item = layout(for: source)?.items.first(where: { $0.id == instance }) else { return setCarrying(nil) }
            next = Carry(item: item, from: source, to: target, grid: grid)
        }
        let spot = next.grid.corner(of: WidgetSize(w: next.item.w, h: next.item.h), atX: point.x - info.frame.minX,
                                    y: info.frame.maxY - point.y, grab: grab)
        guard spot != next.spot else { return }
        next.spot = spot
        next.landing = landing(of: next.item, on: next.to, near: spot)
        setCarrying(next)
    }

    private func setCarrying(_ next: Carry?) {
        let changed = Set([carrying?.to, next?.to].compactMap { $0 })
        carrying = next
        guard !changed.isEmpty else { return }
        let spaces = Spaces.managedDisplays()
        for info in surfaces where changed.contains(info.id) {
            wallpapers[info.id]?.updateContext(makeContext(for: info, spaces: spaces))
        }
    }

    private func endCarry(drop: Bool) {
        guard let last = carrying else { return }
        setCarrying(nil)
        if drop, isEditingWidgets { moveWidget(last.item.id, from: last.from, to: last.to, near: last.spot) }
    }

    /// Papel de parede da Galeria escolhido pelo menu da mesa: vai para o perfil da tela (sem ela, o ativo), com as opções dele.
    func selectWallpaper(_ wallpaperID: String, on screen: String? = nil) {
        let profile = screen.map(store.profileID) ?? store.activeProfileID
        guard (screen.map(activeWallpaperID) ?? activeWallpaperID) != wallpaperID, let item = wallpaperLibrary.wallpaper(id: wallpaperID) else { return }
        if let screen, store.content(for: screen).kind == .media { store.setContent(ScreenContent(kind: .wallpaper), for: screen) }
        var page = store.pageSettings(in: profile)
        page.wallpaperId = wallpaperID
        if let manifest = item.compiled?.manifest {
            page.wallpaperOptions = manifest.resolvedOptions(from: page.wallpaperOptions)
        }
        store.setPageSettings(page, in: profile)
        applySystemSettings()
        refreshContexts()
        NotificationCenter.default.post(name: .deskwebPageChanged, object: profile)
    }

    var activeWallpaperID: String? { store.pageSettings.wallpaperId }
    func activeWallpaperID(on screen: String) -> String? { store.pageSettings(on: screen).wallpaperId }

    func isPaused(screen id: String) -> Bool { wallpapers[id]?.isPaused ?? false }

    func copySnapshot(of id: String) {
        wallpapers[id]?.snapshot { image in
            guard let image else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
        }
    }

    func removeWidget(_ instance: String, from id: String, profile: String? = nil) {
        var layer = store.widgets(for: id, in: profile)
        layer.widgets.removeAll { $0.id == instance }
        saveWidgets(layer, for: id, profile: profile)
    }

    /// O que um agente pediu para mudar num widget da tela. Devolve como ele ficou.
    func changeWidget(_ instance: String, on id: String, _ change: WidgetChange) throws -> WidgetPlacement {
        var layer = store.widgets(for: id)
        guard let grid = grid(for: id), let index = layer.widgets.firstIndex(where: { $0.id == instance }) else {
            throw DeskActionError("No widget instance \(instance) on this screen")
        }
        var item = change.applied(to: layer.widgets[index])
        if let spec = widgetSpecs()[item.widget], !(spec.minSize.w...spec.maxSize.w).contains(item.w) || !(spec.minSize.h...spec.maxSize.h).contains(item.h) {
            throw DeskActionError("This widget goes from \(spec.minSize.w)x\(spec.minSize.h) to \(spec.maxSize.w)x\(spec.maxSize.h)")
        }
        guard grid.fits(item, among: layer.widgets) else {
            throw DeskActionError("It does not fit there. The grid has \(grid.columns) columns and \(grid.rows) rows; see the other widgets in get_desk.")
        }
        if !change.options.isEmpty {
            let known = library.widget(id: item.widget)?.compiled?.manifest.options.map(\.key) ?? []
            if let wrong = change.options.keys.sorted().first(where: { !known.contains($0) }) {
                throw DeskActionError("No option \(wrong). Options: \(known.joined(separator: ", "))")
            }
            item.options = (item.options ?? [:]).merging(change.options) { $1 }
        }
        layer.widgets[index] = item
        saveWidgets(layer, for: id)
        return item
    }

    /// PNG do que a tela mostra agora, ou só de um widget. Página por URL fica de fora: pode ter dados de uma conta aberta.
    @MainActor
    func photo(of info: ConnectedScreen, instance: String?) async throws -> Data {
        guard let surface = widgetSurface(of: info, spaces: Spaces.managedDisplays()), let wallpaper = wallpapers[surface],
              let layout = layout(for: surface) else {
            throw DeskActionError("Screen \(info.index) shows a custom URL or nothing from DeskWeb: there is no picture of it")
        }
        var area = CGRect(origin: .zero, size: wallpaper.frame.size)
        if let instance {
            guard let item = layout.items.first(where: { $0.id == instance }) else {
                throw DeskActionError("No widget instance \(instance) in view on screen \(info.index)")
            }
            let frame = layout.grid.frame(of: item)
            area = CGRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
        }
        let image = await withCheckedContinuation { next in wallpaper.snapshot { next.resume(returning: $0) } }
        guard let image, let png = Self.png(image, area: area) else { throw DeskActionError("Could not take the picture") }
        return png
    }

    /// `area` em pontos, a partir do canto superior esquerdo. Até 1600 px no lado maior: além disso o agente não ganha nada.
    private static func png(_ image: NSImage, area: CGRect) -> Data? {
        let scale = min(2, 1600 / max(area.width, area.height))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(area.width * scale), pixelsHigh: Int(area.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let source = CGRect(x: area.minX, y: image.size.height - area.maxY, width: area.width, height: area.height)
        image.draw(in: CGRect(x: 0, y: 0, width: rep.pixelsWide, height: rep.pixelsHigh), from: source, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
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

    // MARK: - Atalhos de app, pasta e arquivo

    /// Ícones já desenhados, por caminho (o Finder demora para os de apps grandes).
    private var iconCache: [String: String] = [:]

    private func shortcutTiles(for items: [WidgetPlacement]) -> [String: ShortcutTile] {
        var tiles: [String: ShortcutTile] = [:]
        for item in items {
            guard let kind = DeskShortcut.kind(of: item.widget), let path = DeskShortcut.path(of: item) else { continue }
            let exists = FileManager.default.fileExists(atPath: path)
            tiles[item.id] = ShortcutTile(kind: kind, name: DeskShortcut.name(path: path),
                                          icon: exists ? icon(for: path) : nil, missing: !exists)
        }
        return tiles
    }

    private func icon(for path: String) -> String? {
        if let cached = iconCache[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        let side = 128
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let url = "data:image/png;base64," + png.base64EncodedString()
        iconCache[path] = url
        return url
    }

    /// Caminho do atalho da instância nesta tela.
    func shortcutPath(_ instance: String, on id: String) -> String? {
        store.widgets(for: id).widgets.first { $0.id == instance }.flatMap(DeskShortcut.path)
    }

    func openShortcut(_ instance: String, on id: String) {
        guard let path = shortcutPath(instance, on: id) else { return }
        guard FileManager.default.fileExists(atPath: path) else { return NSSound.beep() }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    func openApp(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            NSLog("DeskWeb: app não encontrado: \(bundleID)")
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Atalho para `url` no quadro `spot` (se couber) ou na primeira posição livre. Devolve false sem espaço.
    @discardableResult
    func addShortcut(_ url: URL, to id: String, at spot: (x: Int, y: Int)? = nil) -> Bool {
        guard let grid = grid(for: id) else { return false }
        var layer = store.widgets(for: id)
        let path = url.standardizedFileURL.path
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else { return false }
        let kind = DeskShortcut.kind(path: path, isDirectory: isDirectory.boolValue)
        var candidates: [(x: Int, y: Int)] = []
        if let spot { candidates.append(spot) }
        if let free = grid.firstFree(WidgetSize(w: 1, h: 1), among: layer.widgets) { candidates.append(free) }
        for place in candidates {
            let item = DeskShortcut.placement(path: path, kind: kind, x: place.x, y: place.y)
            if grid.fits(item, among: layer.widgets) {
                layer.widgets.append(item)
                saveWidgets(layer, for: id)
                return true
            }
        }
        return false
    }

    /// Arquivos soltos na mesa: cada um vira um atalho, a partir do quadro onde caíram. Só fotos e vídeos: pergunta antes.
    private func dropFiles(_ urls: [URL], at point: CGPoint, on id: String) -> Bool {
        guard layout(for: id) != nil else { return false } // tela com URL própria: o site decide
        guard !urls.isEmpty, urls.allSatisfy({ MediaFiles.isMedia($0.path) }) else {
            dropShortcuts(urls, at: point, on: id)
            return true
        }
        // Fora do arrasto: o Finder ficaria preso esperando a resposta.
        DispatchQueue.main.async { [weak self] in
            let alert = NSAlert()
            alert.messageText = urls.count == 1
                ? String(localized: "O que fazer com “\(urls[0].lastPathComponent)”?", bundle: .ui)
                : String(localized: "O que fazer com estes \(urls.count) arquivos?", bundle: .ui)
            alert.informativeText = String(localized: "Como fundo, eles ficam onde estão, sem cópia. Os vídeos tocam sem som.", bundle: .ui)
            alert.addButton(withTitle: String(localized: "Usar como fundo", bundle: .ui))
            alert.addButton(withTitle: String(localized: "Pôr na mesa como atalhos", bundle: .ui))
            alert.addButton(withTitle: String(localized: "Cancelar", bundle: .ui))
            NSApp.activate(ignoringOtherApps: true)
            switch alert.runModal() {
            case .alertFirstButtonReturn: self?.useAsBackground(urls.map(\.path), on: id)
            case .alertSecondButtonReturn: self?.dropShortcuts(urls, at: point, on: id)
            default: break
            }
        }
        return true
    }

    /// Baixa o papel de parede de fotos se faltar.
    func needPhotos(then done: @escaping () -> Void) {
        guard wallpaperLibrary.wallpaper(id: MediaFiles.wallpaper.id)?.compiled != nil else {
            guard let entry = wallpaperGallery.entry(id: MediaFiles.wallpaper.id) else {
                wallpaperGallery.refresh() // a lista guardada é antiga
                return backgroundFailed(String(localized: "A Galeria ainda não tem “Fotos e vídeos”. Tente de novo em instantes.", bundle: .ui))
            }
            return wallpaperGallery.install(entry) { [weak self] result in
                switch result {
                case .success: done()
                case .failure(let error): self?.backgroundFailed(GalleryService.describe(error))
                }
            }
        }
        done()
    }

    /// Põe em uso as fotos de `paths`, somadas às que a tela já mostrava: só nela, se ela tem fotos próprias, senão no perfil dela.
    private func useAsBackground(_ paths: [String], on screen: String) {
        needPhotos { [weak self] in self?.showPhotos(paths, on: screen) }
    }

    private func showPhotos(_ paths: [String], on screen: String) {
        var page = store.pageSettings(on: screen)
        let photos = MediaFiles.wallpaper
        let current = page.wallpaperId == photos.id ? page.wallpaperOptions?[photos.key]?.list ?? [] : []
        let all = current + paths.filter { !current.contains($0) }
        if store.content(for: screen).kind == .media {
            store.setContent(ScreenContent(kind: .media, media: all), for: screen)
        } else {
            page.wallpaperId = photos.id
            page.wallpaperOptions = (page.wallpaperOptions ?? [:]).merging([photos.key: .list(all)]) { $1 }
            store.setPageSettings(page, in: store.profileID(for: screen))
        }
        applySystemSettings()
        refreshContexts()
        NotificationCenter.default.post(name: .deskwebPageChanged, object: store.profileID(for: screen))
    }

    private func backgroundFailed(_ reason: String) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Não foi possível usar como fundo", bundle: .ui)
        alert.informativeText = reason
        alert.runModal()
    }

    private func dropShortcuts(_ urls: [URL], at point: CGPoint, on id: String) {
        guard let layout = layout(for: id) else { return }
        var spot = layout.grid.cell(atX: point.x, y: point.y)
        var added = false
        for url in urls.prefix(20) {
            if addShortcut(url, to: id, at: spot) { added = true }
            spot = nil
        }
        if !added { NSSound.beep() }
    }

    /// Pede um app ou uma pasta no painel do macOS e põe o atalho na mesa.
    func chooseShortcut(apps: Bool, on id: String, at spot: (x: Int, y: Int)?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = apps
        panel.canChooseDirectories = !apps
        panel.allowsMultipleSelection = true
        panel.treatsFilePackagesAsDirectories = false
        if apps {
            panel.allowedContentTypes = [.application]
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.message = String(localized: "Escolha os apps para pôr na mesa.", bundle: .ui)
        } else {
            panel.message = String(localized: "Escolha as pastas para pôr na mesa.", bundle: .ui)
        }
        panel.prompt = String(localized: "Adicionar", bundle: .ui)
        NSApp.activate(ignoringOtherApps: true)
        panel.level = .floating
        guard panel.runModal() == .OK else { return }
        var next = spot
        var added = false
        for url in panel.urls {
            if addShortcut(url, to: id, at: next) { added = true }
            next = nil
        }
        if !added { NSSound.beep() }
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

    /// Baixa da Galeria o que faltar, um de cada vez. O que não der fica de fora, com o motivo no registro.
    func installFromGallery(widgets: [String], wallpaper: String?, completion: @escaping () -> Void) {
        if let wallpaper, wallpaperLibrary.wallpaper(id: wallpaper) == nil, let entry = wallpaperGallery.entry(id: wallpaper),
           !wallpaperGallery.busy.contains(wallpaper) { // já baixando: `install` não avisaria o fim
            return wallpaperGallery.install(entry) { [weak self] result in
                if case .failure(let error) = result { NSLog("DeskWeb: %@ não foi baixado: %@", wallpaper, GalleryService.describe(error)) }
                self?.installFromGallery(widgets: widgets, wallpaper: nil, completion: completion)
            }
        }
        var rest = widgets
        while let id = rest.popLast() {
            guard library.widget(id: id) == nil, let entry = gallery.entry(id: String(id.dropFirst(LibraryWidget.prefix.count))),
                  !gallery.busy.contains(entry.id) else { continue }
            return gallery.install(entry) { [weak self] result in
                if case .failure(let error) = result { NSLog("DeskWeb: %@ não foi baixado: %@", id, GalleryService.describe(error)) }
                self?.installFromGallery(widgets: rest, wallpaper: nil, completion: completion)
            }
        }
        completion()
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
    /// Mostrar os ícones desliga o modo interação fixo (a página os cobriria).
    func setDesktopIconsVisible(_ visible: Bool) throws {
        try DesktopIcons.setVisible(visible)
        if visible { setInteractionPinned(false) }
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

    /// Menor e maior lado do quadro no modo automático (nil = padrão); a disposição é reajustada.
    func setCellLimits(min low: Int?, max high: Int?, for id: String, profile: String? = nil) {
        var layer = store.widgets(for: id, in: profile)
        layer.cellMin = low
        layer.cellMax = high
        rearrange(&layer, for: id, profile: profile)
    }

    private func rearrange(_ layer: inout ScreenWidgets, for id: String, profile: String? = nil) {
        if let info = connected.first(where: { $0.id == DeskID.screen(of: id) }) {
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
        case .carry(let instance, let x, let y, let grabX, let grabY):
            carry(instance, from: id, x: x, y: y, grab: (grabX, grabY))
        case .carryEnd(let drop):
            endCarry(drop: drop)
        case .addWidget:
            guard isEditingWidgets else { return }
            widgetPicker.show(screen: id)
        case .openWallpaperGallery:
            openSettings?(.wallpapers)
        case .open(let url):
            NSWorkspace.shared.open(url)
        case .openApp(let bundleID):
            openApp(bundleID)
        case .openAgent(let session):
            guard !isEditingWidgets else { return }
            agents.open(session: session)
        case .answer(let card, let answer):
            guard !isEditingWidgets else { return }
            agents.answer(card: card, answer)
        case .openShortcut(let instance):
            guard !isEditingWidgets else { return } // editando, o clique é para arrastar
            openShortcut(instance, on: id)
        case .media(let command):
            guard store.systemSettings.nowPlaying, !isEditingWidgets else { return }
            nowPlaying.send(command)
        case .profile(let command):
            guard !isEditingWidgets else { return }
            // Fora da mensagem: a troca pode fechar a janela que a mandou.
            DispatchQueue.main.async { [weak self] in self?.handle(command, from: id) }
        }
    }

    /// Contexto atual de cada tela conectada (mesmo com o DeskWeb desativado), para a tela de ajustes.
    func currentContexts() -> [String: DeskContext] {
        let spaces = Spaces.managedDisplays()
        return Dictionary(uniqueKeysWithValues: connected.map { ($0.id, makeContext(for: $0, spaces: spaces)) })
    }

    private func makeContext(for info: ConnectedScreen, spaces: [[String: Any]]) -> DeskContext {
        let layer = widgetLayer(for: info)
        let page = livePage(on: info.id)
        let activeWallpaper = wallpaperInUse(on: info.id).flatMap { WallpaperPageDefinition($0.item, chosen: $0.options) }
        let current = SpaceResolver.current(in: spaces, displayUUID: info.displayUUID)
        return DeskContext(
            screen: .init(id: DeskID.screen(of: info.id), name: info.name, index: info.index),
            space: info.desktop.map { .init(index: $0.index, id: $0.id, count: current?.count, fullscreen: false) } ?? current,
            interactive: isInteractive,
            settings: page,
            weather: weather(for: page),
            widgets: layer,
            format: page.formats.resolved(system: .current),
            reducedMotion: energy.reducedMotion,
            calm: automation.calm,
            agents: agents.contextAgents,
            inbox: agents.contextInbox,
            // Agenda é dado pessoal: só a página padrão (a dos widgets) recebe; páginas por URL, não. Lida só
            // para a troca de perfis (Monitoramento › Calendários desligado), também não vai para a página.
            calendar: layer == nil ? nil : store.systemSettings.calendar ? agenda.calendar : CalendarFeed(),
            reminders: layer == nil ? nil : agenda.reminders,
            wallpaper: activeWallpaper,
            accounts: layer == nil ? nil : Account.webLinks(store.accounts),
            // O que você ouve e assiste também é pessoal: mesma regra da agenda.
            nowPlaying: layer == nil || !store.systemSettings.nowPlaying ? nil : nowPlaying.latest,
            profiles: layer == nil ? nil : profileFeed(for: info, spaces: spaces),
            iss: satellites.latest
        )
    }

    /// Papel de parede que a tela mostra e as opções escolhidas; nil com uma URL.
    private func wallpaperInUse(on screen: String) -> (item: LibraryWallpaper, options: [String: WallpaperOptionValue]?)? {
        guard resolvedURL(for: screen) == nil else { return nil }
        let page = livePage(on: screen)
        guard let id = page.wallpaperId, !id.isEmpty, let item = wallpaperLibrary.wallpaper(id: id) else { return nil }
        return (item, page.wallpaperOptions)
    }

    private func livePage(on screen: String) -> PageSettings { live(store.pageSettings(on: screen)) }

    /// Com "Usar a localização do Mac" e o lugar já conhecido, a página na cidade onde o Mac está.
    private func live(_ page: PageSettings) -> PageSettings {
        guard store.followsLocation, let place = location.place else { return page }
        return CurrentLocation.apply(place, to: page, cityKeys: manifest(of: page)?.cityKeys ?? [])
    }

    private func followMedia() {
        let pages = [store.pageSettings] + surfaces.map { store.pageSettings(on: $0.id) }
        let sources = Set(pages.flatMap { manifest(of: $0)?.mediaSources(in: $0.wallpaperOptions) ?? [] })
        guard sources != mediaSources else { return }
        mediaSources = sources
        mediaWatchers = sources.filter(MediaFiles.isFolder).compactMap { folder in
            FolderWatcher(url: URL(fileURLWithPath: folder), latency: 2) { [weak self] in self?.refreshContexts() }
        }
    }

    /// Toda página padrão (host de papéis de parede da Galeria) tem a camada de widgets.
    private func widgetLayer(for info: ConnectedScreen) -> WidgetLayer? {
        guard resolvedURL(for: info.id) == nil else { return nil }
        let layer = store.widgets(for: info.id)
        let grid = WidgetGrid(width: info.size.width, height: info.size.height, layer: layer, iconsVisible: DesktopIcons.visible)
        let items = grid.arrange(layer.widgets, specs: widgetSpecs())
        return WidgetLayer(grid: grid, items: items, editing: isEditingWidgets,
                           definitions: definitions(for: items.filter { !DeskShortcut.isShortcut($0.widget) }),
                           shortcuts: shortcutTiles(for: items),
                           incoming: carrying.flatMap { $0.to == info.id ? IncomingWidget(spot: $0.landing) : nil })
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
