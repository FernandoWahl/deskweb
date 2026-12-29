import Foundation

/// Um card na "Caixa de entrada" da mesa, mandado por script, n8n, CI ou por um agente pelo MCP.
public struct InboxCard: Codable, Equatable, Identifiable {
    public enum Level: String, Codable, CaseIterable {
        case info, ok, warning, error
    }

    public var id: String
    public var title: String
    public var text: String?
    public var level: Level
    /// Quem mandou ("n8n · Deploy", "backup.sh", "Claude (MCP)").
    public var source: String?
    /// SF Symbol opcional, para widgets que queiram um ícone.
    public var icon: String?
    public var created: EpochMillis
    public var updated: EpochMillis
    /// Quando some sozinho; nil = fica até alguém tirar.
    public var expires: EpochMillis?
    /// Link aberto ao clicar no card (só esquemas de `ExternalLink`).
    public var url: String?
    /// Respostas que a pessoa pode dar clicando no card.
    public var buttons: [String]?
    /// O botão em que a pessoa clicou.
    public var answer: String?
    /// Andamento, de 0 a 100.
    public var progress: Double?

    public init(id: String, title: String, text: String? = nil, level: Level = .info, source: String? = nil, icon: String? = nil,
                created: EpochMillis, updated: EpochMillis, expires: EpochMillis? = nil, url: String? = nil) {
        self.url = url
        self.id = id
        self.title = title
        self.text = text
        self.level = level
        self.source = source
        self.icon = icon
        self.created = created
        self.updated = updated
        self.expires = expires
    }
}

/// O que chega em `POST /v1/cards` ou na ferramenta `post_card` do MCP.
public struct InboxCardInput: Equatable {
    public var id: String?
    public var title: String
    public var text: String?
    public var level: InboxCard.Level
    public var source: String?
    public var icon: String?
    /// Segundos até sumir; nil = fica.
    public var ttl: Double?
    /// Link do card (PR, deploy, execução do n8n...); nil = sem link.
    public var url: String?
    /// Como o texto, valem até a próxima atualização do card.
    public var buttons: [String]?
    public var progress: Double?

    public init(id: String? = nil, title: String, text: String? = nil, level: InboxCard.Level = .info, source: String? = nil,
                icon: String? = nil, ttl: Double? = nil, url: String? = nil) {
        self.url = url
        self.id = id
        self.title = title
        self.text = text
        self.level = level
        self.source = source
        self.icon = icon
        self.ttl = ttl
    }

    public enum ParseError: Error, Equatable {
        case notJSON
        case missingTitle
        case badLevel(String)
    }

    /// Aceita `level` em inglês (info, ok, warning, error) ou em português (info, ok, alerta, erro).
    public static func parse(_ json: [String: Any]) -> Result<InboxCardInput, ParseError> {
        guard let title = (json["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            return .failure(.missingTitle)
        }
        var level = InboxCard.Level.info
        if let raw = json["level"] as? String {
            let aliases: [String: InboxCard.Level] = ["alerta": .warning, "aviso": .warning, "erro": .error, "sucesso": .ok, "success": .ok]
            guard let parsed = InboxCard.Level(rawValue: raw) ?? aliases[raw] else { return .failure(.badLevel(raw)) }
            level = parsed
        }
        let ttl = (json["ttl"] as? Double) ?? (json["ttl"] as? Int).map(Double.init) ?? (json["ttl_seconds"] as? Double)
            ?? (json["ttl_seconds"] as? Int).map(Double.init)
        var input = InboxCardInput(id: (json["id"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(80)) },
                                   title: String(title.prefix(120)),
                                   text: (json["text"] as? String).map { String($0.prefix(500)) },
                                   level: level,
                                   source: (json["source"] as? String).map { String($0.prefix(60)) },
                                   icon: json["icon"] as? String,
                                   ttl: ttl.flatMap { $0 > 0 ? $0 : nil },
                                   url: (json["url"] as? String).flatMap(ExternalLink.url)?.absoluteString)
        var buttons: [String] = []
        for raw in json["buttons"] as? [Any] ?? [] {
            guard let label = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else { continue }
            let short = String(label.prefix(40))
            if !buttons.contains(short) { buttons.append(short) }
        }
        input.buttons = buttons.isEmpty ? nil : Array(buttons.prefix(4))
        input.progress = (json["progress"] as? NSNumber).map { min(100, max(0, $0.doubleValue)) }
        return .success(input)
    }

    public static func parse(_ body: Data) -> Result<InboxCardInput, ParseError> {
        guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return .failure(.notJSON) }
        return parse(json)
    }
}

/// Cards ativos. O mesmo id atualiza o card; no máximo `limit` cards (os mais antigos saem).
public struct InboxStore: Codable, Equatable {
    public static let limit = 50
    public private(set) var cards: [InboxCard] = []

    public init(cards: [InboxCard] = []) {
        self.cards = cards
    }

    /// Cria ou atualiza. Devolve o card gravado.
    @discardableResult
    public mutating func upsert(_ input: InboxCardInput, now: Date = Date()) -> InboxCard {
        let ms = now.epochMillis
        let expires = input.ttl.map { ms + $0 * 1000 }
        let id = input.id ?? "card-\(UUID().uuidString.prefix(8).lowercased())"
        if let index = cards.firstIndex(where: { $0.id == id }) {
            var card = cards[index]
            card.title = input.title
            card.text = input.text
            card.level = input.level
            card.source = input.source ?? card.source
            card.icon = input.icon ?? card.icon
            card.updated = ms
            card.expires = expires
            card.url = input.url ?? card.url
            (card.buttons, card.progress, card.answer) = (input.buttons, input.progress, nil)
            cards.remove(at: index)
            cards.append(card)
            return card
        }
        var card = InboxCard(id: id, title: input.title, text: input.text, level: input.level, source: input.source,
                             icon: input.icon, created: ms, updated: ms, expires: expires, url: input.url)
        (card.buttons, card.progress) = (input.buttons, input.progress)
        cards.append(card)
        if cards.count > Self.limit { cards.removeFirst(cards.count - Self.limit) }
        return card
    }

    /// A pessoa clicou num botão do card. Respondido, ele some em 10 minutos, tempo de o agente ler. False se não havia
    /// esse botão ou se já tinha resposta.
    public mutating func answer(id: String, _ answer: String, now: Date = Date()) -> Bool {
        guard let index = cards.firstIndex(where: { $0.id == id }), cards[index].answer == nil,
              cards[index].buttons?.contains(answer) == true else { return false }
        cards[index].answer = answer
        cards[index].expires = min(cards[index].expires ?? .infinity, now.epochMillis + 600_000)
        return true
    }

    @discardableResult
    public mutating func remove(id: String) -> Bool {
        let before = cards.count
        cards.removeAll { $0.id == id }
        return cards.count != before
    }

    @discardableResult
    public mutating func removeAll() -> Bool {
        defer { cards.removeAll() }
        return !cards.isEmpty
    }

    @discardableResult
    public mutating func expire(now: Date = Date()) -> Bool {
        let ms = now.epochMillis
        let before = cards.count
        cards.removeAll { ($0.expires ?? .infinity) <= ms }
        return cards.count != before
    }

    /// Mais recentes primeiro.
    public var sorted: [InboxCard] { cards.sorted { $0.updated > $1.updated } }
}
