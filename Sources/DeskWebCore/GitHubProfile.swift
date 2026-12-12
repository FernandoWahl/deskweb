import Foundation

/// Perfil do GitHub de quem fez um widget: só o nome de usuário ("FernandoWahl") ou o endereço do perfil.
public enum GitHubProfile {
    private static let username = #"^[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38}$"#

    /// Nome de usuário válido, aceitando também "@nome" e "https://github.com/nome"; nil para o resto.
    public static func username(from text: String?) -> String? {
        guard var value = text?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        for prefix in ["https://github.com/", "http://github.com/", "github.com/", "@"] where value.lowercased().hasPrefix(prefix) {
            value = String(value.dropFirst(prefix.count))
        }
        if value.hasSuffix("/") { value.removeLast() }
        return value.range(of: username, options: .regularExpression) != nil ? value : nil
    }

    /// https://github.com/<usuário>, só para nomes válidos.
    public static func url(from text: String?) -> URL? {
        username(from: text).flatMap { URL(string: "https://github.com/\($0)") }
    }
}
