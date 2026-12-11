import Foundation
import ServiceManagement

/// "Abrir ao iniciar sessão": o próprio app como item de início (Ajustes do Sistema › Geral › Itens de Início).
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// O macOS pode pedir aprovação em Itens de Início; nesse caso o status fica `.requiresApproval`.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
