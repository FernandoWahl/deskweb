import AppKit
import Combine
import DeskWebCore
import SwiftUI

/// Janela única de ajustes; reaproveitada entre aberturas. O título acompanha a seção aberta.
final class SettingsWindowController {
    private let model: SettingsModel
    private var window: NSWindow?
    private var titleSubscription: AnyCancellable?

    init(model: SettingsModel) {
        self.model = model
    }

    func show(pane: SettingsPane? = nil) {
        model.resetToActiveProfile()
        if let pane { model.pane = pane }
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model).followsAppLanguage()))
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView] // tamanho fixo: o layout não se adapta
        window.toolbar = NSToolbar(identifier: "settings") // barra de título unificada com a barra lateral
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 900, height: 620))
        window.collectionBehavior.insert(.fullScreenNone)
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        window.isReleasedWhenClosed = false
        window.center()
        let languageChanged = NotificationCenter.default.publisher(for: AppLocalization.didChange).map { _ in () }.prepend(())
        titleSubscription = model.$pane.combineLatest(languageChanged).sink { [weak window] pane, _ in
            window?.title = (pane ?? .wallpapers).title
        }
        return window
    }
}

/// Redesenha a tela no idioma do app quando ele muda: `Text("…")` segue o `\.locale` do ambiente e o `.id`
/// recalcula os `String(localized:)`. A seção aberta fica no modelo, então não se perde.
private struct AppLanguageModifier: ViewModifier {
    @State private var code = AppLocalization.code
    @State private var locale = AppLocalization.locale

    func body(content: Content) -> some View {
        content
            .environment(\.locale, locale)
            .id(code + "|" + locale.identifier)
            .onReceive(NotificationCenter.default.publisher(for: AppLocalization.didChange)) { _ in
                code = AppLocalization.code
                locale = AppLocalization.locale
            }
    }
}

extension View {
    func followsAppLanguage() -> some View { modifier(AppLanguageModifier()) }
}
