import AppKit
import Combine
import DeskWebCore

/// Ícone na barra de menu: Ajustes, modo interação, recarregar e sair.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let manager: WallpaperManager
    private let updates: UpdateChecker
    private let openSettings: () -> Void
    private var updateSubscription: AnyCancellable?
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    init(manager: WallpaperManager, updates: UpdateChecker, openSettings: @escaping () -> Void) {
        self.manager = manager
        self.updates = updates
        self.openSettings = openSettings
        super.init()
        updateSubscription = updates.$state.receive(on: RunLoop.main).sink { [weak self] _ in self?.refreshImage() }
        menu.autoenablesItems = false // respeita isEnabled dos itens
        menu.delegate = self
        statusItem.menu = menu
        refreshIcon()
    }

    /// Com versão nova no GitHub, o ícone ganha um ponto (como o de "tem novidade" do macOS).
    private func refreshImage() {
        let symbol = NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: "DeskWeb")
        guard updates.available != nil, let symbol else {
            statusItem.button?.image = symbol
            return
        }
        let size = symbol.size
        let badged = NSImage(size: size, flipped: false) { rect in
            symbol.draw(in: rect)
            NSColor.black.setFill() // modelo: o macOS pinta na cor da barra
            NSBezierPath(ovalIn: NSRect(x: rect.maxX - 6, y: rect.maxY - 6, width: 6, height: 6)).fill()
            return true
        }
        badged.isTemplate = true
        badged.accessibilityDescription = String(localized: "DeskWeb: atualização disponível", bundle: .ui)
        statusItem.button?.image = badged
    }

    /// Ícone apagado quando desativado.
    private func refreshIcon() {
        statusItem.button?.appearsDisabled = !manager.isEnabled
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if let release = updates.available, let version = release.version {
            let item = ActionItem(String(localized: "Atualização disponível: \(version.description)…", bundle: .ui)) { [weak self] in
                self?.updates.openRelease()
            }
            item.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(item)
            menu.addItem(.separator())
        }

        let enabled = manager.isEnabled
        menu.addItem(ActionItem(enabled ? String(localized: "Desativar", bundle: .ui) : String(localized: "Ativar", bundle: .ui)) { [weak self] in
            guard let self else { return }
            self.manager.setEnabled(!self.manager.isEnabled)
            self.refreshIcon()
        })
        menu.addItem(ActionItem(String(localized: "Ajustes…", bundle: .ui), shortcut: .settings) { [weak self] in self?.openSettings() })
        menu.addItem(.separator())

        let interactive = ActionItem(String(localized: "Modo interação", bundle: .ui), shortcut: .interactive) { [weak self] in self?.manager.toggleInteractive() }
        interactive.state = manager.isInteractive && !manager.isEditingWidgets ? .on : .off
        interactive.isEnabled = enabled
        menu.addItem(interactive)
        let widgets = ActionItem(String(localized: "Editar widgets", bundle: .ui)) { [weak self] in self?.manager.toggleEditingWidgets() }
        widgets.state = manager.isEditingWidgets ? .on : .off
        widgets.isEnabled = enabled
        menu.addItem(widgets)
        let reload = ActionItem(String(localized: "Recarregar todas", bundle: .ui), key: "r") { [weak self] in self?.manager.reloadAll() }
        reload.isEnabled = enabled
        menu.addItem(reload)

        menu.addItem(.separator())
        menu.addItem(ActionItem(String(localized: "Sair do DeskWeb", bundle: .ui), key: "q") { NSApp.terminate(nil) })
    }
}

/// NSMenuItem que executa uma closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
    }

    /// Mostra o atalho global ao lado do item (e o aceita com o menu aberto).
    convenience init(_ title: String, shortcut: Shortcut, handler: @escaping () -> Void) {
        self.init(title, key: shortcut.key, handler: handler)
        keyEquivalentModifierMask = [.control, .option, .command]
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) não suportado")
    }

    @objc private func run() {
        handler()
    }
}
