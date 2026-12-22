import AppKit
import CoreServices

/// Permissão de Automação do Mail (Ajustes do Sistema › Privacidade › Automação), para ler os e-mails pelo AppleScript.
enum MailAutomation {
    static let bundleID = "com.apple.mail"

    static var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }

    /// Estado sem perguntar. Com o Mail fechado o macOS não responde (`procNotFound`): conta como ainda não perguntado.
    static func access() -> PermissionState {
        switch determine(ask: false) {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        default: return .notAsked
        }
    }

    /// Mostra o pedido do macOS. O Mail precisa estar aberto: abre escondido, sem tirar o foco. Bloqueia até a
    /// resposta, por isso roda fora da main thread.
    static func request(completion: @escaping (PermissionState) -> Void) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            completion(.denied)
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error { NSLog("DeskWeb: não abriu o Mail para pedir a permissão: \(error.localizedDescription)") }
            DispatchQueue.global(qos: .userInitiated).async {
                var status = determine(ask: true)
                // Logo depois de abrir, o Mail ainda pode não aceitar eventos: tenta por alguns segundos.
                var tries = 0
                while status == OSStatus(procNotFound), tries < 20 {
                    Thread.sleep(forTimeInterval: 0.25)
                    status = determine(ask: true)
                    tries += 1
                }
                let state: PermissionState = status == noErr ? .granted : (status == OSStatus(errAEEventNotPermitted) ? .denied : .notAsked)
                DispatchQueue.main.async { completion(state) }
            }
        }
    }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func determine(ask: Bool) -> OSStatus {
        var target = AEAddressDesc()
        let id = Array(bundleID.utf8)
        let created = id.withUnsafeBytes { AECreateDesc(DescType(typeApplicationBundleID), $0.baseAddress, $0.count, &target) }
        guard created == noErr else { return OSStatus(created) }
        defer { AEDisposeDesc(&target) }
        return AEDeterminePermissionToAutomateTarget(&target, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask)
    }
}
