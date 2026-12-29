import Foundation

/// O que a API local muda no app. O app implementa; os testes usam um falso.
public protocol LocalAPIHandler: AnyObject {
    func receive(_ event: AgentEvent)
    func upsertCard(_ input: InboxCardInput) -> InboxCard
    func removeCard(id: String) -> Bool
    func clearCards() -> Bool
    var sessions: [AgentSession] { get }
    var cards: [InboxCard] { get }
}

/// Rotas da conexão local (`http://127.0.0.1:<porta>`). Toda rota, menos `/v1/health`, exige o token.
///
/// - `POST /v1/agents/events?source=claude|codex|cursor|agy|gemini|copilot[&event=...]` — evento de agente (o JSON do hook, como veio)
/// - `GET /v1/agents` — sessões
/// - `POST /v1/cards`, `GET /v1/cards`, `DELETE /v1/cards/{id}`, `DELETE /v1/cards` — caixa de entrada
/// - `POST|PUT /v1/ntfy/{tópico}`, `POST /v1/ntfy` (JSON) — publicação no formato do ntfy, vira card
/// - `POST /mcp` — MCP (JSON-RPC)
public final class LocalAPI {
    public var port: Int
    public var token: String
    public weak var handler: LocalAPIHandler?
    public let mcp: MCPServer

    public init(port: Int, token: String, mcp: MCPServer) {
        self.port = port
        self.token = token
        self.mcp = mcp
    }

    @MainActor
    public func handle(_ request: HTTPRequest) async -> HTTPResponse {
        // Só clientes locais sem navegador: Host do próprio Mac (contra DNS rebinding) e sem Origin (contra sites abertos).
        guard allowedHost(request.headers["host"]) else { return .error(403, "Host not allowed") }
        if let origin = request.headers["origin"], !origin.isEmpty { return .error(403, "Browser requests are not allowed") }

        if request.path == "/v1/health" {
            return .json(200, ["ok": true, "service": "deskweb"])
        }
        guard authorized(request.headers) else {
            var response = HTTPResponse.error(401, "Missing or wrong token (Authorization: Bearer <token>)")
            response.headers["WWW-Authenticate"] = "Bearer"
            return response
        }
        guard let handler else { return .error(503, "DeskWeb is not ready") }

        switch (request.method, request.path) {
        case ("POST", "/v1/agents/events"):
            switch AgentEvent.parse(request.body, source: request.query["source"], event: request.query["event"],
                                    cwd: request.headers["x-deskweb-cwd"]) {
            case .success(var event):
                event.app = request.headers["x-deskweb-app"].flatMap(ExternalLink.bundleID)
                event.terminal = request.headers["x-deskweb-terminal"].flatMap(AgentEvent.terminal)
                handler.receive(event)
                return .json(200, ["ok": true])
            case .failure(.unknownEvent(let name)):
                return .json(200, ["ok": true, "ignored": name]) // evento que não muda nada na mesa
            case .failure(let error):
                return .error(400, "Invalid event: \(error)")
            }
        case ("GET", "/v1/agents"):
            return .json(200, ["sessions": Self.jsonArray(handler.sessions)])
        case ("POST", "/v1/cards"):
            switch InboxCardInput.parse(request.body) {
            case .success(let input):
                let card = handler.upsertCard(input)
                return .json(200, ["ok": true, "id": card.id])
            case .failure(let error):
                return .error(400, "Invalid card: \(error)")
            }
        case ("GET", "/v1/cards"):
            return .json(200, ["cards": Self.jsonArray(handler.cards)])
        case ("DELETE", "/v1/cards"):
            _ = handler.clearCards()
            return .json(200, ["ok": true])
        case ("DELETE", let path) where path.hasPrefix("/v1/cards/"):
            let id = String(path.dropFirst("/v1/cards/".count))
            return handler.removeCard(id: id) ? .json(200, ["ok": true]) : .error(404, "No card with id \(id)")
        case ("POST", "/v1/ntfy"), ("POST", "/v1/ntfy/"):
            return publishNtfy(topic: nil, request, handler)
        case ("POST", let path) where path.hasPrefix("/v1/ntfy/"), ("PUT", let path) where path.hasPrefix("/v1/ntfy/"):
            return publishNtfy(topic: String(path.dropFirst("/v1/ntfy/".count)), request, handler)
        case (_, let path) where path == "/v1/ntfy" || path.hasPrefix("/v1/ntfy/"):
            return .error(405, "Method not allowed")
        case ("POST", "/mcp"):
            guard let reply = await mcp.handle(request.body) else { return HTTPResponse(status: 202) }
            return HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: reply)
        case (_, "/mcp"):
            return HTTPResponse(status: 405, headers: ["Allow": "POST"])
        case (_, "/v1/agents/events"), (_, "/v1/agents"), (_, "/v1/cards"):
            return .error(405, "Method not allowed")
        default:
            return .error(404, "Not found")
        }
    }

    /// Publicação no formato do ntfy. O tempo na mesa é extra do DeskWeb: `X-DeskWeb-TTL` ou `?ttl=` em segundos.
    private func publishNtfy(topic: String?, _ request: HTTPRequest, _ handler: LocalAPIHandler) -> HTTPResponse {
        switch NtfyMessage.publish(topic: topic, headers: request.headers, query: request.query, body: request.body) {
        case .success(let message):
            let ttl = (request.headers["x-deskweb-ttl"] ?? request.query["ttl"]).flatMap(Double.init)
            let card = handler.upsertCard(message.cardInput(ttl: ttl))
            return .json(200, ["id": card.id, "event": "message", "topic": message.topic, "ok": true])
        case .failure(.badTopic):
            return .error(400, "Invalid topic (letters, digits, - and _, up to 64)")
        case .failure(.badPriority(let raw)):
            return .error(400, "Invalid priority: \(raw) (1-5, min, low, default, high, max)")
        case .failure(.notJSON):
            return .error(400, "Invalid JSON (POST /v1/ntfy expects {\"topic\", \"message\", ...})")
        }
    }

    private func allowedHost(_ host: String?) -> Bool {
        guard let host else { return true } // HTTP/1.0 sem Host: só chega quem já está no Mac
        return ["127.0.0.1:\(port)", "localhost:\(port)", "[::1]:\(port)"].contains(host.lowercased())
    }

    private func authorized(_ headers: [String: String]) -> Bool {
        guard !token.isEmpty else { return false }
        let given: String
        if let auth = headers["authorization"], auth.lowercased().hasPrefix("bearer ") {
            given = String(auth.dropFirst(7)).trimmingCharacters(in: .whitespaces)
        } else if let auth = headers["authorization"], auth.lowercased().hasPrefix("basic ") {
            // Clientes do ntfy (`curl -u :<token>`, `ntfy publish -u`): o token vai como senha, com qualquer usuário.
            let decoded = Data(base64Encoded: String(auth.dropFirst(6)).trimmingCharacters(in: .whitespaces))
                .map { String(decoding: $0, as: UTF8.self) } ?? ""
            given = decoded.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).dropFirst().first.map(String.init) ?? ""
        } else {
            given = headers["x-deskweb-token"] ?? ""
        }
        return Self.constantTimeEqual(given, token)
    }

    static func constantTimeEqual(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        var diff: UInt8 = 0
        for i in x.indices { diff |= x[i] ^ y[i] }
        return diff == 0
    }

    /// Codable → objeto do JSONSerialization.
    public static func jsonArray<T: Encodable>(_ items: [T]) -> Any {
        guard let data = try? JSONEncoder().encode(items), let object = try? JSONSerialization.jsonObject(with: data) else { return [] }
        return object
    }
}
