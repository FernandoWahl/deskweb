import AppKit
import DeskWebCore

/// Aberto direto do DMG ou de Downloads, o app oferece se copiar para /Applications (onde "abrir ao iniciar
/// sessão" e as atualizações funcionam direito) e reabre de lá. Não apaga a cópia original.
enum MoveToApplications {
    private static let skipKey = "moveToApplications.skip"

    static func offerIfNeeded() {
        let bundle = Bundle.main.bundleURL.resolvingSymlinksInPath()
        guard shouldOffer(path: bundle.path), !UserDefaults.standard.bool(forKey: skipKey) else { return }

        let alert = NSAlert()
        alert.messageText = String(localized: "Mover o DeskWeb para Aplicativos?", bundle: .ui)
        alert.informativeText = String(localized: "Ele está rodando fora da pasta Aplicativos. Lá ele pode abrir ao iniciar sessão e ser atualizado sem surpresas.", bundle: .ui)
        alert.addButton(withTitle: String(localized: "Mover para Aplicativos", bundle: .ui))
        alert.addButton(withTitle: String(localized: "Agora não", bundle: .ui))
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = String(localized: "Não perguntar de novo", bundle: .ui)
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()
        if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: skipKey) }
        guard answer == .alertFirstButtonReturn else { return }

        do {
            let target = try copyToApplications(bundle)
            relaunch(at: target)
        } catch {
            let failure = NSAlert(error: error)
            failure.messageText = String(localized: "Não foi possível copiar para Aplicativos.", bundle: .ui)
            failure.runModal()
        }
    }

    /// Fora de /Applications e de ~/Applications, e não é um build de desenvolvimento (pasta build/ ou .build/).
    static func shouldOffer(path: String) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/") { return false }
        if path.contains("/build/") || path.contains("/.build/") { return false }
        return true
    }

    private static func copyToApplications(_ source: URL) throws -> URL {
        let manager = FileManager.default
        let target = URL(fileURLWithPath: "/Applications").appendingPathComponent(source.lastPathComponent)
        let staging = URL(fileURLWithPath: "/Applications").appendingPathComponent(".\(source.lastPathComponent).novo")
        try? manager.removeItem(at: staging)
        try manager.copyItem(at: source, to: staging)
        if manager.fileExists(atPath: target.path) {
            _ = try manager.replaceItemAt(target, withItemAt: staging)
        } else {
            try manager.moveItem(at: staging, to: target)
        }
        return target
    }

    private static func relaunch(at url: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if error == nil { NSApp.terminate(nil) }
            }
        }
    }
}
