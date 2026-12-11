import AppKit

/// Janela sem borda que só aceita foco de teclado no modo interação.
final class WallpaperWindow: NSWindow {
    var acceptsKeyFocus = false

    override var canBecomeKey: Bool { acceptsKeyFocus }
    override var canBecomeMain: Bool { acceptsKeyFocus }
}
