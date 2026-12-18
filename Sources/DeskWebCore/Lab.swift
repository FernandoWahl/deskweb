import Foundation

/// O Lab (web/lab.html, servido pelo Vite do projeto) rodando pelo próprio app, na seção Desenvolvedor dos Ajustes.
/// Só funciona na máquina que tem o código do DeskWeb e o Node: quem baixa o app não vê nada disso.
public enum Lab {
    public static let port = 5173
    public static let url = URL(string: "http://localhost:\(port)/lab.html")!
    /// Chave do Info.plist com a pasta do projeto, gravada pelo scripts/build-app.sh (não vai no build do release).
    public static let sourceRootKey = "DeskWebSourceRoot"

    /// Pasta do projeto: a escolhida nos Ajustes ou, sem ela, a do build.
    public static func sourceRoot(override: String?, bundled: String?) -> URL? {
        for path in [override, bundled] {
            if let path, !path.trimmingCharacters(in: .whitespaces).isEmpty {
                return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
            }
        }
        return nil
    }

    public enum Problem: Equatable {
        case noFolder
        /// A pasta não tem web/lab.html: não é o projeto do DeskWeb.
        case notProject
        /// Falta o `npm --prefix web ci`.
        case noDependencies
    }

    /// O que falta para o Lab rodar a partir de `root`, ou nil se está tudo lá.
    public static func problem(root: URL?, exists: (String) -> Bool = FileManager.default.fileExists(atPath:)) -> Problem? {
        guard let root else { return .noFolder }
        let web = root.appendingPathComponent("web")
        guard exists(web.appendingPathComponent("lab.html").path) else { return .notProject }
        guard exists(web.appendingPathComponent("node_modules/.bin/vite").path) else { return .noDependencies }
        return nil
    }

    /// Comando para o zsh de login (`/bin/zsh -lc`), que acha o Node do Homebrew ou do nvm. O `exec` deixa o
    /// processo ser o próprio Vite: parar o processo para o servidor.
    public static let command = "exec node_modules/.bin/vite --port \(port) --strictPort"

    /// Espera antes de tentar de novo depois de o servidor cair: 2, 4, 8… até 60 s.
    public static func retryDelay(failures: Int) -> TimeInterval {
        min(60, pow(2, Double(max(1, failures))))
    }

    /// As últimas linhas não vazias da saída do Vite, para mostrar o erro nos Ajustes.
    public static func tail(_ output: String, lines: Int = 3) -> String {
        output
            .replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression) // cores do terminal
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .suffix(lines)
            .joined(separator: "\n")
    }
}

/// Conta cliques seguidos no ícone do app: 4 em até 2 s liberam a seção Desenvolvedor.
public struct SecretTaps {
    public private(set) var count = 0
    private var last = Date.distantPast

    public init() {}
    public static let needed = 4
    public static let window: TimeInterval = 2

    /// Registra um clique; devolve true no clique que completa a sequência.
    public mutating func tap(at now: Date = Date()) -> Bool {
        count = now.timeIntervalSince(last) <= Self.window ? count + 1 : 1
        last = now
        guard count >= Self.needed else { return false }
        count = 0
        return true
    }
}
