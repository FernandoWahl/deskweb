import AppKit
import DeskWebCore

/// Ajustes › Agentes: liga o servidor local, guarda sessões e cards, instala hooks e atende o MCP.
final class AgentsController: ObservableObject {
    @Published private(set) var settings: AgentSettings
    @Published private(set) var status: LocalServer.Status = .stopped
    @Published private(set) var sessions: [AgentSession] = []
    @Published private(set) var cards: [InboxCard] = []
    /// Situação de cada agente, pelo nome que ele manda nos eventos.
    @Published private(set) var hooks: [String: HookState] = [:]
    /// Resultado da última instalação (para mostrar nos Ajustes).
    @Published var message: String?

    private let store: ScreenStore
    private weak var manager: WallpaperManager?
    private var agentStore = AgentStore()
    private var inbox = InboxStore()
    private let api: LocalAPI
    private let server: LocalServer
    private var timer: Timer?
    private var saveWork: DispatchWorkItem?

    static var folder: URL { WidgetLibrary.defaultFolder.deletingLastPathComponent() }
    static var scriptURL: URL { folder.appendingPathComponent("deskweb-hook") }
    private static var connectionURL: URL { folder.appendingPathComponent("connection") }
    private static var stateURL: URL { folder.appendingPathComponent("agents-state.json") }
    private static func home(_ path: String) -> URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(path) }

    /// Os agentes que o DeskWeb sabe conectar e o arquivo que ele altera em cada um.
    static let files = ["claude": ".claude/settings.json", "codex": ".codex/config.toml", "cursor": ".cursor/hooks.json",
                        "agy": ".gemini/config/hooks.json", "gemini": ".gemini/settings.json",
                        "copilot": ".copilot/hooks/deskweb.json", "opencode": ".config/opencode/plugins/deskweb.js"]

    init(store: ScreenStore, manager: WallpaperManager) {
        self.store = store
        self.manager = manager
        let saved = store.agents
        settings = saved
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        api = LocalAPI(port: saved.port, token: saved.token, mcp: MCPServer(appVersion: version))
        server = LocalServer(api: api)
        api.handler = self
        api.mcp.actions = self
        server.onStatus = { [weak self] status in self?.status = status }
        loadState()
        refreshInstalled()
    }

    /// Chamado ao abrir o app.
    func start() {
        apply()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.expire() }
    }

    // MARK: - Ajustes

    func update(_ change: (inout AgentSettings) -> Void) {
        var next = settings
        change(&next)
        guard next != settings else { return }
        let restart = next.enabled != settings.enabled || next.port != settings.port || next.token != settings.token
        settings = next
        store.agents = next
        if restart { apply() } else { publish() }
    }

    func regenerateToken() {
        update { $0.token = AgentSettings.newToken() }
    }

    var address: String { "http://127.0.0.1:\(settings.port)" }

    /// Comando para registrar o MCP no Claude Code, com o token.
    var claudeMCPCommand: String {
        "claude mcp add --transport http --scope user deskweb \(address)/mcp --header \"Authorization: Bearer \(settings.token)\""
    }

    /// Entrada do mcp.json do Cursor, com o token.
    var mcpConfiguration: String {
        """
        {
          "mcpServers": {
            "deskweb": {
              "url": "\(address)/mcp",
              "headers": { "Authorization": "Bearer \(settings.token)" }
            }
          }
        }
        """
    }

    /// Põe um aviso de teste na mesa, para adaptar em scripts, na CI e no n8n.
    var cardExample: String {
        """
        curl -s \(address)/v1/cards \\
          -H "Authorization: Bearer \(settings.token)" \\
          -d '{"id":"teste","title":"Build ok","text":"DeskWeb","level":"ok","source":"script","ttl":600}'
        """
    }

    private func apply() {
        if settings.enabled && settings.token.isEmpty {
            settings.token = AgentSettings.newToken()
            store.agents = settings
        }
        api.port = settings.port
        api.token = settings.token
        if settings.enabled {
            writeSupportFiles()
            server.start(port: settings.port)
        } else {
            server.stop()
            try? FileManager.default.removeItem(at: Self.connectionURL) // o hook sai na hora, sem tentar conectar
        }
        publish()
    }

    /// Script dos hooks e o arquivo com porta e token (600), ao lado da pasta de widgets.
    private func writeSupportFiles() {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try AgentHookScript.source.write(to: Self.scriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: Self.scriptURL.path)
            let connection = AgentHookScript.connection(port: settings.port, token: settings.token)
            try connection.write(to: Self.connectionURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.connectionURL.path)
        } catch {
            NSLog("DeskWeb: não foi possível gravar os arquivos dos agentes: \(error)")
            message = String(localized: "Não foi possível gravar o script dos hooks: \(error.localizedDescription)", bundle: .ui)
        }
    }

    // MARK: - Hooks dos agentes

    func refreshInstalled() {
        func state(_ source: String, _ read: ([String: Any]) -> HookState) -> HookState {
            Self.readJSON(Self.home(Self.files[source]!)).map(read) ?? .off
        }
        func text(_ source: String) -> String { (try? String(contentsOf: Self.home(Self.files[source]!), encoding: .utf8)) ?? "" }
        hooks = [
            "claude": state("claude", GroupedHooks.claude.state),
            "codex": CodexNotify.isInstalled(in: text("codex")) ? .connected : .off,
            "cursor": state("cursor") { CursorHooks.isInstalled(in: $0) ? .connected : .off },
            "agy": state("agy") { AntigravityHooks.isInstalled(in: $0) ? .connected : .off },
            "gemini": state("gemini", GroupedHooks.gemini.state),
            "copilot": text("copilot").contains(AgentHookScript.marker) ? .connected : .off,
            "opencode": text("opencode").contains(AgentHookScript.marker) ? .connected : .off,
        ]
    }

    private static func readJSON(_ url: URL) -> [String: Any]? {
        (try? Data(contentsOf: url)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    }

    func connect(_ source: String, name: String) {
        guard let file = Self.files[source] else { return }
        let url = Self.home(file), script = Self.scriptURL.path
        var done = String(localized: "\(name) conectado. Vale para as sessões abertas daqui em diante.", bundle: .ui)
        do {
            writeSupportFiles()
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            switch source {
            case "claude": try editJSON(url) { GroupedHooks.claude.install(into: $0, script: script) }
            case "gemini": try editJSON(url) { GroupedHooks.gemini.install(into: $0, script: script) }
            case "cursor": try editJSON(url) { CursorHooks.install(into: $0, script: script) }
            case "agy": try editJSON(url) { AntigravityHooks.install(into: $0, script: script) }
            case "copilot": try Self.writeJSON(CopilotHooks.file(script: script), to: url)
            case "opencode":
                guard let template = Bundle.main.url(forResource: "opencode-plugin", withExtension: "js") else { throw CocoaError(.fileNoSuchFile) }
                try OpenCodePlugin.file(template: String(contentsOf: template, encoding: .utf8), connection: Self.connectionURL.path)
                    .write(to: url, atomically: true, encoding: .utf8)
            default:
                let current = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                switch CodexNotify.install(into: current, script: script) {
                case .alreadyInstalled: break
                case .conflict(let existing):
                    done = String(localized: "O ~/.codex/config.toml já tem um notify de outro programa (\(existing)). Não mexi nele.", bundle: .ui)
                case .installed(let toml):
                    if !current.isEmpty { try backup(url) }
                    try toml.write(to: url, atomically: true, encoding: .utf8)
                }
            }
            message = done
        } catch let error as DeskActionError {
            message = error.message
        } catch {
            message = String(localized: "Não foi possível conectar: \(error.localizedDescription)", bundle: .ui)
        }
        refreshInstalled()
    }

    func disconnect(_ source: String, name: String) {
        guard let file = Self.files[source] else { return }
        let url = Self.home(file)
        do {
            switch source {
            case "claude": try editJSON(url, GroupedHooks.claude.remove)
            case "gemini": try editJSON(url, GroupedHooks.gemini.remove)
            case "cursor": try editJSON(url, CursorHooks.remove)
            case "agy": try editJSON(url, AntigravityHooks.remove)
            default: try FileManager.default.removeItem(at: url) // o arquivo é só do DeskWeb
            }
            message = String(localized: "\(name) desconectado.", bundle: .ui)
        } catch let error as DeskActionError {
            message = error.message
        } catch {
            message = String(localized: "Não foi possível desconectar: \(error.localizedDescription)", bundle: .ui)
        }
        refreshInstalled()
    }

    /// Lê o JSON (vazio se não existe), guarda uma cópia, aplica `transform` e grava.
    private func editJSON(_ url: URL, _ transform: ([String: Any]) -> [String: Any]) throws {
        var current: [String: Any] = [:]
        if let data = try? Data(contentsOf: url), !data.isEmpty {
            guard let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw DeskActionError(String(localized: "O \((url.path as NSString).abbreviatingWithTildeInPath) não é um objeto JSON.", bundle: .ui))
            }
            current = parsed
            try backup(url)
        }
        try Self.writeJSON(transform(current), to: url)
    }

    private static func writeJSON(_ object: [String: Any], to url: URL) throws {
        try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            .write(to: url, options: .atomic)
    }

    /// Cópia ao lado do arquivo: `settings.json.deskweb-backup`.
    private func backup(_ url: URL) throws {
        let copy = url.appendingPathExtension("deskweb-backup")
        try? FileManager.default.removeItem(at: copy)
        try FileManager.default.copyItem(at: url, to: copy)
    }

    // MARK: - Estado

    func clearCards() {
        if inbox.removeAll() { changed() }
    }

    func removeCardFromSettings(_ id: String) {
        if inbox.remove(id: id) { changed() }
    }

    /// Vale para o projeto da sessão: a sessão some, o projeto fica.
    func editProject(of session: AgentSession, _ change: (inout AgentProject) -> Void) {
        guard let stored = agentStore.sessions.first(where: { $0.id == session.id }) else { return }
        update { $0.editProject(of: stored, change) }
        manager?.refreshContexts()
    }

    func unmute(project path: String) {
        update { settings in
            settings.projects = settings.projects.compactMap { project in
                var project = project
                if project.path == path { project.muted = false }
                return project.muted || project.pinned || !project.alias.isEmpty ? project : nil
            }
        }
        manager?.refreshContexts()
    }

    func setMuted(_ muted: Bool, session id: String) {
        agentStore.setMuted(muted, session: id)
        changed()
    }

    /// Clique na sessão, na mesa. No iTerm abre a aba dela; nos outros, traz o app para a frente.
    func open(session id: String) {
        guard let session = agentStore.sessions.first(where: { $0.id == id }), let app = session.app else { return }
        if app == "com.googlecode.iterm2", let terminal = session.terminal, let url = URL(string: "iterm2:reveal?sessionid=\(terminal)"),
           NSWorkspace.shared.open(url) { return }
        manager?.openApp(app)
    }

    func answer(card id: String, _ answer: String) {
        if inbox.answer(id: id, answer) { changed() }
    }

    func forgetSessions() {
        agentStore = AgentStore()
        changed()
    }

    private func expire() {
        let a = agentStore.expire(forgetAfterMinutes: settings.forgetAfterMinutes)
        let b = inbox.expire()
        if a || b { changed() }
    }

    /// Algo mudou: atualiza os Ajustes, as páginas (`deskweb:change`) e grava em disco daqui a pouco.
    private func changed() {
        publish()
        manager?.refreshContexts()
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveState() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func publish() {
        sessions = agentStore.board(settings.projects)
        cards = inbox.sorted
    }

    /// O que vai para as páginas: vazio com a conexão desligada. Os cards também chegam pelo ntfy, que não depende dela.
    var contextAgents: [AgentSession] { settings.enabled ? agentStore.board(settings.projects).filter { $0.muted != true } : [] }
    var contextInbox: [InboxCard] { settings.enabled || manager?.ntfy.isActive == true ? inbox.sorted : [] }

    private struct SavedState: Codable {
        var agents: AgentStore
        var inbox: InboxStore
    }

    private func loadState() {
        guard let data = try? Data(contentsOf: Self.stateURL) else { return }
        do {
            let saved = try JSONDecoder().decode(SavedState.self, from: data)
            agentStore = saved.agents
            inbox = saved.inbox
            agentStore.expire(forgetAfterMinutes: settings.forgetAfterMinutes)
            inbox.expire()
        } catch {
            NSLog("DeskWeb: estado dos agentes ilegível, começando do zero: \(error)")
        }
        publish()
    }

    private func saveState() {
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(SavedState(agents: agentStore, inbox: inbox)).write(to: Self.stateURL, options: .atomic)
        } catch {
            NSLog("DeskWeb: não foi possível gravar o estado dos agentes: \(error)")
        }
    }
}

// MARK: - API local

extension AgentsController: LocalAPIHandler {
    func receive(_ event: AgentEvent) {
        if agentStore.apply(event) { changed() }
    }

    func upsertCard(_ input: InboxCardInput) -> InboxCard {
        let card = inbox.upsert(input)
        changed()
        return card
    }

    func removeCard(id: String) -> Bool {
        let removed = inbox.remove(id: id)
        if removed { changed() }
        return removed
    }

    func clearCards() -> Bool {
        let removed = inbox.removeAll()
        if removed { changed() }
        return removed
    }
}

// MARK: - MCP

extension AgentsController: DeskActions {
    func desk() -> [String: Any] {
        guard let manager else { return [:] }
        let screens: [[String: Any]] = manager.connected.map { info in
            let layer = store.widgets(for: info.id)
            var screen: [String: Any] = [
                "id": info.id, "index": info.index, "name": manager.title(of: info), "profile": store.profileID(for: info.id),
                "widgets": layer.widgets.map { ["instance": $0.id, "widget": $0.widget, "x": $0.x, "y": $0.y, "w": $0.w, "h": $0.h] },
            ]
            let shows = store.content(for: info.id).kind
            screen["shows"] = shows.rawValue
            if let url = store.effectiveURL(for: info.id) {
                screen["url"] = url
                screen["note"] = "Shows a custom URL: widgets are not visible on this screen."
            } else {
                screen["page"] = store.pageSettings(on: info.id).template.rawValue
                if shows == .nothing { screen["note"] = "Shows nothing from DeskWeb: widgets are not visible on this screen." }
            }
            let desks = manager.fixedDesks(of: info)
            if !desks.isEmpty {
                screen["desks"] = desks.map { desk in
                    ["index": desk.index, "profile": store.profileID(for: desk.id), "shows": store.content(for: desk.id).kind.rawValue, "inView": desk.inView]
                }
            }
            return screen
        }
        let library: [[String: Any]] = manager.library.widgets.map { widget in
                var item: [String: Any] = ["id": widget.id, "title": widget.title, "kind": "user"]
                if let manifest = widget.compiled?.manifest {
                    item["size"] = ["default": [manifest.size.default.w, manifest.size.default.h],
                                    "min": [manifest.size.min.w, manifest.size.min.h], "max": [manifest.size.max.w, manifest.size.max.h]]
                    item["options"] = manifest.options.map(\.key)
                }
                if let error = widget.error { item["error"] = error.text }
                return item
            }
        return [
            "screens": screens,
            "activeProfile": store.activeProfileID,
            "profiles": store.profiles.map { ["id": $0.id, "name": $0.name] },
            "widgets": library,
            "agents": LocalAPI.jsonArray(sessions),
            "cards": LocalAPI.jsonArray(inbox.sorted),
        ]
    }

    func postCard(_ input: InboxCardInput) -> InboxCard {
        upsertCard(input)
    }

    func widgetGuide() -> String {
        guard let url = Bundle.main.url(forResource: "WIDGETS", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "The widget guide is not bundled in this build. See https://github.com/FernandoWahl/deskweb/blob/main/docs/WIDGETS.md"
        }
        return text
    }

    func readWidget(id: String) throws -> String {
        guard let widget = manager?.library.widget(id: id) else { throw DeskActionError("No widget with id \(id)") }
        return try String(contentsOf: widget.file, encoding: .utf8)
    }

    func saveWidget(name: String, source: String, replacing: String?) throws -> WidgetSaveResult {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        let saved: LibraryWidget
        do {
            saved = try manager.library.save(source: source, name: name, replacing: replacing)
        } catch let error as WidgetCompileError {
            throw DeskActionError(error.text)
        }
        manager.reloadLibrary()
        if saved.error == nil {
            notice(String(localized: "Widget \"\(saved.title)\" salvo por um agente", bundle: .ui), String(localized: "Arquivo \(saved.fileName)", bundle: .ui))
        }
        return WidgetSaveResult(id: saved.id, file: saved.fileName, error: saved.error?.text)
    }

    func addWidget(_ widget: String, screen: String?, options: [String: Any]?) throws -> [String: Any] {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        let info = try resolveScreen(screen)
        guard manager.widgetSpecs()[widget] != nil else {
            throw DeskActionError("Unknown or broken widget \(widget). Use get_desk to see ids and compile errors.")
        }
        let before = Set(store.widgets(for: info.id).widgets.map(\.id))
        guard manager.addWidget(widget, to: info.id) != nil else { throw DeskActionError("No free space for this widget on screen \(info.index)") }
        guard let placed = store.widgets(for: info.id).widgets.first(where: { !before.contains($0.id) }) else {
            throw DeskActionError("The widget was not placed")
        }
        if let options, !options.isEmpty {
            manager.setOptions(options.compactMapValues(WidgetOptionValue.init(json:)), for: placed.id, on: info.id)
        }
        let title = manager.widgetSpecs()[widget]?.title ?? widget
        notice(String(localized: "\(title) posto na tela \(info.index) por um agente", bundle: .ui), nil)
        var result: [String: Any] = ["instance": placed.id, "screen": info.index, "x": placed.x, "y": placed.y, "w": placed.w, "h": placed.h]
        let onScreen = store.profileID(for: info.id)
        let other = manager.fixedDesks(of: info).first { $0.inView }.map { store.profileID(for: $0.id) }.flatMap { $0 == onScreen ? nil : $0 }
        result["warning"] = DeskNotes.hidden(store.content(for: info.id).kind, deskProfile: other.map(profileName))
        return result
    }

    func removeWidget(instance: String, screen: String?) throws {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        let info = try resolveScreen(screen)
        guard store.widgets(for: info.id).widgets.contains(where: { $0.id == instance }) else {
            throw DeskActionError("No widget instance \(instance) on screen \(info.index)")
        }
        manager.removeWidget(instance, from: info.id)
    }

    func deleteWidget(id: String) throws {
        guard let manager, let widget = manager.library.widget(id: id) else { throw DeskActionError("No widget with id \(id)") }
        try manager.deleteLibraryWidget(widget)
        notice(String(localized: "Widget \"\(widget.title)\" apagado por um agente", bundle: .ui), String(localized: "O arquivo está no Lixo.", bundle: .ui))
    }

    func updateWidget(instance: String, screen: String?, change: WidgetChange) throws -> [String: Any] {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        let info = try resolveScreen(screen)
        let item = try manager.changeWidget(instance, on: info.id, change)
        let title = manager.widgetSpecs()[item.widget]?.title ?? item.widget
        notice(String(localized: "\(title) mudado na tela \(info.index) por um agente", bundle: .ui), nil)
        return ["instance": item.id, "screen": info.index, "x": item.x, "y": item.y, "w": item.w, "h": item.h]
    }

    @MainActor
    func takePhoto(screen: String?, instance: String?) async throws -> Data {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        return try await manager.photo(of: try resolveScreen(screen), instance: instance)
    }

    func setScreenURL(screen: String?, url: String?) throws -> [String: Any] {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        let info = try resolveScreen(screen)
        if let url, URLInput.normalize(url) == nil { throw DeskActionError("Invalid URL: \(url)") }
        store.setURL(url, for: info.id)
        store.setContent(nil, for: info.id) // senão a escolha feita em Telas esconderia a URL
        manager.refreshContexts()
        manager.applyURLs()
        NotificationCenter.default.post(name: .deskwebProfilesChanged, object: nil) // os Ajustes releem as URLs
        notice(url == nil ? String(localized: "Tela \(info.index) voltou à página padrão (por um agente)", bundle: .ui)
                          : String(localized: "Tela \(info.index) mostrando outra página (por um agente)", bundle: .ui), url)
        return ["screen": info.index, "url": url ?? NSNull()]
    }

    @MainActor
    func createBackup(folder: String?) async throws -> [String: Any] {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        let file = try await manager.autoBackup.createForAgent(folder: folder)
        notice(String(localized: "Backup criado por um agente", bundle: .ui), file.lastPathComponent)
        return ["file": file.path]
    }

    func activateProfile(_ profile: String) throws -> [String: Any] {
        guard let manager else { throw DeskActionError("DeskWeb is not ready") }
        guard let found = store.profiles.first(where: { $0.id == profile || $0.name.localizedCaseInsensitiveCompare(profile) == .orderedSame }) else {
            throw DeskActionError("No profile \(profile). Profiles: \(store.profiles.map(\.name).joined(separator: ", "))")
        }
        manager.activateProfile(found.id)
        notice(String(localized: "Perfil \(found.name) ativado por um agente", bundle: .ui), nil)
        let places = manager.connected.flatMap { info in
            [(id: info.id, screen: info.index, desk: Int?.none)] + manager.fixedDesks(of: info).map { ($0.id, info.index, $0.index) }
        }
        let kept = places.compactMap { place in
            store.fixedProfileID(for: place.id).flatMap { $0 == found.id ? nil : (place.screen, place.desk, profileName($0)) }
        }
        var result: [String: Any] = ["activeProfile": found.id, "name": found.name]
        result["warning"] = DeskNotes.unchanged(kept)
        return result
    }

    private func resolveScreen(_ value: String?) throws -> ConnectedScreen {
        let list = manager?.connected ?? []
        let found = try DeskNotes.find(value, in: list.map { .init(id: $0.id, index: $0.index, title: manager?.title(of: $0) ?? $0.name) })
        return list.first { $0.id == found.id } ?? list[0]
    }

    private func profileName(_ id: String) -> String { store.profile(id)?.name ?? id }

    /// Aviso curto na caixa de entrada sobre o que um agente mudou na mesa (some em 10 min).
    private func notice(_ title: String, _ text: String?) {
        _ = upsertCard(InboxCardInput(title: title, text: text, level: .info, source: "MCP", icon: "sparkles", ttl: 600))
    }
}
