import AppKit
import Combine
import DeskWebCore

/// Ícone na barra de menu: Ajustes, modo interação, recarregar e sair.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let manager: WallpaperManager
    private let updates: UpdateChecker
    private let openSettings: (SettingsPane?) -> Void
    private let whatsNew: () -> Void
    private var updateSubscription: AnyCancellable?
    private var energySubscription: AnyCancellable?
    /// Ponto laranja no ícone enquanto a página estiver pausada (fora da tela bloqueada).
    private let pauseDot = NSView(frame: NSRect(x: 0, y: 0, width: 6, height: 6))
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    init(manager: WallpaperManager, updates: UpdateChecker, whatsNew: @escaping () -> Void, openSettings: @escaping (SettingsPane?) -> Void) {
        self.manager = manager
        self.updates = updates
        self.whatsNew = whatsNew
        self.openSettings = openSettings
        super.init()
        updateSubscription = updates.$state.receive(on: RunLoop.main).sink { [weak self] _ in self?.refreshImage() }
        menu.autoenablesItems = false // respeita isEnabled dos itens
        menu.delegate = self
        statusItem.menu = menu
        installPauseDot()
        energySubscription = manager.energy.$reason.receive(on: RunLoop.main).sink { [weak self] reason in
            self?.pauseDot.isHidden = !Self.showsPause(reason)
        }
        refreshIcon()
    }

    /// Pausas que a pessoa vê e pode desfazer pelo menu (mesa coberta e tela bloqueada, não).
    private static func showsPause(_ reason: PauseReason?) -> Bool {
        guard let reason else { return false }
        return reason != .away && reason != .covered
    }

    private func installPauseDot() {
        guard let button = statusItem.button else { return }
        pauseDot.wantsLayer = true
        pauseDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
        pauseDot.layer?.cornerRadius = 3
        pauseDot.isHidden = true
        pauseDot.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(pauseDot)
        NSLayoutConstraint.activate([
            pauseDot.widthAnchor.constraint(equalToConstant: 6),
            pauseDot.heightAnchor.constraint(equalToConstant: 6),
            pauseDot.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -2),
            pauseDot.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -3),
        ])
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
        addProfileItems(to: menu) // vale também desativado: escolhe o que aparece ao ativar
        if enabled { addEnergyItems(to: menu) }
        menu.addItem(ActionItem(enabled ? String(localized: "Desativar", bundle: .ui) : String(localized: "Ativar", bundle: .ui)) { [weak self] in
            guard let self else { return }
            self.manager.setEnabled(!self.manager.isEnabled)
            self.refreshIcon()
        })
        menu.addItem(ActionItem(String(localized: "Ajustes…", bundle: .ui), shortcut: .settings) { [weak self] in self?.openSettings(nil) })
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
        menu.addItem(ActionItem(String(localized: "O que há de novo…", bundle: .ui)) { [weak self] in self?.whatsNew() })
        menu.addItem(ActionItem(String(localized: "Sair do DeskWeb", bundle: .ui), key: "q") { NSApp.terminate(nil) })
    }

    /// Submenu "Perfil: <ativo>" com todos os perfis (✓ no ativo), Novo perfil e Editar perfis.
    private func addProfileItems(to menu: NSMenu) {
        let profiles = manager.profiles
        guard let active = profiles.first(where: { $0.id == manager.activeProfileID }) else { return }
        let submenu = NSMenu()
        let automation = manager.automation
        let detail = automation.reason.detail { $0.formatted(date: .omitted, time: .shortened) }
        if automation.hasManualChoice {
            // Escolha sua por cima das regras: dá para voltar a segui-las já.
            submenu.addItem(ActionItem(String(localized: "Voltar à troca automática", bundle: .ui)) { [weak self] in
                self?.manager.automation.resumeAutomatic()
            })
            submenu.addItem(.separator())
        }
        for profile in profiles {
            let item = ActionItem(profile.name) { [weak self] in self?.manager.activateProfile(profile.id) }
            item.state = profile.id == active.id ? .on : .off
            item.image = Self.profileImage(profile)
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        submenu.addItem(ActionItem(String(localized: "Novo perfil…", bundle: .ui)) { [weak self] in self?.openSettings(.profiles) })
        submenu.addItem(ActionItem(String(localized: "Editar perfis…", bundle: .ui)) { [weak self] in self?.openSettings(.profiles) })
        let title = detail.map { String(localized: "Perfil: \(active.name) · \($0)", bundle: .ui) }
            ?? String(localized: "Perfil: \(active.name)", bundle: .ui)
        let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        root.image = Self.profileImage(active)
        root.submenu = submenu
        menu.addItem(root)
        menu.addItem(.separator())
    }

    /// Quadradinho colorido com o símbolo, como nos Ajustes.
    private static func profileImage(_ profile: Profile) -> NSImage {
        let size = NSSize(width: 16, height: 16)
        return NSImage(size: size, flipped: false) { rect in
            profile.color.nsColor.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
            if let symbol = NSImage(systemSymbolName: profile.symbol.systemName, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold).applying(.init(paletteColors: [.white]))) {
                let s = symbol.size
                symbol.draw(in: NSRect(x: (rect.width - s.width) / 2, y: (rect.height - s.height) / 2, width: s.width, height: s.height))
            }
            return true
        }
    }

    /// Pausado: motivo, quando volta e "Retomar agora". Animando: "Pausar agora".
    private func addEnergyItems(to menu: NSMenu) {
        let energy = manager.energy
        if let reason = energy.reason, Self.showsPause(reason) {
            let header = NSMenuItem(title: reason.title, action: nil, keyEquivalent: "")
            header.image = NSImage(systemSymbolName: "pause.circle.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [.white, .systemOrange]))
            header.isEnabled = false
            header.toolTip = reason.detail
            if #available(macOS 14.4, *) { header.subtitle = reason.detail }
            menu.addItem(header)
            menu.addItem(ActionItem(String(localized: "Retomar agora", bundle: .ui)) { energy.resumeNow() })
        } else {
            menu.addItem(ActionItem(String(localized: "Pausar agora", bundle: .ui)) { energy.pauseNow() })
        }
        menu.addItem(.separator())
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
