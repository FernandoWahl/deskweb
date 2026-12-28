import Foundation

/// Serviços com conta em Ajustes › Contas. Cada um sabe onde fica a API e como vai a chave.
public enum AccountService: String, Codable, CaseIterable, Identifiable {
    case github, gitlab, kanbanize, ntfy
    case openGym = "opengym", openNutrition = "opennutrition"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .github: return "GitHub"
        case .gitlab: return "GitLab"
        case .kanbanize: return "Kanbanize"
        case .ntfy: return "ntfy"
        case .openGym: return "openGym"
        case .openNutrition: return "openNutrition"
        }
    }

    /// Endereço já preenchido ao criar a conta (vazio onde cada pessoa ou empresa tem o seu servidor).
    public var defaultURL: String {
        switch self {
        case .github: return "https://github.com"
        case .gitlab: return "https://gitlab.com"
        case .ntfy: return "https://ntfy.sh"
        case .kanbanize, .openGym, .openNutrition: return ""
        }
    }

    public var urlPlaceholder: String {
        switch self {
        case .github: return "https://github.com"
        case .gitlab: return "https://gitlab.com"
        case .kanbanize: return "https://empresa.kanbanize.com"
        case .ntfy: return "https://ntfy.sh"
        case .openGym: return "http://localhost:8080"
        case .openNutrition: return "http://localhost:3000"
        }
    }

    /// Cabeçalho em que a chave vai.
    public var keyHeader: String { self == .kanbanize ? "apikey" : "Authorization" }

    /// No ntfy, `usuário:senha` vai como Basic; um token (`tk_…`), como Bearer.
    public func keyValue(_ key: String) -> String {
        switch self {
        case .kanbanize: return key
        case .ntfy where key.contains(":"): return "Basic " + Data(key.utf8).base64EncodedString()
        default: return "Bearer \(key)"
        }
    }

    /// Caminho usado no botão Testar (a partir da API do serviço, como os widgets usam).
    public var testPath: String {
        switch self {
        case .github: return "/user"
        case .gitlab: return "/api/v4/user"
        case .kanbanize: return "/api/v2/me"
        case .ntfy: return "/v1/account"
        case .openGym: return "/api/token/me"
        case .openNutrition: return "/api/v1/integration/summary?from=2026-01-01&to=2026-01-01" // o token só abre o resumo
        }
    }
}

/// Endereço e chave de um serviço, cadastrados uma vez e escolhidos nas opções de cada widget.
/// Fica nos ajustes do app (sem Keychain, por decisão do projeto); a página e os widgets nunca recebem a chave.
public struct Account: Codable, Equatable, Identifiable {
    public var id: String
    public var service: AccountService
    public var name: String
    public var url: String
    public var key: String
    /// Só no ntfy: tópicos assinados ("alertas, backup"), cada mensagem vira card em Avisos na mesa.
    public var topics: String?
    /// Só no ntfy: minutos que o card fica na mesa; 0 = até ser tirado; nil = `defaultCardMinutes`.
    public var cardMinutes: Int?

    public static let defaultCardMinutes = 60

    public init(id: String = UUID().uuidString, service: AccountService, name: String, url: String, key: String,
                topics: String? = nil, cardMinutes: Int? = nil) {
        self.id = id
        self.service = service
        self.name = name
        self.url = url
        self.key = key
        self.topics = topics
        self.cardMinutes = cardMinutes
    }

    /// Tópicos válidos de uma conta do ntfy (vazio nos outros serviços).
    public var ntfyTopics: [String] { service == .ntfy ? NtfyMessage.topics(from: topics) : [] }

    /// Segundos que o card de uma mensagem fica na mesa; nil = fica até ser tirado.
    public var cardTTL: Double? {
        let minutes = cardMinutes ?? Self.defaultCardMinutes
        return minutes > 0 ? Double(minutes) * 60 : nil
    }

    /// "••••3f9a" para a lista; vazio sem chave.
    public var maskedKey: String {
        let key = self.key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return "" }
        return "••••" + String(key.suffix(4))
    }

    /// Endereço normalizado (sem barra no fim), só http/https com servidor.
    public var baseURL: URL? {
        var text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty, url.query == nil, url.fragment == nil, url.user == nil else { return nil }
        return url
    }

    /// Endereço de cada conta, por id, para os widgets montarem links (abrir o card, o MR...). Só o endereço:
    /// a chave nunca sai do app. Contas sem endereço válido ficam de fora.
    public static func webLinks(_ accounts: [Account]) -> [String: String] {
        var links: [String: String] = [:]
        for account in accounts { if let url = account.baseURL { links[account.id] = url.absoluteString } }
        return links
    }

    /// Nome padrão: "GitHub · github.com".
    public static func suggestedName(service: AccountService, url: String) -> String {
        let host = Account(service: service, name: "", url: url, key: "").baseURL?.host ?? ""
        return host.isEmpty ? service.title : "\(service.title) · \(host)"
    }
}

/// Problemas de uma conta ou de um pedido, com o texto que o widget recebe em `error.code`.
public enum AccountError: Error, Equatable {
    case accountMissing      // o id não é de nenhuma conta (apagada?)
    case invalidAddress      // endereço da conta inválido
    case invalidPath         // caminho fora da API do serviço
    case invalidMethod
    case bodyTooLarge

    public var code: String {
        switch self {
        case .accountMissing: return "account-missing"
        case .invalidAddress: return "account-address"
        case .invalidPath: return "path"
        case .invalidMethod: return "method"
        case .bodyTooLarge: return "body"
        }
    }
}

/// Monta o pedido HTTP de um widget com a chave da conta. Regras:
/// - o caminho é relativo à API do serviço e não pode sair dela (sem `..`, `//`, esquema ou outro servidor);
/// - só GET e POST; o widget só escolhe `content-type` e `accept` (a chave não pode ser trocada);
/// - o servidor do pedido é sempre o da conta (no github.com, api.github.com).
public enum AccountRequest {
    public static let methods: Set<String> = ["GET", "POST"]
    public static let maxBody = 256 * 1024
    public static let maxResponse = 5 * 1024 * 1024
    public static let timeout: TimeInterval = 20
    public static let allowedHeaders: Set<String> = ["content-type", "accept"]
    /// Cabeçalhos da resposta que o widget recebe (limite de consultas e paginação).
    public static let exposedHeaders: Set<String> = ["content-type", "link", "x-ratelimit-remaining", "x-ratelimit-reset",
                                                     "x-total", "x-total-pages", "x-next-page"]

    /// URL final para `path` na conta.
    /// - GitHub: caminhos da API REST (`/user/repos`) ou `/graphql`; no github.com vai para api.github.com,
    ///   no GitHub Enterprise para `<endereço>/api/v3` e `<endereço>/api/graphql`.
    /// - GitLab, Kanbanize, openGym e openNutrition: caminhos que começam com `/api/` (`/api/v4/...`, `/api/graphql`, `/api/v2/...`).
    /// - ntfy: qualquer caminho do servidor (`/<tópico>/json?poll=1`, `/v1/account`).
    public static func url(for account: Account, path: String) throws -> URL {
        guard let base = account.baseURL, let host = base.host?.lowercased() else { throw AccountError.invalidAddress }
        try validate(path: path)
        let pathOnly = String(path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)[0])
        let root: String
        switch account.service {
        case .github:
            let isDotCom = host == "github.com" || host == "www.github.com"
            if pathOnly == "/graphql" {
                root = isDotCom ? "https://api.github.com" : base.absoluteString + "/api"
            } else {
                root = isDotCom ? "https://api.github.com" : base.absoluteString + "/api/v3"
            }
        case .gitlab, .kanbanize, .openGym, .openNutrition:
            guard pathOnly.hasPrefix("/api/") else { throw AccountError.invalidPath }
            root = base.absoluteString
        case .ntfy:
            root = base.absoluteString
        }
        guard let url = URL(string: root + path), let finalHost = url.host?.lowercased() else { throw AccountError.invalidPath }
        let expectedHost = URL(string: root)?.host?.lowercased()
        guard finalHost == expectedHost, url.port == URL(string: root)?.port else { throw AccountError.invalidPath }
        return url
    }

    static func validate(path: String) throws {
        guard path.hasPrefix("/"), !path.hasPrefix("//"), path.count <= 2048 else { throw AccountError.invalidPath }
        let pathOnly = path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)[0]
        let decoded = pathOnly.removingPercentEncoding ?? String(pathOnly)
        let forbidden = ["..", "//", "\\", "@", "#"]
        if forbidden.contains(where: { decoded.contains($0) }) { throw AccountError.invalidPath }
        if path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || $0 == " " }) { throw AccountError.invalidPath }
    }

    /// Pedido pronto: URL da conta, método, os cabeçalhos permitidos do widget e a chave.
    public static func make(account: Account, path: String, method: String = "GET",
                            headers: [String: String] = [:], body: String? = nil) throws -> URLRequest {
        let method = method.uppercased()
        guard methods.contains(method) else { throw AccountError.invalidMethod }
        if let body, body.utf8.count > maxBody { throw AccountError.bodyTooLarge }
        var request = URLRequest(url: try url(for: account, path: path), timeoutInterval: timeout)
        request.httpMethod = method
        request.httpShouldHandleCookies = false
        for (name, value) in headers where allowedHeaders.contains(name.lowercased()) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if request.value(forHTTPHeaderField: "Accept") == nil {
            request.setValue(account.service == .github ? "application/vnd.github+json" : "application/json", forHTTPHeaderField: "Accept")
        }
        let key = account.key.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { request.setValue(account.service.keyValue(key), forHTTPHeaderField: account.service.keyHeader) }
        if method == "POST", let body { request.httpBody = Data(body.utf8) }
        return request
    }

    /// Só os cabeçalhos da resposta que o widget pode ver, em minúsculas.
    public static func exposed(_ headers: [AnyHashable: Any]) -> [String: String] {
        var result: [String: String] = [:]
        for (name, value) in headers {
            let key = String(describing: name).lowercased()
            if exposedHeaders.contains(key) { result[key] = String(describing: value) }
        }
        return result
    }

    /// O Kanbanize responde 401 com este código quando a chave é válida, mas o usuário não tem permissão de API.
    public static func lacksApiAccess(_ data: Data) -> Bool {
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (object?["error"] as? [String: Any])?["code"] as? String == "A000"
    }

    /// Quem é o dono da chave, a partir da resposta do botão Testar (login, username ou nome).
    public static func identity(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let inner = object["data"] as? [String: Any]
        for source in [object, inner].compactMap({ $0 }) {
            for key in ["login", "username", "realname", "name", "email"] {
                if let value = source[key] as? String, !value.isEmpty, value != "*" { return value } // "*" = anônimo no ntfy
            }
        }
        return nil
    }
}
