import XCTest
@testable import DeskWebCore

final class AgentEventTests: XCTestCase {
    private func json(_ object: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: object) }

    private func claude(_ name: String, _ extra: [String: Any] = [:]) -> AgentEvent? {
        var body: [String: Any] = ["session_id": "abc", "cwd": "/Users/eu/Codes/deskweb", "hook_event_name": name]
        body.merge(extra) { $1 }
        return try? AgentEvent.parse(json(body), source: "claude").get()
    }

    func testClaudeHooksMapToStates() {
        XCTAssertEqual(claude("SessionStart")?.change, .state(.idle))
        XCTAssertEqual(claude("UserPromptSubmit", ["prompt": "Corrige o teste\nsegunda linha"])?.detail, "Corrige o teste")
        XCTAssertEqual(claude("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "swift test"]])?.detail, "Bash: swift test")
        XCTAssertEqual(claude("PreToolUse", ["tool_name": "Edit", "tool_input": ["file_path": "/a/b/App.swift"]])?.detail, "Edit: App.swift")
        XCTAssertEqual(claude("Notification", ["message": "Claude needs your permission to use Bash"])?.change, .state(.waiting))
        XCTAssertEqual(claude("Stop")?.change, .state(.done))
        XCTAssertEqual(claude("SessionEnd")?.change, .end)
        XCTAssertEqual(claude("PostToolUse")?.change, .touch)
        XCTAssertEqual(claude("Stop")?.cwd, "/Users/eu/Codes/deskweb")
    }

    func testClaudeUnknownAndMissingFields() {
        XCTAssertEqual(AgentEvent.parse(json(["session_id": "a", "hook_event_name": "Nova"]), source: "claude"),
                       .failure(.unknownEvent("Nova")))
        XCTAssertEqual(AgentEvent.parse(json(["hook_event_name": "Stop"]), source: "claude"), .failure(.missing("session_id")))
        XCTAssertEqual(AgentEvent.parse(Data("oi".utf8), source: "claude"), .failure(.notJSON))
    }

    func testCodexNotify() throws {
        let event = try AgentEvent.parse(json(["type": "agent-turn-complete", "thread-id": "t1", "cwd": "/x/site",
                                               "last-assistant-message": "Build ok"]), source: "codex").get()
        XCTAssertEqual(event, AgentEvent(source: "codex", session: "t1", cwd: "/x/site", change: .state(.done), detail: "Build ok"))
        XCTAssertEqual(AgentEvent.parse(json(["type": "other"]), source: "codex"), .failure(.unknownEvent("other")))
    }

    func testCursorHooksMapToStates() {
        func cursor(_ name: String, _ extra: [String: Any] = [:]) -> AgentEvent? {
            var body: [String: Any] = ["conversation_id": "c1", "hook_event_name": name, "workspace_roots": ["/Users/eu/loja"]]
            body.merge(extra) { $1 }
            return try? AgentEvent.parse(json(body), source: "cursor").get()
        }
        XCTAssertEqual(cursor("beforeSubmitPrompt", ["prompt": "Arruma o login"]),
                       AgentEvent(source: "cursor", session: "c1", cwd: "/Users/eu/loja", change: .state(.working), detail: "Arruma o login"))
        XCTAssertEqual(cursor("preToolUse", ["tool_name": "Read", "tool_input": ["path": "/a/App.vue"]])?.detail, "Read: App.vue")
        XCTAssertEqual(cursor("beforeShellExecution", ["command": "npm test"])?.detail, "Shell: npm test")
        XCTAssertEqual(cursor("postToolUse")?.change, .touch)
        XCTAssertEqual(cursor("stop", ["status": "completed"])?.change, .state(.done))
        XCTAssertEqual(cursor("stop", ["status": "error"])?.change, .state(.error))
        XCTAssertEqual(cursor("sessionEnd")?.change, .end)
        XCTAssertEqual(cursor("sessionStart")?.change, .state(.idle))
        // Sem pasta no JSON: usa a do script (cabeçalho X-DeskWeb-Cwd).
        let semPasta = try? AgentEvent.parse(json(["conversation_id": "c2", "hook_event_name": "stop"]), source: "cursor", cwd: "/x/site").get()
        XCTAssertEqual(semPasta?.cwd, "/x/site")
        XCTAssertEqual(AgentEvent.parse(json(["conversation_id": "c"]), source: "cursor"), .failure(.missing("hook_event_name")))
        XCTAssertEqual(AgentEvent.parse(json(["hook_event_name": "afterAgentThought"]), source: "cursor"), .failure(.unknownEvent("afterAgentThought")))
    }

    func testAntigravityHooksMapToStates() throws {
        func agy(_ event: String?, _ body: [String: Any], cwd: String? = "/script/pasta") -> AgentEvent? {
            try? AgentEvent.parse(json(body), source: "agy", event: event, cwd: cwd).get()
        }
        XCTAssertEqual(agy("PreInvocation", ["conversation_id": "g1", "prompt": "Gera o relatório"]),
                       AgentEvent(source: "agy", session: "g1", cwd: "/script/pasta", change: .state(.working), detail: "Gera o relatório"))
        XCTAssertEqual(agy("PreToolUse", ["conversationId": "g1", "toolName": "run_command", "toolInput": ["command": "ls"]])?.detail, "run_command: ls")
        XCTAssertEqual(agy("PostToolUse", ["conversation_id": "g1"])?.change, .touch)
        XCTAssertEqual(agy("PostInvocation", ["conversation_id": "g1"])?.change, .touch)
        XCTAssertEqual(agy("Stop", ["conversation_id": "g1"])?.change, .state(.done))
        // Pasta do JSON (file://) vence a do script; sem conversa, uma sessão só ("agy").
        let event = agy("Stop", ["workspace_uri": "file:///Users/eu/rel%C3%A1torios"])
        XCTAssertEqual(event?.cwd, "/Users/eu/relátorios")
        XCTAssertEqual(event?.session, "agy")
        XCTAssertEqual(agy("Stop", ["workspace_paths": ["/Users/eu/app"]])?.cwd, "/Users/eu/app")
        XCTAssertEqual(AgentEvent.parse(json([:]), source: "agy"), .failure(.missing("event")))
        XCTAssertEqual(AgentEvent.parse(json([:]), source: "agy", event: "Notification"), .failure(.unknownEvent("Notification")))
    }

    func testGeminiAndCopilotHooks() {
        func event(_ source: String, _ body: [String: Any]) -> AgentEvent? {
            var body = body
            body["session_id"] = "s"; body["cwd"] = "/p/x"
            return try? AgentEvent.parse(json(body), source: source).get()
        }
        XCTAssertEqual(event("gemini", ["hook_event_name": "BeforeAgent", "prompt": "Oi"]),
                       AgentEvent(source: "gemini", session: "s", cwd: "/p/x", change: .state(.working), detail: "Oi"))
        XCTAssertEqual(event("gemini", ["hook_event_name": "BeforeTool", "tool_name": "run_shell_command", "tool_input": ["command": "ls"]])?.detail, "run_shell_command: ls")
        XCTAssertEqual(event("gemini", ["hook_event_name": "Notification", "message": "Posso?"])?.change, .state(.waiting))
        XCTAssertEqual(event("gemini", ["hook_event_name": "AfterAgent"])?.change, .state(.done))
        XCTAssertEqual(event("gemini", ["hook_event_name": "SessionEnd"])?.change, .end)
        XCTAssertNil(event("gemini", ["hook_event_name": "AfterModel"]))

        XCTAssertEqual(event("copilot", ["hook_event_name": "PreToolUse", "tool_name": "bash", "tool_input": ["command": "ls"]])?.detail, "bash: ls")
        XCTAssertEqual(event("copilot", ["hook_event_name": "Notification", "notification_type": "permission_prompt", "message": "Posso?"])?.change, .state(.waiting))
        XCTAssertEqual(event("copilot", ["hook_event_name": "Notification", "notification_type": "agent_idle"])?.change, .touch)
        XCTAssertEqual(event("copilot", ["hook_event_name": "ErrorOccurred", "error": ["message": "Caiu"], "recoverable": false])?.detail, "Caiu")
        XCTAssertEqual(event("copilot", ["hook_event_name": "ErrorOccurred", "recoverable": true])?.change, .touch)
        XCTAssertEqual(event("copilot", ["hook_event_name": "Stop"])?.change, .state(.done))
    }

    func testNativeFormat() throws {
        let event = try AgentEvent.parse(json(["source": "cursor", "session": "s", "project": "loja", "state": "working",
                                               "detail": "Lendo"]), source: nil).get()
        XCTAssertEqual(event.project, "loja")
        XCTAssertEqual(event.change, .state(.working))
        XCTAssertEqual(AgentEvent.parse(json(["source": "x", "session": "s", "state": "end"]), source: nil).map(\.change), .success(.end))
        XCTAssertEqual(AgentEvent.parse(json(["source": "x", "session": "s", "state": "dormindo"]), source: nil), .failure(.unknownEvent("dormindo")))
    }

    func testLongDetailIsClipped() {
        let detail = claude("UserPromptSubmit", ["prompt": String(repeating: "a", count: 300)])?.detail
        XCTAssertEqual(detail?.count, 160)
        XCTAssertEqual(detail?.last, "…")
    }
}

final class AgentStoreTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func event(_ change: AgentEvent.Change, _ detail: String? = nil, session: String = "a") -> AgentEvent {
        AgentEvent(source: "claude", session: session, cwd: "/p/deskweb", change: change, detail: detail)
    }

    func testLifecycle() {
        var store = AgentStore()
        store.apply(event(.state(.working), "Pedido"), now: t0)
        XCTAssertEqual(store.sessions.first?.project, "deskweb")
        XCTAssertEqual(store.sessions.first?.id, "claude:a")

        store.apply(event(.state(.waiting), "Permissão"), now: t0.addingTimeInterval(5))
        XCTAssertEqual(store.sessions.first?.state, .waiting)
        XCTAssertEqual(store.sessions.first?.since, t0.addingTimeInterval(5).epochMillis)

        store.apply(event(.state(.working), "Bash: ls"), now: t0.addingTimeInterval(9))
        store.apply(event(.state(.done)), now: t0.addingTimeInterval(20))
        XCTAssertEqual(store.sessions.first?.detail, "Bash: ls", "terminar sem detalhe mantém o último")

        XCTAssertTrue(store.apply(event(.end), now: t0.addingTimeInterval(30)))
        XCTAssertTrue(store.sessions.isEmpty)
        XCTAssertFalse(store.apply(event(.end)), "sessão que não existe: nada muda")
        XCTAssertFalse(store.apply(event(.touch)))
    }

    func testSameStateKeepsSince() {
        var store = AgentStore()
        store.apply(event(.state(.working), "um"), now: t0)
        store.apply(event(.state(.working), "dois"), now: t0.addingTimeInterval(60))
        XCTAssertEqual(store.sessions.first?.since, t0.epochMillis)
        XCTAssertEqual(store.sessions.first?.detail, "dois")
    }

    func testExpireForgetsQuietFinishedSessions() {
        var store = AgentStore()
        store.apply(event(.state(.done), session: "fim"), now: t0)
        store.apply(event(.state(.working), session: "ativa"), now: t0)
        XCTAssertFalse(store.expire(now: t0.addingTimeInterval(29 * 60), forgetAfterMinutes: 30))
        XCTAssertTrue(store.expire(now: t0.addingTimeInterval(31 * 60), forgetAfterMinutes: 30))
        XCTAssertEqual(store.sessions.map(\.id), ["claude:ativa"], "trabalhando não some por tempo curto")
        XCTAssertTrue(store.expire(now: t0.addingTimeInterval(13 * 3600), forgetAfterMinutes: 30), "12 h sem evento: some")
        XCTAssertTrue(store.sessions.isEmpty)
    }

    func testSortedPutsWaitingFirst() {
        var store = AgentStore()
        store.apply(event(.state(.done), session: "d"), now: t0)
        store.apply(event(.state(.working), session: "w"), now: t0)
        store.apply(event(.state(.waiting), session: "q"), now: t0)
        XCTAssertEqual(store.board().map(\.id), ["claude:q", "claude:w", "claude:d"])
    }

    func testSubagentsAndTasks() {
        var store = AgentStore()
        func hook(_ name: String, _ extra: [String: Any], at seconds: Double = 0) {
            var body: [String: Any] = ["session_id": "a", "cwd": "/p/x", "hook_event_name": name]
            body.merge(extra) { $1 }
            let data = try! JSONSerialization.data(withJSONObject: body)
            store.apply(try! AgentEvent.parse(data, source: "claude").get(), now: t0.addingTimeInterval(seconds))
        }
        func now() -> AgentSession { store.board()[0] }
        hook("SubagentStart", ["agent_id": "s0"])
        XCTAssertTrue(store.sessions.isEmpty, "sessão desconhecida não nasce de um subagente")
        hook("UserPromptSubmit", ["prompt": "Vai"])
        XCTAssertNil(now().subagents)
        XCTAssertNil(now().tasks)
        hook("SubagentStart", ["agent_id": "s1"])
        hook("SubagentStart", ["agent_id": "s2"])
        XCTAssertEqual(now().subagents, 2)
        hook("SubagentStop", ["agent_id": "s1"])
        hook("Stop", [:])
        hook("PreToolUse", ["agent_id": "s2", "tool_name": "Read"], at: 60)
        XCTAssertEqual(now().state, .done, "subagente em segundo plano não reabre a vez")
        XCTAssertEqual(now().subagents, 1)
        store.expire(now: t0.addingTimeInterval(60 + 16 * 60), forgetAfterMinutes: 30)
        XCTAssertNil(now().subagents, "calado há 15 min: foi interrompido")

        hook("TaskCreated", ["task_id": "1"])
        hook("TaskCreated", ["task_id": "2"])
        hook("TaskCompleted", ["task_id": "1"])
        XCTAssertEqual(now().tasks, AgentTasks(done: 1, total: 2))
        hook("PreToolUse", ["tool_name": "TaskUpdate", "tool_input": ["taskId": "2", "status": "deleted"]])
        XCTAssertEqual(now().tasks, AgentTasks(done: 1, total: 1))
        hook("TaskCreated", ["task_id": "3"])
        XCTAssertEqual(now().tasks, AgentTasks(done: 0, total: 1), "tudo pronto: a próxima começa outra lista")
        hook("PreToolUse", ["tool_name": "TodoWrite", "tool_input": ["todos": [["status": "completed"], ["status": "pending"]]]])
        XCTAssertEqual(now().tasks, AgentTasks(done: 1, total: 2))
        let copy = try! JSONDecoder().decode(AgentStore.self, from: JSONEncoder().encode(store))
        XCTAssertEqual(copy, store)
        hook("SessionEnd", [:])
        XCTAssertTrue(store.sessions.isEmpty)
        XCTAssertNoThrow(try JSONDecoder().decode(AgentStore.self, from: Data(#"{"sessions":[]}"#.utf8)), "arquivo da versão anterior")
    }

    func testAliasPinAndMute() {
        var store = AgentStore(), settings = AgentSettings()
        store.apply(AgentEvent(source: "claude", session: "a", cwd: "/c/api", change: .state(.working)), now: t0)
        store.apply(AgentEvent(source: "claude", session: "b", cwd: "/c/site/web", change: .state(.done)), now: t0)
        store.apply(AgentEvent(source: "claude", session: "c", cwd: "/c/site-novo", change: .state(.waiting)), now: t0)
        settings.editProject(of: store.sessions[1]) { $0.alias = " Loja "; $0.pinned = true }
        XCTAssertEqual(settings.projects, [AgentProject(path: "/c/site/web", alias: "Loja", pinned: true)])
        var board = store.board(settings.projects)
        XCTAssertEqual(board.map(\.project), ["site-novo", "Loja", "api"], "quem espera, os fixados, o resto")
        XCTAssertEqual(board[1].folder, "web")
        settings.editProject(of: store.sessions[1]) { $0.muted = true }
        store.setMuted(true, session: "claude:a")
        board = store.board(settings.projects)
        XCTAssertEqual(board.filter { $0.muted == true }.map(\.id).sorted(), ["claude:a", "claude:b"])
        settings.editProject(of: store.sessions[1]) { $0 = AgentProject(path: $0.path) }
        XCTAssertTrue(settings.projects.isEmpty, "sem escolha nenhuma, sai da lista")
        settings.projects = [AgentProject(path: "/c/site", alias: "Fora"), AgentProject(path: "/c/site/web", alias: "Dentro")]
        XCTAssertEqual(store.board(settings.projects).first { $0.id == "claude:b" }?.project, "Dentro", "vale a pasta mais de dentro")
        XCTAssertNil(store.board(settings.projects).first { $0.id == "claude:c" }?.folder, "/c/site não é o começo de /c/site-novo")
    }

    func testSettingsDecodeWithDefaults() throws {
        let decoded = try JSONDecoder().decode(AgentSettings.self, from: Data(#"{"enabled":true,"port":80}"#.utf8))
        XCTAssertTrue(decoded.enabled)
        XCTAssertEqual(decoded.port, AgentSettings.defaultPort, "porta fora de 1024...65535 volta ao padrão")
        XCTAssertFalse(decoded.allowScreens)
        XCTAssertTrue(AgentSettings.newToken().hasPrefix("dw_"))
        XCTAssertEqual(AgentSettings.newToken().count, 35)
    }
}

final class InboxTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 2_000_000)

    func testParseAcceptsPortugueseLevels() throws {
        let input = try InboxCardInput.parse(["title": " Backup ", "level": "alerta", "ttl": 60, "id": "b"]).get()
        XCTAssertEqual(input, InboxCardInput(id: "b", title: "Backup", level: .warning, ttl: 60))
        XCTAssertEqual(InboxCardInput.parse(["title": ""]), .failure(.missingTitle))
        XCTAssertEqual(InboxCardInput.parse(["title": "x", "level": "roxo"]), .failure(.badLevel("roxo")))
        XCTAssertEqual(InboxCardInput.parse(Data("[]".utf8)), .failure(.notJSON))
    }

    func testUpsertUpdatesSameID() {
        var inbox = InboxStore()
        inbox.upsert(InboxCardInput(id: "deploy", title: "Rodando", source: "ci"), now: t0)
        inbox.upsert(InboxCardInput(id: "outro", title: "Outro"), now: t0.addingTimeInterval(1))
        let card = inbox.upsert(InboxCardInput(id: "deploy", title: "Terminou", level: .ok), now: t0.addingTimeInterval(2))
        XCTAssertEqual(inbox.cards.count, 2)
        XCTAssertEqual(card.title, "Terminou")
        XCTAssertEqual(card.source, "ci", "atualizar sem source mantém o anterior")
        XCTAssertEqual(card.created, t0.epochMillis)
        XCTAssertEqual(inbox.sorted.first?.id, "deploy")
    }

    func testExpireAndLimit() {
        var inbox = InboxStore()
        inbox.upsert(InboxCardInput(title: "Some", ttl: 10), now: t0)
        inbox.upsert(InboxCardInput(title: "Fica"), now: t0)
        XCTAssertFalse(inbox.expire(now: t0.addingTimeInterval(9)))
        XCTAssertTrue(inbox.expire(now: t0.addingTimeInterval(10)))
        XCTAssertEqual(inbox.cards.map(\.title), ["Fica"])
        for i in 0..<60 { inbox.upsert(InboxCardInput(title: "c\(i)"), now: t0) }
        XCTAssertEqual(inbox.cards.count, InboxStore.limit)
        XCTAssertEqual(inbox.cards.last?.title, "c59")
    }
}

final class LocalHTTPTests: XCTestCase {
    func testParsesCompleteRequest() {
        let raw = "POST /v1/cards?x=1 HTTP/1.1\r\nHost: 127.0.0.1:47823\r\nContent-Length: 4\r\nAuthorization: Bearer t\r\n\r\nabcd"
        guard case .complete(let request) = HTTPRequest.parse(Data(raw.utf8)) else { return XCTFail("esperava completo") }
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.path, "/v1/cards")
        XCTAssertEqual(request.query, ["x": "1"])
        XCTAssertEqual(request.headers["authorization"], "Bearer t")
        XCTAssertEqual(String(data: request.body, encoding: .utf8), "abcd")
    }

    func testIncompleteAndInvalid() {
        XCTAssertEqual(HTTPRequest.parse(Data("GET / HTTP/1.1\r\nHost: x".utf8)), .incomplete)
        XCTAssertEqual(HTTPRequest.parse(Data("POST / HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc".utf8)), .incomplete)
        XCTAssertEqual(HTTPRequest.parse(Data("oi\r\n\r\n".utf8)), .invalid(status: 400, reason: "bad request line"))
        XCTAssertEqual(HTTPRequest.parse(Data("POST / HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n".utf8)),
                       .invalid(status: 413, reason: "body too large"))
        XCTAssertEqual(HTTPRequest.parse(Data("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n".utf8)),
                       .invalid(status: 501, reason: "chunked bodies are not supported"))
    }

    func testSerializedResponse() {
        let text = String(data: HTTPResponse.json(200, ["ok": true]).serialized(), encoding: .utf8)!
        XCTAssertTrue(text.hasPrefix("HTTP/1.1 200 OK\r\n"))
        XCTAssertTrue(text.contains("Content-Length: 11\r\n"))
        XCTAssertTrue(text.hasSuffix("\r\n\r\n{\"ok\":true}"))
    }
}

/// Falso do app para a API local e o MCP.
private final class FakeDesk: LocalAPIHandler, DeskActions {
    var agentStore = AgentStore()
    var inbox = InboxStore()
    var settings = AgentSettings(enabled: true, token: "segredo")
    var saved: [(String, String, String?)] = []
    var deleted: [String] = []

    func receive(_ event: AgentEvent) { agentStore.apply(event) }
    func upsertCard(_ input: InboxCardInput) -> InboxCard { inbox.upsert(input) }
    func removeCard(id: String) -> Bool { inbox.remove(id: id) }
    func clearCards() -> Bool { inbox.removeAll() }
    var sessions: [AgentSession] { agentStore.board() }
    var cards: [InboxCard] { inbox.sorted }

    func desk() -> [String: Any] { ["screens": [["index": 1]]] }
    func postCard(_ input: InboxCardInput) -> InboxCard { inbox.upsert(input) }
    func widgetGuide() -> String { "# Guia" }
    func readWidget(id: String) throws -> String { throw DeskActionError("No widget with id \(id)") }
    func saveWidget(name: String, source: String, replacing: String?) throws -> WidgetSaveResult {
        saved.append((name, source, replacing))
        return WidgetSaveResult(id: "user:dolar", file: "dolar.widget.vue", error: source.contains("erro") ? "Linha 3: falta }" : nil)
    }
    func deleteWidget(id: String) throws { deleted.append(id) }
    func updateWidget(instance: String, screen: String?, change: WidgetChange) throws -> [String: Any] {
        let item = change.applied(to: WidgetPlacement(id: instance, widget: "user:x", x: 1, y: 2, w: 3, h: 4))
        return ["place": "\(item.x),\(item.y),\(item.w),\(item.h)", "options": change.options.count]
    }
    func takePhoto(screen: String?, instance: String?) async throws -> Data { Data("png".utf8) }
    func addWidget(_ widget: String, screen: String?, options: [String: Any]?) throws -> [String: Any] { ["instance": "i1"] }
    func removeWidget(instance: String, screen: String?) throws {}
    func setScreenURL(screen: String?, url: String?) throws -> [String: Any] { ["url": url ?? NSNull()] }
    func activateProfile(_ profile: String) throws -> [String: Any] { ["activeProfile": profile] }
    func createBackup(folder: String?) async throws -> [String: Any] {
        await Task.yield()
        return ["file": "\(folder ?? "/copias")/mesa.deskwebbackup"]
    }
}

final class LocalAPITests: XCTestCase {
    private var desk: FakeDesk!
    private var api: LocalAPI!

    override func setUp() {
        desk = FakeDesk()
        api = LocalAPI(port: 47823, token: "segredo", mcp: MCPServer(appVersion: "1.0"))
        api.handler = desk
        api.mcp.actions = desk
    }

    private func request(_ method: String, _ path: String, body: Any? = nil, query: [String: String] = [:],
                         token: String? = "segredo", headers: [String: String] = [:]) -> HTTPResponse {
        var all = ["host": "127.0.0.1:47823"]
        if let token { all["authorization"] = "Bearer \(token)" }
        all.merge(headers) { $1 }
        let data = body.map { try! JSONSerialization.data(withJSONObject: $0) } ?? Data()
        return handle(HTTPRequest(method: method, path: path, query: query, headers: all, body: data))
    }

    private func object(_ response: HTTPResponse) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: response.body) as? [String: Any]) ?? [:]
    }

    func testAuthHostAndOrigin() {
        XCTAssertEqual(request("GET", "/v1/cards", token: nil).status, 401)
        XCTAssertEqual(request("GET", "/v1/cards", token: "errado").status, 401)
        XCTAssertEqual(request("GET", "/v1/cards").status, 200)
        XCTAssertEqual(request("GET", "/v1/cards", headers: ["host": "evil.com:47823"]).status, 403)
        XCTAssertEqual(request("GET", "/v1/cards", headers: ["origin": "https://evil.com"]).status, 403)
        XCTAssertEqual(request("GET", "/v1/health", token: nil).status, 200)
        XCTAssertEqual(request("GET", "/v1/cards", token: nil, headers: ["x-deskweb-token": "segredo"]).status, 200)
    }

    func testAgentEventUsesScriptEventAndFolder() {
        let response = request("POST", "/v1/agents/events", body: ["conversation_id": "g1"], query: ["source": "agy", "event": "PreInvocation"],
                               headers: ["x-deskweb-cwd": "/Users/eu/relatorios"])
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(desk.sessions.first?.id, "agy:g1")
        XCTAssertEqual(desk.sessions.first?.project, "relatorios")
        XCTAssertEqual(desk.sessions.first?.state, .working)
    }

    func testAgentEventKeepsTheAppItRunsIn() {
        let start = ["session_id": "s1", "hook_event_name": "UserPromptSubmit", "prompt": "oi", "cwd": "/tmp/p"]
        XCTAssertEqual(request("POST", "/v1/agents/events", body: start, query: ["source": "claude"],
                               headers: ["x-deskweb-app": "com.googlecode.iterm2"]).status, 200)
        XCTAssertEqual(desk.sessions.first?.app, "com.googlecode.iterm2")
        // Sem o cabeçalho, ou com um valor que não é id de app, a sessão mantém o que tinha.
        _ = request("POST", "/v1/agents/events", body: ["session_id": "s1", "hook_event_name": "Stop"], query: ["source": "claude"],
                    headers: ["x-deskweb-app": "rm -rf /"])
        XCTAssertEqual(desk.sessions.first?.app, "com.googlecode.iterm2")
        XCTAssertEqual(desk.sessions.first?.state, .done)
    }

    func testAgentEventKeepsTheITermSession() {
        let session = "w0t1p0:0F6A8C1E-1111-2222-3333-444455556666"
        for (header, kept) in [(session, session), ("w0t1p0:x&y=1", nil)] as [(String, String?)] {
            _ = request("POST", "/v1/agents/events", body: ["session_id": "s1", "hook_event_name": "UserPromptSubmit"], query: ["source": "claude"],
                        headers: ["x-deskweb-app": "com.googlecode.iterm2", "x-deskweb-terminal": header])
            XCTAssertEqual(desk.sessions.first?.terminal, kept)
        }
    }

    func testHookScriptSendsTheApp() {
        XCTAssertTrue(AgentHookScript.source.contains("X-DeskWeb-App: %s"))
        XCTAssertTrue(AgentHookScript.source.contains("__CFBundleIdentifier//[^A-Za-z0-9._-]/"))
    }

    private func raw(_ method: String, _ path: String, body: String, query: [String: String] = [:],
                     headers: [String: String] = [:]) -> HTTPResponse {
        var all = ["host": "127.0.0.1:47823", "authorization": "Bearer segredo"]
        all.merge(headers) { $1 }
        return handle(HTTPRequest(method: method, path: path, query: query, headers: all, body: Data(body.utf8)))
    }

    /// Só o backup espera de verdade; os testes continuam em sequência.
    private func handle(_ request: HTTPRequest) -> HTTPResponse {
        let done = expectation(description: "resposta")
        var response: HTTPResponse!
        Task { @MainActor [api] in
            response = await api!.handle(request)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return response
    }

    func testNtfyPublishBecomesCard() {
        let response = raw("POST", "/v1/ntfy/backup", body: "Último há 3 dias",
                           headers: ["x-title": "Backup atrasado", "x-priority": "4", "x-click": "https://x.com"])
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(object(response)["topic"] as? String, "backup")
        let card = desk.cards.first
        XCTAssertEqual(card?.title, "Backup atrasado")
        XCTAssertEqual(card?.text, "Último há 3 dias")
        XCTAssertEqual(card?.level, .warning)
        XCTAssertEqual(card?.source, "ntfy · backup")
        XCTAssertEqual(card?.url, "https://x.com")
        XCTAssertNil(card?.expires)
    }

    func testNtfyPublishJSONTTLAndErrors() {
        XCTAssertEqual(raw("POST", "/v1/ntfy", body: #"{"topic":"ci","message":"verde","tags":["white_check_mark"]}"#,
                           query: ["ttl": "60"]).status, 200)
        XCTAssertEqual(desk.cards.first?.level, .ok)
        XCTAssertNotNil(desk.cards.first?.expires)
        XCTAssertEqual(raw("PUT", "/v1/ntfy/ci", body: "x").status, 200)
        XCTAssertEqual(raw("POST", "/v1/ntfy/a/b", body: "x").status, 400)
        XCTAssertEqual(raw("POST", "/v1/ntfy", body: "não é json").status, 400)
        XCTAssertEqual(raw("GET", "/v1/ntfy/ci", body: "").status, 405)
    }

    func testNtfyClientsCanSendTheTokenAsBasicPassword() {
        let basic = "Basic " + Data(":segredo".utf8).base64EncodedString()
        XCTAssertEqual(raw("POST", "/v1/ntfy/ci", body: "x", headers: ["authorization": basic]).status, 200)
        let wrong = "Basic " + Data("eu:errado".utf8).base64EncodedString()
        XCTAssertEqual(raw("POST", "/v1/ntfy/ci", body: "x", headers: ["authorization": wrong]).status, 401)
        XCTAssertEqual(raw("POST", "/v1/ntfy/ci", body: "x", headers: ["authorization": "Basic %%%"]).status, 401)
    }

    func testEmptyTokenNeverAuthorizes() {
        api.token = ""
        XCTAssertEqual(request("GET", "/v1/cards", token: "").status, 401)
    }

    func testAgentEventsAndCards() {
        let hook: [String: Any] = ["session_id": "s1", "cwd": "/c/loja", "hook_event_name": "UserPromptSubmit", "prompt": "Oi"]
        XCTAssertEqual(request("POST", "/v1/agents/events", body: hook, query: ["source": "claude"]).status, 200)
        XCTAssertEqual(desk.sessions.first?.project, "loja")
        let ignored = request("POST", "/v1/agents/events", body: ["session_id": "s1", "hook_event_name": "Outro"], query: ["source": "claude"])
        XCTAssertEqual(object(ignored)["ignored"] as? String, "Outro")
        XCTAssertEqual(request("POST", "/v1/agents/events", body: ["x": 1], query: ["source": "claude"]).status, 400)

        let posted = request("POST", "/v1/cards", body: ["title": "Deploy", "id": "d1"])
        XCTAssertEqual(object(posted)["id"] as? String, "d1")
        XCTAssertEqual(request("POST", "/v1/cards", body: ["text": "sem título"]).status, 400)
        XCTAssertEqual((object(request("GET", "/v1/cards"))["cards"] as? [Any])?.count, 1)
        XCTAssertEqual(request("DELETE", "/v1/cards/d1").status, 200)
        XCTAssertEqual(request("DELETE", "/v1/cards/d1").status, 404)
        XCTAssertEqual(request("PUT", "/v1/cards").status, 405)
        XCTAssertEqual(request("GET", "/nada").status, 404)
    }

    // MARK: - MCP

    private func rpc(_ method: String, _ params: [String: Any] = [:], id: Any? = 1) -> [String: Any] {
        var body: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": params]
        if let id { body["id"] = id }
        return object(request("POST", "/mcp", body: body))
    }

    private func toolText(_ name: String, _ args: [String: Any]) -> (text: String, isError: Bool) {
        let result = rpc("tools/call", ["name": name, "arguments": args])["result"] as? [String: Any] ?? [:]
        let text = ((result["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        return (text, result["isError"] as? Bool ?? false)
    }

    func testInitializeAndNotifications() {
        let result = rpc("initialize", ["protocolVersion": "2025-03-26"])["result"] as? [String: Any]
        XCTAssertEqual(result?["protocolVersion"] as? String, "2025-03-26")
        XCTAssertEqual((result?["serverInfo"] as? [String: Any])?["name"] as? String, "deskweb")
        let unknown = rpc("initialize", ["protocolVersion": "1999-01-01"])["result"] as? [String: Any]
        XCTAssertEqual(unknown?["protocolVersion"] as? String, MCPServer.supportedVersions[0])
        let notification = request("POST", "/mcp", body: ["jsonrpc": "2.0", "method": "notifications/initialized"])
        XCTAssertEqual(notification.status, 202)
        XCTAssertEqual((rpc("nada/aqui")["error"] as? [String: Any])?["code"] as? Int, -32601)
        XCTAssertEqual(request("GET", "/mcp").status, 405)
    }

    func testToolsFollowPermissions() {
        func names() -> [String] {
            ((rpc("tools/list")["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        }
        XCTAssertTrue(names().contains("post_card"))
        XCTAssertTrue(names().contains("create_backup"))
        XCTAssertTrue(names().contains("save_widget"))
        XCTAssertFalse(names().contains("set_screen_url"))
        desk.settings.allowScreens = true
        desk.settings.allowWidgets = false
        XCTAssertTrue(names().contains("activate_profile"))
        XCTAssertFalse(names().contains("save_widget"))
        let blocked = toolText("save_widget", ["name": "x", "source": "y"])
        XCTAssertTrue(blocked.isError)
        XCTAssertTrue(desk.saved.isEmpty)
    }

    func testWaitsForTheAnswerOfACard() {
        XCTAssertFalse(toolText("post_card", ["id": "q", "title": "Publicar?", "buttons": ["Sim", " Não ", "Sim", ""], "progress": 140]).isError)
        XCTAssertEqual(desk.inbox.cards.first?.buttons, ["Sim", "Não"])
        XCTAssertEqual(desk.inbox.cards.first?.progress, 100)
        XCTAssertTrue(toolText("wait_for_answer", ["id": "q", "seconds": 0]).text.contains("false"))
        XCTAssertFalse(desk.inbox.answer(id: "q", "Talvez"), "só vale o que o card oferece")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [desk] in _ = desk!.inbox.answer(id: "q", "Não") }
        let answered = toolText("wait_for_answer", ["id": "q", "seconds": 3])
        XCTAssertTrue(answered.text.contains("Não"), answered.text)
        XCTAssertFalse(desk.inbox.answer(id: "q", "Sim"), "a primeira resposta vale")
        XCTAssertNotNil(desk.inbox.cards.first?.expires, "respondido, some sozinho")
        // Perguntar de novo no mesmo card apaga a resposta; sem botões não há o que esperar.
        _ = toolText("post_card", ["id": "q", "title": "E agora?", "buttons": ["Ok"]])
        XCTAssertNil(desk.inbox.cards.first?.answer)
        _ = toolText("post_card", ["id": "q", "title": "Só aviso"])
        XCTAssertTrue(toolText("wait_for_answer", ["id": "q"]).isError)
        XCTAssertTrue(toolText("wait_for_answer", ["id": "nada"]).isError)
    }

    func testChangesDeletesAndPhotographsWidgets() {
        let moved = toolText("update_widget_on_screen", ["instance": "i", "x": 0, "h": 1, "options": ["cor": "azul", "lista": [1]]])
        XCTAssertTrue(moved.text.contains("0,2,3,1"), moved.text)
        XCTAssertTrue(moved.text.contains("\"options\" : 1"), "lista não é valor de opção")
        XCTAssertFalse(toolText("delete_widget", ["id": "user:x"]).isError)
        XCTAssertEqual(desk.deleted, ["user:x"])
        let photo = rpc("tools/call", ["name": "take_screenshot"])["result"] as? [String: Any]
        let content = (photo?["content"] as? [[String: Any]])?.first
        XCTAssertEqual(content?["mimeType"] as? String, "image/png")
        XCTAssertEqual(content?["data"] as? String, Data("png".utf8).base64EncodedString())
        desk.settings.allowWidgets = false
        for name in ["update_widget_on_screen", "delete_widget", "take_screenshot"] { XCTAssertTrue(toolText(name, ["id": "a", "instance": "a"]).isError, name) }
    }

    func testCardAndWidgetTools() {
        XCTAssertFalse(toolText("post_card", ["title": "Revisão pronta", "id": "r"]).isError)
        XCTAssertEqual(desk.inbox.cards.first?.source, "MCP")
        XCTAssertTrue(toolText("post_card", ["text": "sem título"]).isError)
        XCTAssertFalse(toolText("remove_card", ["id": "r"]).isError)
        XCTAssertTrue(toolText("remove_card", ["id": "r"]).isError)

        let ok = toolText("save_widget", ["name": "Dólar", "source": "<widget>{}</widget>"])
        XCTAssertFalse(ok.isError)
        XCTAssertTrue(ok.text.contains("user:dolar"))
        let broken = toolText("save_widget", ["replace": "user:dolar", "source": "erro"])
        XCTAssertTrue(broken.isError)
        XCTAssertTrue(broken.text.contains("Linha 3"))
        XCTAssertEqual(desk.saved.last?.2, "user:dolar")
        XCTAssertTrue(toolText("save_widget", ["source": "x"]).isError, "widget novo sem nome")
        XCTAssertTrue(toolText("read_widget", ["id": "user:nada"]).text.contains("No widget"))
        XCTAssertEqual(toolText("get_widget_guide", [:]).text, "# Guia")
        XCTAssertTrue(toolText("get_desk", [:]).text.contains("screens"))
        XCTAssertTrue(toolText("create_backup", ["folder": " "]).text.contains("copias"))
        XCTAssertTrue(toolText("create_backup", ["folder": "/outra"]).text.contains("outra"))
    }
}

final class DeskNotesTests: XCTestCase {
    private let screens = [DeskNotes.Screen(id: "A", index: 1, title: "Mesa"), .init(id: "B", index: 2, title: "TV da sala"),
                           .init(id: "C", index: 3, title: "1"), .init(id: "D", index: 4, title: "LG"), .init(id: "E", index: 5, title: "LG")]

    func testFindsTheScreenByIdNumberOrName() throws {
        for (wanted, id) in [(nil, "A"), ("", "A"), ("B", "B"), ("2", "B"), (" tv da SALA ", "B"), ("1", "A")] {
            XCTAssertEqual(try DeskNotes.find(wanted, in: screens).id, id, wanted ?? "nil")
        }
        XCTAssertThrowsError(try DeskNotes.find("LG", in: screens)) { XCTAssertTrue(($0 as? DeskActionError)?.message.contains("More than one") == true) }
        XCTAssertThrowsError(try DeskNotes.find("Sofá", in: screens)) { XCTAssertTrue(($0 as? DeskActionError)?.message.contains("2 (TV da sala)") == true) }
        XCTAssertThrowsError(try DeskNotes.find(nil, in: []))
    }

    func testSaysWhereTheRequestDoesNotShow() {
        XCTAssertNil(DeskNotes.hidden(.wallpaper))
        XCTAssertNil(DeskNotes.hidden(.media))
        XCTAssertTrue(DeskNotes.hidden(.site)!.contains("custom URL"))
        XCTAssertTrue(DeskNotes.hidden(.nothing, deskProfile: "Foco")!.contains("nothing"))
        XCTAssertTrue(DeskNotes.hidden(.media, deskProfile: "Foco")!.contains("(Foco)"))
        XCTAssertNil(DeskNotes.unchanged([]))
        XCTAssertEqual(DeskNotes.unchanged([(2, nil, "TV"), (1, 3, "Foco")]),
                       "These have their own profile and did not change: screen 2 (TV), desk 3 of screen 1 (Foco).")
    }
}

final class AgentIntegrationsTests: XCTestCase {
    private let script = "/Users/eu/Library/Application Support/DeskWeb/deskweb-hook"

    func testClaudeInstallKeepsOtherHooksAndIsIdempotent() {
        let original: [String: Any] = [
            "model": "opus",
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "say pronto"]]]]],
        ]
        let once = GroupedHooks.claude.install(into: original, script: script)
        let twice = GroupedHooks.claude.install(into: once, script: script)
        XCTAssertEqual(GroupedHooks.claude.state(in: twice), .connected)
        XCTAssertEqual(twice["model"] as? String, "opus")
        let stop = (twice["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]]
        XCTAssertEqual(stop?.count, 2, "o hook do usuário fica e o do DeskWeb não duplica")
        let command = ((stop?.last?["hooks"] as? [[String: Any]])?.first?["command"] as? String)
        XCTAssertEqual(command, "\"\(script)\"")
        let pre = (twice["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]]
        XCTAssertEqual(pre?.first?["matcher"] as? String, "*")

        let removed = GroupedHooks.claude.remove(from: twice)
        XCTAssertEqual(GroupedHooks.claude.state(in: removed), .off)
        let hooks = removed["hooks"] as? [String: Any]
        XCTAssertEqual(hooks?.keys.sorted(), ["Stop"], "eventos vazios saem")
        XCTAssertNil(GroupedHooks.claude.remove(from: GroupedHooks.claude.install(into: [:], script: script))["hooks"])
    }

    func testOldClaudeHooksAskForAnUpdate() {
        var settings = GroupedHooks.claude.install(into: [:], script: script)
        var hooks = settings["hooks"] as! [String: Any]
        hooks["SubagentStart"] = nil
        settings["hooks"] = hooks
        XCTAssertEqual(GroupedHooks.claude.state(in: settings), .outdated)
        XCTAssertEqual(GroupedHooks.claude.state(in: GroupedHooks.claude.install(into: settings, script: script)), .connected)
    }

    func testGeminiCopilotAndOpenCodeFiles() throws {
        let gemini = GroupedHooks.gemini.install(into: ["theme": "x"], script: script)
        XCTAssertEqual(GroupedHooks.gemini.state(in: gemini), .connected)
        let tool = ((gemini["hooks"] as? [String: Any])?["BeforeTool"] as? [[String: Any]])?.first
        XCTAssertNil(tool?["matcher"], "é uma expressão regular: \"*\" não vale")
        let hook = (tool?["hooks"] as? [[String: Any]])?.first
        XCTAssertEqual(hook?["command"] as? String, "\"\(script)\" gemini")
        XCTAssertEqual(hook?["timeout"] as? Int, 5000)
        let copilot = CopilotHooks.file(script: script)["hooks"] as? [String: [[String: Any]]]
        XCTAssertEqual(copilot?["notification"]?.first?["bash"] as? String, "\"\(script)\" copilot")
        let template = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../core/src/opencode-plugin.js"), encoding: .utf8)
        let plugin = OpenCodePlugin.file(template: template, connection: "/a b/\"connection")
        XCTAssertTrue(plugin.contains(#"const CONNECTION = "\/a b\/\"connection""#) || plugin.contains(#"const CONNECTION = "/a b/\"connection""#))
        XCTAssertTrue(plugin.contains(AgentHookScript.marker))
    }

    func testCursorInstallKeepsOtherHooksAndIsIdempotent() {
        let original: [String: Any] = [
            "version": 1,
            "hooks": ["stop": [["command": "orca-hook.sh"]], "afterFileEdit": [["command": "fmt.sh"]]],
        ]
        let twice = CursorHooks.install(into: CursorHooks.install(into: original, script: script), script: script)
        XCTAssertTrue(CursorHooks.isInstalled(in: twice))
        let hooks = twice["hooks"] as? [String: Any]
        let stop = hooks?["stop"] as? [[String: Any]]
        XCTAssertEqual(stop?.count, 2, "o hook do usuário fica e o do DeskWeb não duplica")
        XCTAssertEqual(stop?.last?["command"] as? String, "\"\(script)\" cursor stop")
        XCTAssertEqual(CursorHooks.install(into: [:], script: script)["version"] as? Int, 1)

        let removed = CursorHooks.remove(from: twice)
        XCTAssertFalse(CursorHooks.isInstalled(in: removed))
        XCTAssertEqual((removed["hooks"] as? [String: Any])?.keys.sorted(), ["afterFileEdit", "stop"])
        XCTAssertEqual(((removed["hooks"] as? [String: Any])?["stop"] as? [[String: Any]])?.count, 1)
    }

    func testAntigravityInstallOnlyTouchesItsGroup() {
        let orca: [String: Any] = ["Stop": [["type": "command", "command": "orca.sh"]]]
        let installed = AntigravityHooks.install(into: ["orca-status": orca], script: script)
        XCTAssertTrue(AntigravityHooks.isInstalled(in: installed))
        XCTAssertNotNil(installed["orca-status"], "o grupo do Orca fica")
        let group = installed["deskweb"] as? [String: Any]
        XCTAssertEqual(group?.keys.sorted(), AntigravityHooks.events.sorted())
        let stop = group?["Stop"] as? [[String: Any]]
        XCTAssertEqual(stop?.first?["command"] as? String, "\"\(script)\" agy Stop")
        let pre = group?["PreToolUse"] as? [[String: Any]]
        XCTAssertEqual(pre?.first?["matcher"] as? String, "*")
        XCTAssertEqual(((pre?.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String), "\"\(script)\" agy PreToolUse")

        let removed = AntigravityHooks.remove(from: installed)
        XCTAssertFalse(AntigravityHooks.isInstalled(in: removed))
        XCTAssertEqual(removed.keys.sorted(), ["orca-status"])
    }

    func testCodexNotify() {
        guard case .installed(let empty) = CodexNotify.install(into: "", script: script) else { return XCTFail() }
        XCTAssertTrue(CodexNotify.isInstalled(in: empty))
        XCTAssertTrue(empty.contains(#"notify = ["/Users/eu/Library/Application Support/DeskWeb/deskweb-hook", "codex"]"#))

        let toml = "model = \"gpt-5\"\n\n[profiles.rapido]\nmodel = \"mini\"\n"
        guard case .installed(let merged) = CodexNotify.install(into: toml, script: script) else { return XCTFail() }
        let lines = merged.components(separatedBy: "\n")
        let notifyLine = lines.firstIndex { $0.hasPrefix("notify") }!
        let table = lines.firstIndex { $0.hasPrefix("[profiles") }!
        XCTAssertLessThan(notifyLine, table, "notify fica antes da primeira tabela")
        XCTAssertEqual(CodexNotify.install(into: merged, script: script), .alreadyInstalled)
        XCTAssertEqual(CodexNotify.install(into: "notify = [\"outro\"]\n", script: script), .conflict(existing: "notify = [\"outro\"]"))
    }

    func testHookScriptAndConnection() {
        XCTAssertTrue(AgentHookScript.source.hasPrefix("#!/bin/bash"))
        XCTAssertTrue(AgentHookScript.source.contains("exit 0"))
        XCTAssertEqual(AgentHookScript.connection(port: 1, token: "t"), "DESKWEB_PORT=1\nDESKWEB_TOKEN=t\n")
    }

    /// O script roda de verdade: sem conexão, ou com a porta fechada, sai com 0 sem escrever nada.
    func testHookScriptNeverFails() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("deskweb-hook-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let script = dir.appendingPathComponent("deskweb-hook")
        try AgentHookScript.source.write(to: script, atomically: true, encoding: .utf8)

        func run(_ args: [String], keepInputOpen: Bool = false) throws -> (Int32, String) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [script.path] + args
            let input = Pipe(), output = Pipe()
            process.standardInput = input
            process.standardOutput = output
            process.standardError = output
            try process.run()
            input.fileHandleForWriting.write(Data(#"{"session_id":"a","hook_event_name":"Stop"}"#.utf8))
            if !keepInputOpen { try input.fileHandleForWriting.close() }
            process.waitUntilExit()
            if keepInputOpen { try input.fileHandleForWriting.close() }
            let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return (process.terminationStatus, text)
        }
        XCTAssertEqual(try run([]).0, 0)
        try AgentHookScript.connection(port: 1, token: "t").write(to: dir.appendingPathComponent("connection"), atomically: true, encoding: .utf8)
        let closed = try run([])
        XCTAssertEqual(closed.0, 0)
        XCTAssertEqual(closed.1, "")
        XCTAssertEqual(try run(["codex", "{}"]).0, 0)
        // Cursor e Antigravity leem a saída: recebem a resposta neutra, mesmo sem o DeskWeb ouvindo.
        XCTAssertEqual(try run(["cursor", "beforeSubmitPrompt"]).1, "{\"continue\":true}\n")
        XCTAssertEqual(try run(["cursor", "stop"]).1, "{}\n")
        XCTAssertEqual(try run(["agy", "PreToolUse"]).1, "")
        XCTAssertEqual(try run(["gemini"]).1, "{}\n")
        XCTAssertEqual(try run(["copilot"]).1, "{}\n")
        // O agy pode não fechar a entrada: o script não pode esperar por ela.
        let start = Date()
        let agy = try run(["agy", "Stop"], keepInputOpen: true)
        XCTAssertEqual(agy.0, 0)
        XCTAssertEqual(agy.1, "{\"decision\":\"\"}\n")
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }
}

final class DeskContextAgentsTests: XCTestCase {
    func testContextCarriesAgentsAndInbox() throws {
        let session = AgentSession(id: "claude:a", source: "claude", project: "p", state: .working, since: 1, updated: 2)
        let card = InboxCard(id: "c", title: "t", created: 1, updated: 1)
        let context = DeskContext(screen: .init(id: "s", name: "n", index: 1), space: nil, interactive: false,
                                  agents: [session], inbox: [card])
        let json = try JSONSerialization.jsonObject(with: Data(context.json().utf8)) as? [String: Any]
        XCTAssertEqual((json?["agents"] as? [[String: Any]])?.first?["state"] as? String, "working")
        XCTAssertEqual((json?["inbox"] as? [[String: Any]])?.first?["level"] as? String, "info")
    }
}
