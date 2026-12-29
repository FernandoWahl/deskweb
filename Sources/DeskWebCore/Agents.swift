import Foundation

/// Ajustes › Agentes: conexão local (127.0.0.1) para agentes de IA, cards e MCP.
public struct AgentSettings: Codable, Equatable {
    public static let defaultPort = 47823

    /// Liga o servidor local. Desligado, nada escuta na rede.
    public var enabled: Bool
    public var port: Int
    /// Token Bearer exigido em toda chamada. Vazio = gerar ao ligar.
    public var token: String
    /// Sessões terminadas (ou paradas) somem da lista depois deste tempo.
    public var forgetAfterMinutes: Int
    /// MCP: pôr e tirar cards da mesa.
    public var allowCards: Bool
    /// MCP: criar, editar e pôr widgets nas telas.
    public var allowWidgets: Bool
    /// MCP: trocar a URL das telas e o perfil ativo.
    public var allowScreens: Bool
    /// Apelido, fixado e silenciado, por projeto.
    public var projects: [AgentProject]

    public init(enabled: Bool = false, port: Int = Self.defaultPort, token: String = "", forgetAfterMinutes: Int = 30,
                allowCards: Bool = true, allowWidgets: Bool = true, allowScreens: Bool = false, projects: [AgentProject] = []) {
        self.enabled = enabled
        self.port = port
        self.token = token
        self.forgetAfterMinutes = forgetAfterMinutes
        self.allowCards = allowCards
        self.allowWidgets = allowWidgets
        self.allowScreens = allowScreens
        self.projects = projects
    }

    /// Chaves ausentes ou inválidas ficam com o padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AgentSettings()
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? d.enabled
        let p = (try? c.decode(Int.self, forKey: .port)) ?? d.port
        port = (1024...65535).contains(p) ? p : d.port
        token = (try? c.decode(String.self, forKey: .token)) ?? d.token
        let m = (try? c.decode(Int.self, forKey: .forgetAfterMinutes)) ?? d.forgetAfterMinutes
        forgetAfterMinutes = max(1, m)
        allowCards = (try? c.decode(Bool.self, forKey: .allowCards)) ?? d.allowCards
        allowWidgets = (try? c.decode(Bool.self, forKey: .allowWidgets)) ?? d.allowWidgets
        allowScreens = (try? c.decode(Bool.self, forKey: .allowScreens)) ?? d.allowScreens
        projects = (try? c.decode([AgentProject].self, forKey: .projects)) ?? d.projects
    }

    /// Muda o que a pessoa escolheu para o projeto desta sessão. Sem escolha nenhuma, ele sai da lista.
    public mutating func editProject(of session: AgentSession, _ change: (inout AgentProject) -> Void) {
        var project = projects.last { $0 == AgentProject.of(session, in: projects) } ?? AgentProject(path: session.place)
        projects.removeAll { $0.path == project.path }
        change(&project)
        project.alias = project.alias.trimmingCharacters(in: .whitespacesAndNewlines)
        if !project.alias.isEmpty || project.pinned || project.muted { projects.append(project) }
    }

    /// Token novo: "dw_" + 32 caracteres hexadecimais aleatórios.
    public static func newToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255) }
        return "dw_" + bytes.map { String(format: "%02x", $0) }.joined()
    }
}

/// O que a pessoa escolheu para um projeto. Vale para as sessões abertas na pasta dele ou dentro dela.
public struct AgentProject: Codable, Equatable, Identifiable {
    /// A pasta, ou o nome do projeto quando a sessão não manda a pasta.
    public var path: String
    /// Vazio: o nome da pasta.
    public var alias: String
    public var pinned: Bool
    /// Fora dos widgets.
    public var muted: Bool

    public var id: String { path }

    public init(path: String, alias: String = "", pinned: Bool = false, muted: Bool = false) {
        self.path = path
        self.alias = alias
        self.pinned = pinned
        self.muted = muted
    }

    /// O projeto da sessão; com um dentro do outro, o de dentro.
    static func of(_ session: AgentSession, in projects: [AgentProject]) -> AgentProject? {
        projects.filter { session.place == $0.path || session.place.hasPrefix($0.path + "/") }.max { $0.path.count < $1.path.count }
    }
}

/// Milissegundos desde 1970 (o mesmo que `Date.now()` no JavaScript).
public typealias EpochMillis = Double

public extension Date {
    var epochMillis: EpochMillis { (timeIntervalSince1970 * 1000).rounded() }
}

/// O que um agente está fazendo, do ponto de vista de quem está na mesa.
public enum AgentState: String, Codable, CaseIterable {
    /// Recebeu um pedido ou está usando ferramentas.
    case working
    /// Precisa de você: pediu permissão ou está esperando resposta.
    case waiting
    /// Terminou a vez.
    case done
    /// Parou com erro.
    case error
    /// Sessão aberta, sem pedido ainda.
    case idle
}

/// O andamento da lista de tarefas de uma sessão.
public struct AgentTasks: Codable, Equatable {
    public var done: Int
    public var total: Int
}

/// Uma sessão de agente (Claude Code, Codex, Cursor, Antigravity ou outro que mande eventos).
public struct AgentSession: Codable, Equatable, Identifiable {
    /// "<fonte>:<id da sessão>"
    public var id: String
    /// "claude", "codex", "cursor", "agy", "gemini", "copilot" ou o nome mandado por quem usa o formato próprio ("opencode").
    public var source: String
    /// Nome da pasta do projeto (último pedaço do `cwd`); em `board`, o apelido, se houver.
    public var project: String
    public var cwd: String?
    public var state: AgentState
    /// O que está fazendo agora: pedido, ferramenta, mensagem de espera ou de erro.
    public var detail: String?
    /// Desde quando está no estado atual.
    public var since: EpochMillis
    /// Último evento recebido.
    public var updated: EpochMillis
    /// Id do app em que o agente roda (com.googlecode.iterm2), mandado pelo script dos hooks.
    public var app: String?
    /// Sessão do iTerm (`ITERM_SESSION_ID`), para o clique abrir a aba certa.
    public var terminal: String?
    /// Silenciada: fora dos widgets. Em `board`, também quando o projeto está silenciado.
    public var muted: Bool?
    /// Estes só vêm de `board`. `folder` é o nome da pasta, quando há apelido.
    public var folder: String?
    public var pinned: Bool?
    public var subagents: Int?
    public var tasks: AgentTasks?

    var place: String { cwd ?? project }

    public init(id: String, source: String, project: String, cwd: String? = nil, state: AgentState,
                detail: String? = nil, since: EpochMillis, updated: EpochMillis, app: String? = nil) {
        self.id = id
        self.source = source
        self.project = project
        self.cwd = cwd
        self.state = state
        self.detail = detail
        self.since = since
        self.updated = updated
        self.app = app
    }
}

/// Um evento já traduzido do formato de cada agente.
public struct AgentEvent: Equatable {
    public enum Change: Equatable {
        case state(AgentState)
        /// Atualiza só o detalhe (ex.: PostToolUse), mantendo o estado.
        case touch
        /// A sessão acabou (SessionEnd): sai da lista.
        case end
    }

    /// O que mudou nos subagentes ou na lista de tarefas da sessão.
    public enum Activity: Equatable {
        case agentStarted(String)
        /// Um subagente usou uma ferramenta: continua vivo.
        case agentSeen(String)
        case agentStopped(String)
        /// Concluída ou não; tarefa nova entra na lista.
        case task(String, done: Bool)
        case taskRemoved(String)
        /// A lista inteira, de uma vez.
        case tasks([Bool])
    }

    public var source: String
    public var session: String
    public var cwd: String?
    public var project: String?
    public var change: Change
    public var detail: String?
    /// Id do app em que o agente roda (cabeçalho `X-DeskWeb-App` do script dos hooks).
    public var app: String?
    /// Sessão do iTerm (cabeçalho `X-DeskWeb-Terminal`).
    public var terminal: String?
    public var activity: Activity?

    public init(source: String, session: String, cwd: String? = nil, project: String? = nil, change: Change, detail: String? = nil,
                activity: Activity? = nil) {
        self.source = source
        self.session = session
        self.cwd = cwd
        self.project = project
        self.change = change
        self.detail = detail
        self.activity = activity
    }

    /// `w0t1p2:` e o id da sessão, como o iTerm grava em `ITERM_SESSION_ID`.
    public static func terminal(_ text: String) -> String? {
        text.range(of: "^w[0-9]+t[0-9]+p[0-9]+:[0-9A-Fa-f-]{36}$", options: .regularExpression) == nil ? nil : text
    }

    public enum ParseError: Error, Equatable {
        case notJSON
        case missing(String)
        case unknownEvent(String)
    }

    /// Lê o corpo de `POST /v1/agents/events`. `source` vem da query (`claude`, `codex`, `cursor`, `agy`, `gemini` ou `copilot`); sem ela,
    /// o corpo é o formato próprio do DeskWeb: `{source, session, project?, cwd?, state, detail?}`.
    /// `event` e `cwd` vêm do script dos hooks (query `event` e cabeçalho `X-DeskWeb-Cwd`) para os agentes que
    /// não mandam o nome do evento ou a pasta no JSON.
    public static func parse(_ body: Data, source: String?, event: String? = nil, cwd: String? = nil) -> Result<AgentEvent, ParseError> {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return .failure(.notJSON) }
        switch source {
        case "claude": return claude(json)
        case "codex": return codex(json)
        case "cursor": return cursor(json, event: event, cwd: cwd)
        case "agy": return antigravity(json, event: event, cwd: cwd)
        case "gemini": return gemini(json)
        case "copilot": return copilot(json)
        default: return native(json)
        }
    }

    /// Hooks do Claude Code: o JSON que o hook recebe na entrada, sem mudar nada.
    static func claude(_ json: [String: Any]) -> Result<AgentEvent, ParseError> {
        guard let session = json["session_id"] as? String, !session.isEmpty else { return .failure(.missing("session_id")) }
        guard let name = json["hook_event_name"] as? String else { return .failure(.missing("hook_event_name")) }
        let cwd = json["cwd"] as? String
        func event(_ change: Change, _ detail: String? = nil, _ activity: Activity? = nil) -> Result<AgentEvent, ParseError> {
            .success(AgentEvent(source: "claude", session: session, cwd: cwd, change: change, detail: detail.map { clip($0) }, activity: activity))
        }
        let subagent = string(json, "agent_id")
        switch name {
        case "SessionStart":
            return event(.state(.idle))
        case "UserPromptSubmit":
            return event(.state(.working), json["prompt"] as? String)
        case "PreToolUse":
            let tool = json["tool_name"] as? String, input = json["tool_input"] as? [String: Any]
            return event(.state(.working), describeTool(tool, input), subagent.map(Activity.agentSeen) ?? tasks(tool, input))
        case "SubagentStart":
            return event(.touch, nil, subagent.map(Activity.agentStarted))
        case "SubagentStop":
            return event(.touch, nil, subagent.map(Activity.agentStopped))
        case "TaskCreated", "TaskCompleted":
            return event(.touch, nil, string(json, "task_id").map { .task($0, done: name == "TaskCompleted") })
        case "PostToolUse", "PreCompact":
            return event(.touch)
        case "Notification":
            return event(.state(.waiting), json["message"] as? String)
        case "Stop":
            return event(.state(.done))
        case "StopFailure":
            return event(.state(.error), (json["error"] as? String) ?? (json["message"] as? String))
        case "SessionEnd":
            return event(.end)
        default:
            return .failure(.unknownEvent(name))
        }
    }

    /// O que as ferramentas de tarefas do Claude Code mudam sem avisar por um evento próprio.
    private static func tasks(_ tool: String?, _ input: [String: Any]?) -> Activity? {
        switch tool {
        case "TodoWrite":
            return (input?["todos"] as? [[String: Any]]).map { .tasks($0.map { $0["status"] as? String == "completed" }) }
        case "TaskUpdate":
            guard let id = input.flatMap({ string($0, "taskId") }), let status = input?["status"] as? String else { return nil }
            return status == "deleted" ? .taskRemoved(id) : status == "completed" ? nil : .task(id, done: false)
        default:
            return nil
        }
    }

    /// Hooks do Gemini CLI (`~/.gemini/settings.json`).
    static func gemini(_ json: [String: Any]) -> Result<AgentEvent, ParseError> {
        guard let session = string(json, "session_id") else { return .failure(.missing("session_id")) }
        guard let name = string(json, "hook_event_name") else { return .failure(.missing("hook_event_name")) }
        let what: (Change, String?)
        switch name {
        case "SessionStart": what = (.state(.idle), nil)
        case "BeforeAgent": what = (.state(.working), string(json, "prompt"))
        case "BeforeTool": what = (.state(.working), describeTool(string(json, "tool_name"), json["tool_input"] as? [String: Any]))
        case "Notification": what = (.state(.waiting), string(json, "message"))
        case "AfterAgent": what = (.state(.done), nil)
        case "SessionEnd": what = (.end, nil)
        default: return .failure(.unknownEvent(name))
        }
        return .success(AgentEvent(source: "gemini", session: session, cwd: string(json, "cwd"), change: what.0, detail: what.1.map { clip($0) }))
    }

    /// Hooks do Copilot CLI (`~/.copilot/hooks/deskweb.json`), com os nomes de evento do VS Code. `notification` só existe
    /// no formato próprio dele.
    static func copilot(_ json: [String: Any]) -> Result<AgentEvent, ParseError> {
        guard let session = string(json, "session_id", "sessionId") else { return .failure(.missing("session_id")) }
        guard let name = string(json, "hook_event_name") else { return .failure(.missing("hook_event_name")) }
        let what: (Change, String?)
        switch name {
        case "SessionStart": what = (.state(.idle), nil)
        case "UserPromptSubmit": what = (.state(.working), string(json, "prompt"))
        case "PreToolUse": what = (.state(.working), describeTool(string(json, "tool_name"), json["tool_input"] as? [String: Any]))
        case "Notification":
            // Os outros tipos contam que algo em segundo plano acabou.
            let asks = ["permission_prompt", "elicitation_dialog"].contains(string(json, "notification_type"))
            what = asks ? (.state(.waiting), string(json, "message")) : (.touch, nil)
        case "Stop": what = (.state(.done), nil)
        case "ErrorOccurred":
            what = json["recoverable"] as? Bool == true ? (.touch, nil)
                : (.state(.error), (json["error"] as? [String: Any]).flatMap { string($0, "message") })
        case "SessionEnd": what = (.end, nil)
        default: return .failure(.unknownEvent(name))
        }
        return .success(AgentEvent(source: "copilot", session: session, cwd: string(json, "cwd"), change: what.0, detail: what.1.map { clip($0) }))
    }

    /// `notify` do Codex: chamado ao terminar a vez, com o JSON como argumento.
    static func codex(_ json: [String: Any]) -> Result<AgentEvent, ParseError> {
        let type = json["type"] as? String ?? ""
        guard type == "agent-turn-complete" else { return .failure(.unknownEvent(type)) }
        let session = (json["thread-id"] as? String) ?? (json["thread_id"] as? String) ?? (json["session-id"] as? String) ?? "codex"
        let cwd = (json["cwd"] as? String)
        return .success(AgentEvent(source: "codex", session: session, cwd: cwd, change: .state(.done),
                                   detail: (json["last-assistant-message"] as? String).map { clip($0) }))
    }

    /// Hooks do Cursor (`~/.cursor/hooks.json`, editor e `cursor-agent`): o JSON da entrada, com `hook_event_name`,
    /// `conversation_id` e `workspace_roots`.
    static func cursor(_ json: [String: Any], event: String?, cwd: String?) -> Result<AgentEvent, ParseError> {
        guard let name = string(json, "hook_event_name") ?? event, !name.isEmpty else { return .failure(.missing("hook_event_name")) }
        let session = string(json, "conversation_id", "session_id") ?? "cursor"
        let folder = string(json, "cwd") ?? firstPath(json, "workspace_roots") ?? cwd
        func result(_ change: Change, _ detail: String?) -> Result<AgentEvent, ParseError> {
            .success(AgentEvent(source: "cursor", session: session, cwd: folder, change: change, detail: detail.map { clip($0) }))
        }
        switch name {
        case "sessionStart":
            return result(.state(.idle), nil)
        case "beforeSubmitPrompt":
            return result(.state(.working), string(json, "prompt"))
        case "preToolUse":
            return result(.state(.working), describeTool(string(json, "tool_name"), json["tool_input"] as? [String: Any]))
        case "beforeShellExecution":
            return result(.state(.working), string(json, "command").map { "Shell: \($0)" })
        case "postToolUse", "postToolUseFailure", "afterShellExecution", "afterFileEdit", "afterAgentResponse":
            return result(.touch, nil)
        case "stop":
            // status: completed, aborted ou error.
            return string(json, "status") == "error" ? result(.state(.error), nil) : result(.state(.done), nil)
        case "sessionEnd":
            return result(.end, nil)
        default:
            return .failure(.unknownEvent(name))
        }
    }

    /// Hooks do Antigravity (`agy`, em `~/.gemini/config/hooks.json`). O nome do evento vem do script (o JSON pode
    /// não trazer); a conversa e a pasta, dos campos que existirem.
    static func antigravity(_ json: [String: Any], event: String?, cwd: String?) -> Result<AgentEvent, ParseError> {
        guard let name = event ?? string(json, "hook_event_name", "hookEventName"), !name.isEmpty else {
            return .failure(.missing("event"))
        }
        let session = string(json, "conversation_id", "conversationId", "session_id", "sessionId") ?? "agy"
        let folder = string(json, "cwd") ?? firstPath(json, "workspace_paths", "workspacePaths", "workspace_uris", "workspaceUris")
            ?? string(json, "workspace_uri", "workspaceUri").flatMap(path) ?? cwd
        func result(_ change: Change, _ detail: String?) -> Result<AgentEvent, ParseError> {
            .success(AgentEvent(source: "agy", session: session, cwd: folder, change: change, detail: detail.map { clip($0) }))
        }
        switch name {
        case "PreInvocation":
            return result(.state(.working), string(json, "prompt", "user_prompt", "userPrompt"))
        case "PreToolUse":
            let tool = string(json, "tool_name", "toolName", "name")
            let input = (json["tool_input"] ?? json["toolInput"] ?? json["args"] ?? json["arguments"]) as? [String: Any]
            return result(.state(.working), describeTool(tool, input))
        case "PostToolUse", "PostInvocation":
            return result(.touch, nil)
        case "Stop":
            return result(.state(.done), nil)
        default:
            return .failure(.unknownEvent(name))
        }
    }

    /// O primeiro texto não vazio entre as chaves, na ordem.
    private static func string(_ json: [String: Any], _ keys: String...) -> String? {
        for key in keys {
            if let value = json[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }

    /// O primeiro item de uma lista de pastas (caminho ou `file://`).
    private static func firstPath(_ json: [String: Any], _ keys: String...) -> String? {
        for key in keys {
            if let first = (json[key] as? [Any])?.first as? String, let folder = path(first) { return folder }
        }
        return nil
    }

    /// `file:///Users/eu/loja` → `/Users/eu/loja`; caminho comum fica como está.
    private static func path(_ text: String) -> String? {
        if text.hasPrefix("file://") { return URL(string: text)?.path }
        return text.hasPrefix("/") ? text : nil
    }

    /// Formato próprio, para qualquer outro agente ou script.
    static func native(_ json: [String: Any]) -> Result<AgentEvent, ParseError> {
        guard let source = json["source"] as? String, !source.isEmpty else { return .failure(.missing("source")) }
        guard let session = json["session"] as? String, !session.isEmpty else { return .failure(.missing("session")) }
        guard let raw = json["state"] as? String else { return .failure(.missing("state")) }
        let change: Change
        if raw == "end" { change = .end } else if let state = AgentState(rawValue: raw) { change = .state(state) } else {
            return .failure(.unknownEvent(raw))
        }
        return .success(AgentEvent(source: String(source.prefix(30)), session: session, cwd: json["cwd"] as? String,
                                   project: json["project"] as? String, change: change,
                                   detail: (json["detail"] as? String).map { clip($0) }))
    }

    /// "Bash: swift test", "Edit: App.swift", ou só o nome da ferramenta.
    static func describeTool(_ name: String?, _ input: [String: Any]?) -> String? {
        guard let name else { return nil }
        if let command = input?["command"] as? String { return "\(name): \(command)" }
        if let path = (input?["file_path"] as? String) ?? (input?["path"] as? String) {
            return "\(name): \((path as NSString).lastPathComponent)"
        }
        if let pattern = input?["pattern"] as? String { return "\(name): \(pattern)" }
        if let url = input?["url"] as? String { return "\(name): \(url)" }
        return name
    }

    /// Uma linha, até 160 caracteres.
    static func clip(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.count > 160 ? String(trimmed.prefix(159)) + "…" : trimmed
    }
}

/// Sessões dos agentes, em memória (o app grava em arquivo para sobreviver ao reinício).
public struct AgentStore: Codable, Equatable {
    /// Subagentes rodando (com a hora do último sinal) e tarefas de uma sessão.
    private struct Activity: Codable, Equatable {
        var agents: [String: EpochMillis] = [:]
        var tasks: [String: Bool] = [:]

        mutating func apply(_ change: AgentEvent.Activity, _ now: EpochMillis) {
            switch change {
            case .agentStarted(let id), .agentSeen(let id): agents[id] = now
            case .agentStopped(let id): agents[id] = nil
            case .task(let id, let done):
                // Uma tarefa nova com tudo pronto começa outra lista.
                if tasks[id] == nil, !tasks.isEmpty, tasks.values.allSatisfy({ $0 }) { tasks = [:] }
                tasks[id] = done
            case .taskRemoved(let id): tasks[id] = nil
            case .tasks(let list): tasks = Dictionary(uniqueKeysWithValues: list.enumerated().map { ("\($0.offset)", $0.element) })
            }
        }
    }

    /// Um subagente interrompido não avisa que parou.
    private static let agentSilence: EpochMillis = 15 * 60_000

    public private(set) var sessions: [AgentSession] = []
    private var activity: [String: Activity] = [:]

    public init(sessions: [AgentSession] = []) {
        self.sessions = sessions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessions = try c.decode([AgentSession].self, forKey: .sessions)
        activity = try c.decodeIfPresent([String: Activity].self, forKey: .activity) ?? [:] // não havia até a 0.35.0
    }

    /// Aplica um evento. Devolve false se nada mudou.
    @discardableResult
    public mutating func apply(_ event: AgentEvent, now: Date = Date()) -> Bool {
        let id = "\(event.source):\(event.session)"
        let index = sessions.firstIndex { $0.id == id }
        let ms = now.epochMillis
        var change = event.change
        // Um subagente em segundo plano não reabre a vez que já terminou.
        if case .agentSeen = event.activity, let index, sessions[index].state == .done { change = .touch }
        if let step = event.activity, index != nil || change != .touch { activity[id, default: Activity()].apply(step, ms) }
        switch change {
        case .end:
            guard let index else { return false }
            sessions.remove(at: index)
            activity[id] = nil
            return true
        case .touch:
            guard let index else { return false }
            sessions[index].updated = ms
            if let app = event.app { sessions[index].app = app; sessions[index].terminal = event.terminal }
            return true
        case .state(let state):
            let project = event.project ?? event.cwd.map { ($0 as NSString).lastPathComponent } ?? event.source
            if let index {
                var session = sessions[index]
                if session.state != state { session.since = ms }
                session.state = state
                // Sem detalhe novo, mantém o último (o pedido ou a ferramenta); só a espera sem motivo o apaga.
                if let detail = event.detail, !detail.isEmpty {
                    session.detail = detail
                } else if state == .waiting {
                    session.detail = nil
                }
                if let cwd = event.cwd { session.cwd = cwd; session.project = project }
                if let app = event.app { session.app = app; session.terminal = event.terminal }
                session.updated = ms
                sessions[index] = session
            } else {
                var session = AgentSession(id: id, source: event.source, project: project, cwd: event.cwd, state: state,
                                           detail: event.detail, since: ms, updated: ms, app: event.app)
                session.terminal = event.terminal
                sessions.append(session)
            }
            return true
        }
    }

    /// Tira as sessões terminadas, paradas ou com erro sem novidade há mais de `minutes`; e qualquer sessão
    /// sem evento há 12 horas (agente fechado sem SessionEnd). Os subagentes calados há 15 minutos saem da conta.
    @discardableResult
    public mutating func expire(now: Date = Date(), forgetAfterMinutes minutes: Int) -> Bool {
        let ms = now.epochMillis
        let quiet = Double(minutes) * 60_000
        let before = self
        sessions.removeAll { session in
            let idle = ms - session.updated
            if idle > 12 * 3_600_000 { return true }
            return [.done, .idle, .error].contains(session.state) && idle > quiet
        }
        let alive = Set(sessions.map(\.id))
        activity = activity.filter { alive.contains($0.key) }.mapValues { doing in
            var doing = doing
            doing.agents = doing.agents.filter { ms - $0.value <= Self.agentSilence }
            return doing
        }
        return self != before
    }

    public mutating func setMuted(_ muted: Bool, session id: String) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].muted = muted ? true : nil
    }

    /// As sessões para mostrar, com o apelido, os subagentes e as tarefas. Quem espera você vem primeiro, depois os
    /// projetos fixados, trabalhando, erro, terminou e parado; os mais recentes antes.
    public func board(_ projects: [AgentProject] = []) -> [AgentSession] {
        let shown = sessions.map { stored in
            var session = stored
            if let project = AgentProject.of(stored, in: projects) {
                if !project.alias.isEmpty { (session.folder, session.project) = (stored.project, project.alias) }
                if project.pinned { session.pinned = true }
                if project.muted { session.muted = true }
            }
            if let doing = activity[stored.id] {
                if !doing.agents.isEmpty { session.subagents = doing.agents.count }
                if !doing.tasks.isEmpty { session.tasks = AgentTasks(done: doing.tasks.values.filter { $0 }.count, total: doing.tasks.count) }
            }
            return session
        }
        func rank(_ session: AgentSession) -> Int {
            switch session.state {
            case .waiting: return 0
            case _ where session.pinned == true: return 1
            case .working: return 2
            case .error: return 3
            case .done: return 4
            case .idle: return 5
            }
        }
        return shown.sorted { rank($0) != rank($1) ? rank($0) < rank($1) : $0.since > $1.since }
    }
}
