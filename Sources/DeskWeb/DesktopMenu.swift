import AppKit
import DeskWebCore

/// Menu do botão direito na mesa (modo interação): o que fazer com o widget clicado, se houver,
/// e com a mesa (widgets, papel de parede, perfil, animação, recarregar, Ajustes).
struct DesktopMenu {
    let manager: WallpaperManager
    let screen: String
    /// Ponto da página, em pontos a partir do canto superior esquerdo.
    let point: CGPoint

    func items() -> [NSMenuItem] {
        let layout = manager.layout(for: screen)
        let hit = layout.flatMap { $0.grid.item(atX: point.x, y: point.y, among: $0.items) }
        var items: [NSMenuItem] = []
        if let layout, let hit, let kind = DeskShortcut.kind(of: hit.widget) {
            items += shortcutItems(hit, kind: kind, grid: layout.grid, among: layout.items)
            items.append(.separator())
        } else if let layout, let hit {
            items += widgetItems(hit, grid: layout.grid, among: layout.items)
            items.append(.separator())
        }
        items += deskItems(layout: layout, onWidget: hit != nil)
        return items
    }

    // MARK: - Widget clicado

    private func widgetItems(_ item: WidgetPlacement, grid: WidgetGrid, among others: [WidgetPlacement]) -> [NSMenuItem] {
        let manager = self.manager, screen = self.screen
        let file = manager.library.widget(id: item.widget)
        var items: [NSMenuItem] = [Self.header(file?.title ?? item.widget)]

        if file?.compiled?.manifest.options.isEmpty == false {
            items.append(ActionItem(String(localized: "Opções…", bundle: .ui)) {
                manager.widgetOptions.show(instance: item.id, screen: screen)
            })
        }
        if let spec = manager.widgetSpecs()[item.widget] {
            let sizes = grid.sizes(for: item, min: spec.minSize, max: spec.maxSize, among: others)
            if sizes.count > 1 {
                let submenu = NSMenu()
                for size in sizes {
                    let entry = ActionItem(String(localized: "\(size.w) × \(size.h) quadros", bundle: .ui)) {
                        manager.resizeWidget(item.id, to: size, on: screen)
                    }
                    entry.state = size.w == item.w && size.h == item.h ? .on : .off
                    submenu.addItem(entry)
                }
                items.append(Self.submenu(String(localized: "Tamanho", bundle: .ui), submenu))
            }
        }
        items.append(ActionItem(String(localized: "Duplicar", bundle: .ui)) {
            if !manager.duplicateWidget(item.id, on: screen) { NSSound.beep() } // sem espaço livre
        })
        items += moveItems(item)
        if let file {
            items.append(ActionItem(String(localized: "Mostrar o arquivo no Finder", bundle: .ui)) {
                NSWorkspace.shared.activateFileViewerSelecting([file.file])
            })
        }
        items.append(ActionItem(String(localized: "Remover da mesa", bundle: .ui)) {
            manager.removeWidget(item.id, from: screen)
        })
        return items
    }

    /// "Mover para ›" com as outras telas; nada quando só há uma.
    private func moveItems(_ item: WidgetPlacement) -> [NSMenuItem] {
        let manager = self.manager, screen = self.screen
        let targets = manager.moveTargets(for: item.id, on: screen)
        guard !targets.isEmpty else { return [] }
        let submenu = NSMenu()
        for target in targets {
            submenu.addItem(target.hasRoom
                ? ActionItem(target.title) { if !manager.moveWidget(item.id, from: screen, to: target.id) { NSSound.beep() } }
                : Self.header(String(localized: "\(target.title) (sem espaço)", bundle: .ui)))
        }
        return [Self.submenu(String(localized: "Mover para", bundle: .ui), submenu)]
    }

    // MARK: - Atalho clicado

    private func shortcutItems(_ item: WidgetPlacement, kind: DeskShortcut.Kind, grid: WidgetGrid, among others: [WidgetPlacement]) -> [NSMenuItem] {
        let manager = self.manager, screen = self.screen
        guard let path = DeskShortcut.path(of: item) else { return [] }
        let url = URL(fileURLWithPath: path)
        let exists = FileManager.default.fileExists(atPath: path)
        var items: [NSMenuItem] = [Self.header(DeskShortcut.name(path: path))]
        if exists {
            items.append(ActionItem(String(localized: "Abrir", bundle: .ui)) { manager.openShortcut(item.id, on: screen) })
            if kind == .folder {
                items.append(ActionItem(String(localized: "Abrir no Terminal", bundle: .ui)) { Self.openInTerminal(url) })
                if let contents = Self.contentsMenu(of: url) {
                    items.append(Self.submenu(String(localized: "Conteúdo", bundle: .ui), contents))
                }
            }
            items.append(ActionItem(String(localized: "Mostrar no Finder", bundle: .ui)) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            })
        } else {
            let missing = Self.header(String(localized: "Não está mais em \(url.deletingLastPathComponent().path)", bundle: .ui))
            items.append(missing)
        }
        let sizes = grid.sizes(for: item, min: DeskShortcut.spec.minSize, max: DeskShortcut.spec.maxSize, among: others)
        if sizes.count > 1 {
            let submenu = NSMenu()
            for size in sizes {
                let entry = ActionItem(String(localized: "\(size.w) × \(size.h) quadros", bundle: .ui)) {
                    manager.resizeWidget(item.id, to: size, on: screen)
                }
                entry.state = size.w == item.w && size.h == item.h ? .on : .off
                submenu.addItem(entry)
            }
            items.append(Self.submenu(String(localized: "Tamanho", bundle: .ui), submenu))
        }
        items += moveItems(item)
        items.append(ActionItem(String(localized: "Remover da mesa", bundle: .ui)) { manager.removeWidget(item.id, from: screen) })
        return items
    }

    /// Itens da pasta (sem os ocultos), como a pilha do Dock: um clique abre. Até 60; pasta vazia ou sem acesso: nil.
    private static func contentsMenu(of folder: URL) -> NSMenu? {
        let keys: [URLResourceKey] = [.localizedNameKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                      options: [.skipsHiddenFiles]), !urls.isEmpty else { return nil }
        let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let menu = NSMenu()
        for url in sorted.prefix(60) {
            let item = ActionItem(DeskShortcut.name(path: url.path)) { NSWorkspace.shared.open(url) }
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
            menu.addItem(item)
        }
        if sorted.count > 60 {
            menu.addItem(.separator())
            menu.addItem(ActionItem(String(localized: "Mais \(sorted.count - 60) no Finder…", bundle: .ui)) { NSWorkspace.shared.open(folder) })
        }
        return menu
    }

    private static func openInTerminal(_ folder: URL) {
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.open([folder], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - Mesa

    private func deskItems(layout: (grid: WidgetGrid, items: [WidgetPlacement])?, onWidget: Bool) -> [NSMenuItem] {
        let manager = self.manager, screen = self.screen
        var items: [NSMenuItem] = []

        if let layout {
            let cell = onWidget ? nil : layout.grid.cell(atX: point.x, y: point.y)
            let free = cell.map { spot in
                layout.grid.fits(WidgetPlacement(id: "probe", widget: "", x: spot.x, y: spot.y, w: 1, h: 1), among: layout.items)
            } ?? false
            let title = free ? String(localized: "Adicionar widget aqui…", bundle: .ui) : String(localized: "Adicionar widget…", bundle: .ui)
            items.append(ActionItem(title) {
                manager.showWidgetPicker(screen: screen, spot: free ? cell : nil)
            })
            let spot = free ? cell : nil
            items.append(ActionItem(String(localized: "Adicionar app…", bundle: .ui)) {
                manager.chooseShortcut(apps: true, on: screen, at: spot)
            })
            items.append(ActionItem(String(localized: "Adicionar pasta…", bundle: .ui)) {
                manager.chooseShortcut(apps: false, on: screen, at: spot)
            })
            if manager.library.widget(id: "nota") != nil {
                items.append(ActionItem(String(localized: "Nota rápida", bundle: .ui)) {
                    manager.addWidgetHere("nota", on: screen, at: spot)
                })
            }
            let edit = ActionItem(String(localized: "Editar widgets", bundle: .ui)) { manager.toggleEditingWidgets() }
            edit.state = manager.isEditingWidgets ? .on : .off
            items.append(edit)
            if let wallpapers = wallpaperItem() { items.append(wallpapers) }
        }
        if let profile = StatusMenuController.profileItem(manager: manager, screen: screen, openSettings: { manager.openSettings?($0) }) {
            items.append(profile)
        }
        items.append(.separator())

        let energy = manager.energy
        if manager.isPaused(screen: screen) || energy.reason != nil {
            items.append(ActionItem(String(localized: "Retomar animação", bundle: .ui)) { energy.resumeNow() })
        } else {
            items.append(ActionItem(String(localized: "Pausar animação", bundle: .ui)) { energy.pauseNow() })
        }
        items.append(ActionItem(String(localized: "Recarregar esta tela", bundle: .ui)) { manager.reload(id: screen) })
        if manager.wallpapers.count > 1 {
            items.append(ActionItem(String(localized: "Recarregar todas as telas", bundle: .ui)) { manager.reloadAll() })
        }
        items.append(.separator())

        items.append(ActionItem(String(localized: "Copiar imagem da mesa", bundle: .ui)) { manager.copySnapshot(of: screen) })
        if manager.lockScreen.settings.enabled {
            items.append(ActionItem(String(localized: "Atualizar a foto da tela de bloqueio", bundle: .ui)) { manager.lockScreen.refreshNow() })
        }
        if let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first {
            items.append(ActionItem(String(localized: "Abrir a pasta Mesa", bundle: .ui)) { NSWorkspace.shared.open(desktop) })
        }
        items.append(.separator())

        items.append(ActionItem(String(localized: "Ajustes dos widgets…", bundle: .ui)) { manager.openSettings?(.widgets) })
        items.append(ActionItem(String(localized: "Ajustes…", bundle: .ui)) { manager.openSettings?(nil) })
        if !manager.isInteractionPinned {
            items.append(ActionItem(String(localized: "Sair do modo interação", bundle: .ui)) { manager.setInteractive(false) })
        }
        return items
    }

    /// "Papel de parede" com os papéis de parede instalados (✓ no ativo) e a Galeria.
    private func wallpaperItem() -> NSMenuItem? {
        let manager = self.manager
        let installed = manager.wallpaperLibrary.wallpapers
            .filter { $0.compiled != nil }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let submenu = NSMenu()
        for wallpaper in installed {
            let item = ActionItem(wallpaper.title) { manager.selectWallpaper(wallpaper.id, on: screen) }
            item.state = wallpaper.id == manager.activeWallpaperID(on: screen) ? .on : .off
            submenu.addItem(item)
        }
        if !installed.isEmpty { submenu.addItem(.separator()) }
        submenu.addItem(ActionItem(String(localized: "Galeria de papéis de parede…", bundle: .ui)) { manager.openSettings?(.wallpapers) })
        return Self.submenu(String(localized: "Papel de parede", bundle: .ui), submenu)
    }

    // MARK: - Itens

    private static func header(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private static func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}
