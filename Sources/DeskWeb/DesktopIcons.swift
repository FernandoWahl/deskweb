import DeskWebCore
import Foundation

/// Ícones na mesa, pelo ajuste do próprio Finder (`com.apple.finder CreateDesktop`).
/// Desligado, o Finder não desenha nenhum ícone na mesa (os arquivos continuam na pasta Mesa).
enum DesktopIcons {
    private static let domain = "com.apple.finder" as CFString
    private static let key = "CreateDesktop" as CFString

    /// Padrão do macOS: ligado.
    static var visible: Bool {
        CFPreferencesAppSynchronize(domain)
        return (CFPreferencesCopyAppValue(key, domain) as? Bool) ?? true
    }

    enum Failure: LocalizedError {
        case command(String, Int32)

        var errorDescription: String? {
            switch self {
            case .command(let name, let status): return String(localized: "\(name) terminou com erro (\(status)).", bundle: .ui)
            }
        }
    }

    /// Grava o ajuste e reinicia o Finder para valer (as janelas abertas do Finder voltam sozinhas).
    static func setVisible(_ visible: Bool) throws {
        try run("/usr/bin/defaults", ["write", "com.apple.finder", "CreateDesktop", "-bool", visible ? "true" : "false"])
        try run("/usr/bin/killall", ["Finder"]) // o macOS abre o Finder de novo na hora
    }

    private static func run(_ path: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure.command(URL(fileURLWithPath: path).lastPathComponent, process.terminationStatus)
        }
    }
}
