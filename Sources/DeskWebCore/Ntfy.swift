import Foundation

/// Uma mensagem do ntfy (https://ntfy.sh). Chega de dois jeitos e vira card em Avisos na mesa:
/// - da assinatura dos tópicos de uma conta (`GET <servidor>/<tópicos>/json`, uma linha JSON por evento);
/// - de um script que publica no endpoint compatível da conexão local (`POST /v1/ntfy/<tópico>`).
public struct NtfyMessage: Equatable {
    public var id: String?
    public var topic: String
    public var title: String?
    public var message: String?
    /// 1 (mínima) a 5 (máxima); 3 é a padrão.
    public var priority: Int
    public var tags: [String]
    public var click: String?

    public init(id: String? = nil, topic: String, title: String? = nil, message: String? = nil, priority: Int = 3,
                tags: [String] = [], click: String? = nil) {
        self.id = id
        self.topic = topic
        self.title = title
        self.message = message
        self.priority = priority
        self.tags = tags
        self.click = click
    }

    // MARK: - Tópicos e campos

    /// Nome de tópico aceito pelo ntfy: letras, números, `-` e `_`, até 64.
    public static func isValidTopic(_ topic: String) -> Bool {
        !topic.isEmpty && topic.count <= 64 && topic.unicodeScalars.allSatisfy { allowedTopic.contains($0) }
    }

    private static let allowedTopic = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")

    /// Tópicos de um texto livre ("alertas, backup ci"): separados por vírgula, espaço ou linha; inválidos e repetidos saem.
    public static func topics(from text: String?) -> [String] {
        var seen = Set<String>()
        return (text ?? "")
            .components(separatedBy: CharacterSet(charactersIn: ", \n\t;"))
            .filter { isValidTopic($0) && seen.insert($0).inserted }
    }

    /// `1`–`5` ou os nomes do ntfy (`min`, `low`, `default`, `high`, `max`/`urgent`).
    public static func priority(from raw: String) -> Int? {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if let number = Int(text), (1...5).contains(number) { return number }
        return ["min": 1, "low": 2, "default": 3, "high": 4, "max": 5, "urgent": 5][text]
    }

    /// `"warning,backup"` → `["warning", "backup"]`.
    public static func tags(from raw: String) -> [String] {
        raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    // MARK: - Card

    private static let errorTags: Set<String> = ["error", "erro", "x", "rotating_light", "no_entry", "no_entry_sign", "skull",
                                                 "red_circle", "fire", "boom", "sos"]
    private static let warningTags: Set<String> = ["warning", "alerta", "aviso", "exclamation", "heavy_exclamation_mark",
                                                   "bangbang", "triangular_flag_on_post", "yellow_circle"]
    private static let okTags: Set<String> = ["ok", "success", "sucesso", "white_check_mark", "heavy_check_mark",
                                              "ballot_box_with_check", "tada", "+1", "partying_face", "green_circle"]

    /// Uma tag conhecida decide o nível (✅ ok, ⚠️ alerta, 🚨 erro); sem ela, a prioridade: 5 = erro, 4 = alerta.
    public var level: InboxCard.Level {
        let lower = Set(tags.map { $0.lowercased() })
        if !lower.isDisjoint(with: Self.errorTags) { return .error }
        if !lower.isDisjoint(with: Self.warningTags) { return .warning }
        if !lower.isDisjoint(with: Self.okTags) { return .ok }
        switch priority {
        case 5: return .error
        case 4: return .warning
        default: return .info
        }
    }

    /// O card: título da mensagem (sem ele, o tópico), o texto, o nível e o link do `click`.
    /// Passa pelas mesmas regras de `POST /v1/cards` (tamanhos e só links seguros).
    public func cardInput(ttl: Double?) -> InboxCardInput {
        let head = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        var json: [String: Any] = [
            "title": (head?.isEmpty == false ? head : nil) ?? topic,
            "level": level.rawValue,
            "source": "ntfy · \(topic)",
        ]
        if let body, !body.isEmpty { json["text"] = body }
        if let id, !id.isEmpty { json["id"] = "ntfy-\(id)" }
        if let click { json["url"] = click }
        if let ttl, ttl > 0 { json["ttl"] = ttl }
        guard case .success(let input) = InboxCardInput.parse(json) else {
            return InboxCardInput(title: String(topic.prefix(120)), level: level, source: "ntfy", ttl: ttl)
        }
        return input
    }

    // MARK: - Assinatura

    /// Uma linha do `GET /<tópicos>/json`. Só eventos `message` viram mensagem (`open`, `keepalive` e `poll_request` não).
    public static func streamLine(_ line: String) -> NtfyMessage? {
        guard let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["event"] as? String == "message",
              let topic = json["topic"] as? String, !topic.isEmpty else { return nil }
        return NtfyMessage(id: json["id"] as? String,
                           topic: topic,
                           title: json["title"] as? String,
                           message: json["message"] as? String,
                           priority: (json["priority"] as? Int).flatMap { (1...5).contains($0) ? $0 : nil } ?? 3,
                           tags: (json["tags"] as? [String]) ?? [],
                           click: json["click"] as? String)
    }

    /// Caminho da assinatura: todos os tópicos numa conexão só. `since` é o id da última mensagem recebida
    /// ou um horário Unix, para pedir o que chegou enquanto a conexão estava caída.
    public static func subscribePath(topics: [String], since: String?) -> String? {
        let valid = topics.filter(isValidTopic)
        guard !valid.isEmpty else { return nil }
        var path = "/" + valid.joined(separator: ",") + "/json"
        if let since, !since.isEmpty, since.unicodeScalars.allSatisfy({ allowedTopic.contains($0) }) {
            path += "?since=\(since)"
        }
        return path
    }

    /// Pedido da assinatura de uma conta do ntfy, com a chave dela. Sem tempo curto: o servidor manda um
    /// `keepalive` a cada 45 s, e a conexão fica aberta.
    public static func subscribeRequest(account: Account, since: String?) throws -> URLRequest {
        guard let path = subscribePath(topics: account.ntfyTopics, since: since) else { throw AccountError.invalidPath }
        var request = try AccountRequest.make(account: account, path: path)
        request.timeoutInterval = 120
        return request
    }

    // MARK: - Publicação compatível (conexão local)

    public enum PublishError: Error, Equatable {
        case badTopic
        case badPriority(String)
        case notJSON
    }

    /// Lê uma publicação no formato do ntfy:
    /// - com `topic` (vindo do caminho): o corpo é o texto e os campos vêm nos cabeçalhos ou na query
    ///   (`X-Title`/`Title`/`t`, `X-Priority`/`Priority`/`p`, `X-Tags`/`Tags`/`ta`, `X-Click`/`Click`, `X-Message`/`m`);
    /// - sem `topic`: o corpo é o JSON do ntfy (`{"topic", "message", "title", "tags", "priority", "click"}`).
    /// Como no ntfy, uma publicação sem texto vira "triggered".
    public static func publish(topic: String?, headers: [String: String], query: [String: String],
                               body: Data) -> Result<NtfyMessage, PublishError> {
        guard let topic else { return publishJSON(body) }
        guard isValidTopic(topic) else { return .failure(.badTopic) }
        func field(_ names: [String]) -> String? {
            for name in names {
                if let value = headers[name] ?? headers["x-\(name)"] ?? query[name], !value.isEmpty { return value }
            }
            return nil
        }
        var priority = 3
        if let raw = field(["priority", "prio", "p"]) {
            guard let parsed = Self.priority(from: raw) else { return .failure(.badPriority(raw)) }
            priority = parsed
        }
        let text = field(["message", "m"]) ?? String(decoding: body.prefix(4096), as: UTF8.self)
        return .success(NtfyMessage(topic: topic,
                                    title: field(["title", "ti", "t"]),
                                    message: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "triggered" : text,
                                    priority: priority,
                                    tags: field(["tags", "tag", "ta"]).map(Self.tags(from:)) ?? [],
                                    click: field(["click"])))
    }

    private static func publishJSON(_ body: Data) -> Result<NtfyMessage, PublishError> {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return .failure(.notJSON) }
        guard let topic = json["topic"] as? String, isValidTopic(topic) else { return .failure(.badTopic) }
        var priority = 3
        if let number = json["priority"] as? Int {
            guard (1...5).contains(number) else { return .failure(.badPriority(String(number))) }
            priority = number
        } else if let raw = json["priority"] as? String {
            guard let parsed = Self.priority(from: raw) else { return .failure(.badPriority(raw)) }
            priority = parsed
        }
        let text = (json["message"] as? String).map { String($0.prefix(4096)) }
        return .success(NtfyMessage(topic: topic,
                                    title: json["title"] as? String,
                                    message: (text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? "triggered" : text,
                                    priority: priority,
                                    tags: (json["tags"] as? [String]) ?? [],
                                    click: json["click"] as? String))
    }
}
