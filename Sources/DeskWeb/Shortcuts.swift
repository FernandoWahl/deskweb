import Carbon.HIToolbox

/// Atalhos globais. ⌃⌥⌘ + letra não é usado pelo macOS (evitados ⌃⌥⌘8, ⌃⌥⌘, e ⌃⌥⌘. da Acessibilidade).
enum Shortcut: CaseIterable {
    case interactive
    case settings

    var keyCode: UInt32 {
        switch self {
        case .interactive: return UInt32(kVK_ANSI_I)
        case .settings: return UInt32(kVK_ANSI_A)
        }
    }

    static let carbonModifiers = UInt32(controlKey | optionKey | cmdKey)

    /// Para exibir no menu (NSMenuItem.keyEquivalent).
    var key: String {
        switch self {
        case .interactive: return "i"
        case .settings: return "a"
        }
    }

    var display: String { "⌃⌥⌘" + key.uppercased() }
}
