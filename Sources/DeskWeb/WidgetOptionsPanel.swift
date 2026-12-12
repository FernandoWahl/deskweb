import AppKit
import DeskWebCore
import SwiftUI

/// A tela de Opções de um widget, aberta pelo modo de edição da mesa (engrenagem ou logo depois de adicionar).
/// Fica num painel por cima das janelas da mesa, no meio da tela do widget. Um por vez.
final class WidgetOptionsPanel {
    private weak var manager: WallpaperManager?
    private var panel: NSPanel?
    private(set) var instance: String?

    init(manager: WallpaperManager) {
        self.manager = manager
    }

    func show(instance: String, screen id: String) {
        guard let manager, let placement = manager.placements(for: id).first(where: { $0.id == instance }),
              let widget = manager.library.widget(id: placement.widget), let manifest = widget.compiled?.manifest,
              !manifest.options.isEmpty else { return }
        close()
        self.instance = instance
        let sheet = WidgetOptionsSheet(
            title: widget.title, manifest: manifest,
            subtitle: String(localized: "\(placement.w) × \(placement.h) quadros", bundle: .ui),
            chosen: placement.options, accounts: manager.accountList,
            onManageAccounts: { [weak manager] in
                manager?.setEditingWidgets(false)
                manager?.openSettings?(.accounts)
            },
            onClose: { [weak self] in self?.close() }
        ) { [weak manager] values in
            manager?.setOptions(values, for: instance, on: id)
        }
        let host = NSHostingView(rootView: sheet)
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.title = String(localized: "Opções de \(widget.title)", bundle: .ui)
        panel.contentView = host
        panel.isReleasedWhenClosed = false
        panel.level = .floating // acima das janelas da mesa no modo de edição
        panel.hidesOnDeactivate = false
        if let frame = manager.screenFrame(for: id) {
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.midY - panel.frame.height / 2))
        } else {
            panel.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
        instance = nil
    }
}

/// Item de menu que chama uma função (o NSMenu do AppKit pede alvo e seletor).
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) não é usado") }

    @objc private func run() { handler() }
}
