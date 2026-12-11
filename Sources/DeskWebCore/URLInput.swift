import Foundation

/// Converte o texto digitado pelo usuário numa URL carregável.
/// Aceita: URL completa (http/https/file), domínio sem esquema, host local com porta e caminho de arquivo.
public enum URLInput {
    private static let allowedSchemes: Set<String> = ["http", "https", "file"]

    public static func normalize(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if text.hasPrefix("/") || text.hasPrefix("~") {
            return fileURL(from: text)
        }

        if let url = URL(string: text),
           let scheme = url.scheme?.lowercased(),
           allowedSchemes.contains(scheme),
           scheme == "file" || url.host?.isEmpty == false {
            return url
        }

        let scheme = isLocalHost(text) ? "http" : "https"
        guard let url = URL(string: "\(scheme)://\(text)"), url.host?.isEmpty == false else {
            return nil
        }
        return url
    }

    /// Caminho local, com query (`?a=1`) e fragmento (`#x`) opcionais, que não fazem parte do nome do arquivo.
    private static func fileURL(from text: String) -> URL? {
        var rest = Substring(text)
        var fragment: String?
        if let hash = rest.firstIndex(of: "#") {
            fragment = String(rest[rest.index(after: hash)...])
            rest = rest[..<hash]
        }
        var query: String?
        if let mark = rest.firstIndex(of: "?") {
            query = String(rest[rest.index(after: mark)...])
            rest = rest[..<mark]
        }
        let base = URL(fileURLWithPath: (String(rest) as NSString).expandingTildeInPath)
        guard query != nil || fragment != nil else { return base }
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return base }
        components.query = query
        components.fragment = fragment
        return components.url ?? base
    }

    private static func isLocalHost(_ text: String) -> Bool {
        let hostAndPort = text.split(separator: "/", maxSplits: 1).first.map(String.init) ?? ""
        let host = hostAndPort.split(separator: ":").first.map(String.init)?.lowercased() ?? ""
        return host == "localhost"
            || host.hasSuffix(".local")
            || host.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) != nil
    }
}
