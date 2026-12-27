import AppKit
import Combine
import DeskWebCore

/// Ícone na barra de menu: estado (pausar, desativar), perfil, modo interação, widgets, recarregar, Ajustes e sair.
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let manager: WallpaperManager
    private let updates: UpdateChecker
    private let openSettings: (SettingsPane?) -> Void
    private let whatsNew: () -> Void
    private let tour: () -> Void
    private var updateSubscription: AnyCancellable?
    private var energySubscription: AnyCancellable?
    /// Ponto laranja no ícone enquanto a página estiver pausada (fora da tela bloqueada).
    private let pauseDot = NSView(frame: NSRect(x: 0, y: 0, width: 6, height: 6))
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    init(manager: WallpaperManager, updates: UpdateChecker, whatsNew: @escaping () -> Void, tour: @escaping () -> Void, openSettings: @escaping (SettingsPane?) -> Void) {
        self.manager = manager
        self.updates = updates
        self.whatsNew = whatsNew
        self.tour = tour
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
                self?.manager.openSettings?(.about)
            }
            item.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(item)
            menu.addItem(.separator())
        }

        // Ordem: estado (o que está acontecendo e como mudar), perfil, ações do dia a dia e, no fim, Ajustes e Sair.
        let enabled = manager.isEnabled
        addStateItems(to: menu, enabled: enabled)
        addProfileItems(to: menu) // vale também desativado: escolhe o que aparece ao ativar

        if enabled {
            let pinned = manager.isInteractionPinned
            let title = pinned ? String(localized: "Modo interação (sempre ligado)", bundle: .ui) : String(localized: "Modo interação", bundle: .ui)
            let interactive = ActionItem(title, shortcut: .interactive) { [weak self] in self?.manager.toggleInteractive() }
            interactive.state = manager.isInteractive && !manager.isEditingWidgets ? .on : .off
            interactive.isEnabled = !pinned // desliga em Ajustes › Geral e Sobre
            menu.addItem(interactive)
            let widgets = ActionItem(String(localized: "Editar widgets", bundle: .ui)) { [weak self] in self?.manager.toggleEditingWidgets() }
            widgets.state = manager.isEditingWidgets ? .on : .off
            menu.addItem(widgets)
            menu.addItem(ActionItem(String(localized: "Recarregar páginas", bundle: .ui), key: "r") { [weak self] in self?.manager.reloadAll() })
            menu.addItem(.separator())
        }

        if manager.lab.developerMode {
            menu.addItem(ActionItem(String(localized: "Abrir o Lab", bundle: .ui)) { [weak self] in self?.manager.lab.open() })
        }
        menu.addItem(ActionItem(String(localized: "Ajustes…", bundle: .ui), shortcut: .settings) { [weak self] in self?.openSettings(nil) })
        menu.addItem(ActionItem(String(localized: "O que há de novo…", bundle: .ui)) { [weak self] in self?.whatsNew() })
        menu.addItem(ActionItem(String(localized: "Apresentação…", bundle: .ui)) { [weak self] in self?.tour() })
        menu.addItem(ActionItem(String(localized: "Sair do DeskWeb", bundle: .ui), key: "q") { NSApp.terminate(nil) })
    }

    /// Cabeçalho com o estado (animando, pausado e por quê, desativado) e, logo abaixo, como mudá-lo:
    /// Pausar ou Retomar e Desativar, ou só Ativar.
    private func addStateItems(to menu: NSMenu, enabled: Bool) {
        guard enabled else {
            menu.addItem(Self.header(String(localized: "DeskWeb desativado", bundle: .ui), symbol: "circle", color: .secondaryLabelColor))
            menu.addItem(ActionItem(String(localized: "Ativar", bundle: .ui)) { [weak self] in self?.toggleEnabled() })
            menu.addItem(.separator())
            return
        }
        let energy = manager.energy
        if let reason = energy.reason {
            let header = Self.header(reason.title, symbol: "pause.circle.fill", color: .systemOrange)
            header.toolTip = reason.detail
            if #available(macOS 14.4, *) { header.subtitle = reason.detail }
            menu.addItem(header)
        } else {
            menu.addItem(Self.header(String(localized: "Animando", bundle: .ui), symbol: "circle.fill", color: .systemGreen))
        }
        // Mesa coberta e tela bloqueada pausam sozinhas e voltam sozinhas: aí só dá para pausar de vez.
        if let reason = energy.reason, Self.showsPause(reason) {
            menu.addItem(ActionItem(String(localized: "Retomar agora", bundle: .ui)) { energy.resumeNow() })
        } else {
            menu.addItem(ActionItem(String(localized: "Pausar agora", bundle: .ui)) { energy.pauseNow() })
        }
        menu.addItem(ActionItem(String(localized: "Desativar", bundle: .ui)) { [weak self] in self?.toggleEnabled() })
        menu.addItem(.separator())
    }

    private func toggleEnabled() {
        manager.setEnabled(!manager.isEnabled)
        refreshIcon()
    }

    /// Linha cinza, sem ação, com um símbolo colorido.
    private static func header(_ title: String, symbol: String, color: NSColor) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .regular).applying(.init(paletteColors: [color])))
        item.isEnabled = false
        return item
    }

    /// Submenu "Perfil: <ativo>" com todos os perfis (✓ no ativo), Novo perfil e Editar perfis.
    private func addProfileItems(to menu: NSMenu) {
        guard let root = Self.profileItem(manager: manager, openSettings: openSettings) else { return }
        menu.addItem(root)
        menu.addItem(.separator())
    }

    /// Item "Perfil: <ativo>" com o submenu dos perfis; também usado no menu da mesa (`screen`), onde uma tela com
    /// perfil fixo mostra e troca o dela.
    static func profileItem(manager: WallpaperManager, screen: String? = nil,
                            openSettings: @escaping (SettingsPane?) -> Void) -> NSMenuItem? {
        let profiles = manager.profiles
        if let screen, let fixed = profiles.first(where: { $0.id == manager.store.fixedProfileID(for: screen) }) {
            return fixedProfileItem(fixed, manager: manager, screen: screen, openSettings: openSettings)
        }
        guard let active = profiles.first(where: { $0.id == manager.activeProfileID }) else { return nil }
        let submenu = NSMenu()
        let automation = manager.automation
        let detail = automation.reason.detail { $0.formatted(date: .omitted, time: .shortened) }
        if automation.hasManualChoice {
            // Escolha sua por cima das regras: dá para voltar a segui-las já.
            submenu.addItem(ActionItem(String(localized: "Voltar à troca automática", bundle: .ui)) { [weak manager] in
                manager?.automation.resumeAutomatic()
            })
            submenu.addItem(.separator())
        }
        for profile in profiles {
            let item = ActionItem(profile.name) { [weak manager] in manager?.activateProfile(profile.id) }
            item.state = profile.id == active.id ? .on : .off
            item.image = profileImage(profile)
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        submenu.addItem(ActionItem(String(localized: "Gerenciar perfis…", bundle: .ui)) { openSettings(.profiles) })
        let title = detail.map { String(localized: "Perfil: \(active.name) · \($0)", bundle: .ui) }
            ?? String(localized: "Perfil: \(active.name)", bundle: .ui)
        let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        root.image = profileImage(active)
        root.submenu = submenu
        return root
    }

    private static func fixedProfileItem(_ fixed: Profile, manager: WallpaperManager, screen: String,
                                         openSettings: @escaping (SettingsPane?) -> Void) -> NSMenuItem {
        let submenu = NSMenu()
        let isDesk = DeskID.isDesk(screen)
        submenu.addItem(ActionItem(isDesk ? String(localized: "Igual à tela", bundle: .ui) : String(localized: "Seguir o perfil ativo", bundle: .ui)) { [weak manager] in
            manager?.setProfile(nil, on: screen)
        })
        submenu.addItem(.separator())
        for profile in manager.profiles {
            let item = ActionItem(profile.name) { [weak manager] in manager?.setProfile(profile.id, on: screen) }
            item.state = profile.id == fixed.id ? .on : .off
            item.image = profileImage(profile)
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        submenu.addItem(ActionItem(String(localized: "Gerenciar telas…", bundle: .ui)) { openSettings(.screens) })
        let title = isDesk ? String(localized: "Perfil desta mesa: \(fixed.name)", bundle: .ui)
            : String(localized: "Perfil desta tela: \(fixed.name)", bundle: .ui)
        let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        root.image = profileImage(fixed)
        root.submenu = submenu
        return root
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
