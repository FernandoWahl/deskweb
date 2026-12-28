import AppKit
import Carbon.HIToolbox
import DeskWebCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ScreenStore()
    private lazy var manager = WallpaperManager(store: store)
    private let updates = UpdateChecker()
    private let whatsNew = WhatsNewController()
    private lazy var onboarding = OnboardingController(manager: manager)
    private lazy var settings = SettingsWindowController(model: SettingsModel(store: store, manager: manager, updates: updates))
    private var statusMenu: StatusMenuController?
    private var hotKeys: [GlobalHotKey] = []
    /// Backup aberto pelo Finder antes de o app terminar de iniciar.
    private var pendingFile: URL?
    private var isReady = false
    private var undoTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        assert(SettingsPane.unlisted.isEmpty, "Seção fora do menu dos Ajustes: \(SettingsPane.unlisted)")
        AppLanguagePreference.activate(store.pageSettings.formats) // antes de qualquer texto na tela
        NSApp.mainMenu = EditMenu.make()
        BackgroundCursor.enable() // mãozinha nos widgets também com o DeskWeb atrás do app em uso
        NotificationCenter.default.addObserver(forName: AppLocalization.didChange, object: nil, queue: .main) { _ in
            NSApp.mainMenu = EditMenu.make() // o menu Editar (Copiar, Colar) também troca de idioma
        }
        manager.applySystemSettings() // antes das telas: as páginas já carregam com as métricas na URL
        manager.migrateRetiredWidgets() // antes das telas: elas já abrem com os arquivos novos
        manager.syncScreens()
        manager.openSettings = { [weak self] pane in self?.settings.show(pane: pane) }
        statusMenu = StatusMenuController(manager: manager, updates: updates, whatsNew: { [weak self] in self?.whatsNew.show() }, tour: { [weak self] in self?.onboarding.show() }) { [weak self] pane in
            self?.settings.show(pane: pane)
        }
        updates.start()
        onboarding.showIfFirstRun() // antes do "O que há de novo", que grava a versão vista
        whatsNew.showIfUpdated()
        BackupController.purgeUndo() // cópia do "Desfazer" com mais de 7 dias
        undoTimer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in BackupController.purgeUndo() }
        manager.autoBackup.start()
        manager.gallery.start()
        manager.agents.start()
        manager.ntfy.reload()
        manager.lab.startIfWanted()
        MoveToApplications.offerIfNeeded()

        registerShortcuts()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // --settings abre os ajustes; --settings=page|params|about escolhe a seção
        if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--settings") }) {
            settings.show(pane: arg.split(separator: "=").last.flatMap { SettingsPane(rawValue: String($0)) })
        }
        isReady = true
        if let pendingFile { openFile(pendingFile) }
    }

    /// Dois cliques em um `.deskwebbackup` ou `.deskwebtheme` no Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        let known = [BackupFile.fileExtension, Theme.fileExtension]
        guard let url = urls.first(where: { known.contains($0.pathExtension.lowercased()) }) else { return }
        openFile(url)
    }

    private func openFile(_ url: URL) {
        guard isReady else {
            pendingFile = url
            return
        }
        pendingFile = nil
        if url.pathExtension.lowercased() == Theme.fileExtension {
            settings.show(pane: .themes)
            settings.model.themes.open(url)
            return
        }
        settings.show(pane: .backup)
        settings.model.backup.open(url)
    }

    private func registerShortcuts() {
        for shortcut in Shortcut.allCases {
            let hotKey = GlobalHotKey(keyCode: shortcut.keyCode, modifiers: Shortcut.carbonModifiers) { [weak self] in
                self?.perform(shortcut)
            }
            if let hotKey {
                hotKeys.append(hotKey)
            } else {
                NSLog("DeskWeb: não foi possível registrar \(shortcut.display) (outro app pode estar usando)")
            }
        }
    }

    private func perform(_ shortcut: Shortcut) {
        switch shortcut {
        case .interactive: manager.toggleInteractive()
        case .settings: settings.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        manager.lab.shutdown()
    }

    @objc private func screensChanged() {
        manager.syncScreens()
    }
}

/// App sem Dock não mostra menu, mas precisa dele para ⌘C/⌘V/⌘A/⌘Z nos campos de texto.
enum EditMenu {
    static func make() -> NSMenu {
        let main = NSMenu()
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Editar")
        edit.addItem(withTitle: "Desfazer", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Refazer", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Recortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Colar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Selecionar tudo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let close = edit.addItem(withTitle: "Fechar janela", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        close.keyEquivalentModifierMask = [.command]
        editItem.submenu = edit
        main.addItem(editItem)
        return main
    }
}
