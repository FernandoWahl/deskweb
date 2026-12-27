import AppKit
import CoreLocation
import DeskWebCore
import EventKit
import SwiftUI

/// Estado de uma permissão do macOS na apresentação.
enum PermissionState: Equatable {
    case notAsked
    case asking
    case granted
    case denied
}

/// Apresentação da primeira abertura: o que o app faz, as permissões (todas opcionais) e a primeira cena.
/// Abre sozinha só numa instalação nova; depois, pelo menu da barra.
final class OnboardingController: NSObject, NSWindowDelegate {
    private let manager: WallpaperManager
    private let defaults: UserDefaults
    private var window: NSWindow?

    private enum Keys {
        static let done = "onboarding.done"
        static let started = "onboarding.started"
        /// Gravada pelo "O que há de novo" desde a primeira abertura: com ela, o app já estava instalado.
        static let whatsNewSeen = "whatsNew.lastSeenVersion"
    }

    init(manager: WallpaperManager, defaults: UserDefaults = .standard) {
        self.manager = manager
        self.defaults = defaults
    }

    /// Instalação nova: ainda sem a apresentação e sem nenhuma versão vista. Quem atualiza não vê.
    var isFirstRun: Bool {
        OnboardingPolicy.shouldShow(done: defaults.bool(forKey: Keys.done), started: defaults.bool(forKey: Keys.started), lastSeenVersion: defaults.string(forKey: Keys.whatsNewSeen))
    }

    /// Chamar antes do "O que há de novo", que grava a versão vista na primeira abertura.
    func showIfFirstRun() {
        guard isFirstRun else {
            defaults.set(true, forKey: Keys.done)
            return
        }
        defaults.set(true, forKey: Keys.started)
        show()
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = OnboardingModel(manager: manager) { [weak self] in self?.window?.close() }
        let host = NSHostingController(rootView: OnboardingView(model: model))
        host.sizingOptions = [] // tamanho fixo: com a barra de título transparente, a janela não cresce pela área segura
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = String(localized: "Bem-vindo ao DeskWeb", bundle: .ui)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setFrame(NSRect(origin: window.frame.origin, size: OnboardingView.size), display: false)
        // Na tela em uso (a do menu e do foco), não na primeira da lista.
        if let screen = NSScreen.main {
            let area = screen.visibleFrame, size = window.frame.size
            window.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2))
        } else {
            window.center()
        }
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        defaults.set(true, forKey: Keys.done) // fechar também conta: não volta a cada abertura
        window = nil
    }
}

// MARK: - Modelo

final class OnboardingModel: ObservableObject {
    enum Permission: String, CaseIterable, Identifiable {
        case calendars, reminders, location, mail, login
        var id: String { rawValue }
    }

    /// Passos na ordem em que aparecem.
    enum Step: Int, CaseIterable {
        case welcome, features, interaction, permissions, scene

        var next: Step? { Step(rawValue: rawValue + 1) }
        var previous: Step? { Step(rawValue: rawValue - 1) }
    }

    @Published var step = Step.welcome
    @Published private(set) var states: [Permission: PermissionState] = [:]
    /// Id de uma cena ou, com `themePrefix`, de um tema pronto.
    @Published var selectedWallpaper: String?
    @Published private(set) var installing = false
    @Published private(set) var message: String?

    let manager: WallpaperManager
    /// Restauração de backup no último passo.
    let backup: BackupController
    let themes: ThemesController
    static let themePrefix = "tema:"
    let permissions: [Permission]
    private let finish: () -> Void
    private var timer: Timer?
    private var asking: Set<Permission> = []

    init(manager: WallpaperManager, finish: @escaping () -> Void) {
        self.manager = manager
        self.finish = finish
        backup = BackupController(manager: manager)
        themes = ThemesController(store: manager.store, manager: manager)
        permissions = Permission.allCases.filter { $0 != .mail || MailAutomation.isInstalled }
        selectedWallpaper = manager.activeWallpaperID
        refresh()
    }

    deinit { timer?.invalidate() }

    var gallery: WallpaperGalleryService { manager.wallpaperGallery }

    /// Enquanto a janela está aberta, relê os estados: a resposta ao pedido do macOS chega por fora.
    func startWatching() {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        if gallery.entries.isEmpty { gallery.refresh() }
    }

    func stopWatching() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        var next: [Permission: PermissionState] = [:]
        for permission in permissions {
            let current = currentState(permission)
            // "Perguntando" vale até o macOS dar uma resposta.
            next[permission] = asking.contains(permission) && current == .notAsked ? .asking : current
            if current != .notAsked { asking.remove(permission) }
        }
        if next != states { states = next }
    }

    private func currentState(_ permission: Permission) -> PermissionState {
        switch permission {
        case .calendars: return Self.agendaState(.event)
        case .reminders: return Self.agendaState(.reminder)
        case .location:
            switch LocationAccess(CLLocationManager().authorizationStatus) {
            case .granted: return .granted
            case .denied: return .denied
            case .notAsked: return .notAsked
            }
        case .mail: return MailAutomation.access()
        case .login:
            if LoginItem.isEnabled { return .granted }
            return LoginItem.needsApproval ? .denied : .notAsked
        }
    }

    private static func agendaState(_ type: EKEntityType) -> PermissionState {
        switch AgendaMonitor.access(for: type) {
        case .granted: return .granted
        case .denied: return .denied
        case .pending, .off: return .notAsked
        }
    }

    /// Liga o ajuste que usa a permissão: o próprio app mostra o pedido do macOS, como nos Ajustes.
    func allow(_ permission: Permission) {
        asking.insert(permission)
        states[permission] = .asking
        switch permission {
        case .calendars, .reminders:
            manager.enableAgenda(calendar: permission == .calendars, reminders: permission == .reminders)
        case .location:
            manager.enableFollowLocation()
        case .mail:
            MailAutomation.request { [weak self] _ in self?.refresh() }
        case .login:
            do {
                try LoginItem.set(true)
            } catch {
                NSLog("DeskWeb: não ligou o item de início: \(error.localizedDescription)")
                asking.remove(permission)
            }
        }
        refresh()
    }

    func allowAll() {
        for permission in permissions where states[permission] == .notAsked { allow(permission) }
    }

    func openSettings(_ permission: Permission) {
        switch permission {
        case .calendars: AgendaMonitor.openPrivacySettings(for: .event)
        case .reminders: AgendaMonitor.openPrivacySettings(for: .reminder)
        case .location: WifiMonitor.openLocationSettings()
        case .mail: MailAutomation.openPrivacySettings()
        case .login: LoginItem.openSystemSettings()
        }
    }

    /// Último passo: instala a cena ou o tema escolhido (se preciso), usa e fecha.
    /// Depois de restaurar um backup, a cena é a que veio nele.
    func complete() {
        guard backup.phase != .done, let id = selectedWallpaper, id != manager.activeWallpaperID else {
            finish()
            return
        }
        if let theme = themes.builtIn.first(where: { Self.themePrefix + $0.id == id }) {
            use(theme)
            return
        }
        if manager.wallpaperLibrary.wallpaper(id: id) != nil {
            manager.selectWallpaper(id)
            finish()
            return
        }
        guard let entry = gallery.entries.first(where: { $0.id == id }) else {
            finish()
            return
        }
        installing = true
        message = nil
        gallery.install(entry) { [weak self] result in
            guard let self else { return }
            self.installing = false
            switch result {
            case .success(let url):
                self.manager.selectWallpaper(WallpaperLibrary.baseName(of: url))
                self.finish()
            case .failure(let error):
                self.message = String(localized: "Não foi possível baixar \(entry.name): \(GalleryService.describe(error))", bundle: .ui)
            }
        }
    }

    private func use(_ theme: ThemesController.Choice) {
        installing = true
        message = nil
        themes.use(theme, accepted: []) { [weak self] missing in
            guard let self else { return }
            self.installing = false
            guard !missing.isEmpty else { return self.finish() }
            // Já está em uso: o próximo clique só fecha.
            self.selectedWallpaper = self.manager.activeWallpaperID
            self.message = self.themes.notice?.text
        }
        if let error = themes.error {
            installing = false
            message = error
        }
    }
}

// MARK: - Visual

enum OnboardingPalette {
    static let window = Color(red: 0.086, green: 0.094, blue: 0.114)       // #16181D
    static let card = Color(red: 0.114, green: 0.125, blue: 0.149)         // #1D2026
    static let dot = Color(red: 0.227, green: 0.243, blue: 0.290)          // #3A3E4A
    static let accent = Color(red: 0.965, green: 0.702, blue: 0.369)       // #F6B35E
    static let text = Color(red: 0.949, green: 0.941, blue: 0.925)         // #F2F0EC
    static let secondary = Color(red: 0.725, green: 0.714, blue: 0.690)    // #B9B6B0
    static let tertiary = Color(red: 0.557, green: 0.545, blue: 0.525)     // #8E8B86
    static let ok = Color(red: 0.561, green: 0.820, blue: 0.620)           // #8FD19E
}

struct OnboardingView: View {
    static let size = NSSize(width: 880, height: 600)
    @ObservedObject var model: OnboardingModel
    @ObservedObject private var backup: BackupController
    @State private var password = ""

    init(model: OnboardingModel) {
        self.model = model
        backup = model.backup
    }

    var body: some View {
        HStack(spacing: 0) {
            OnboardingSky(step: model.step)
                .frame(width: model.step == .permissions ? 280 : 320)
                .animation(.easeInOut(duration: 0.35), value: model.step)
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    switch model.step {
                    case .welcome: welcome
                    case .features: features
                    case .interaction: interaction
                    case .permissions: permissions
                    case .scene:
                        if backup.phase == .idle { scene } else { OnboardingRestore(backup: backup, password: $password) }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                footer
            }
            .padding(.horizontal, model.step == .permissions ? 40 : 56)
            .padding(.top, 56)
            .padding(.bottom, 32)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(OnboardingPalette.window)
        .ignoresSafeArea() // o céu sobe por trás da barra de título transparente
        .foregroundStyle(OnboardingPalette.text)
        .preferredColorScheme(.dark)
        .tint(OnboardingPalette.accent)
        .onAppear { model.startWatching() }
        .onDisappear { model.stopWatching() }
    }

    // MARK: Passos

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
            Text("Bem-vindo ao DeskWeb")
                .font(.system(size: 34, weight: .bold))
                .padding(.top, 28)
            Text("Papéis de parede vivos e widgets direto na sua mesa. Em um minuto você deixa tudo do seu jeito.")
                .font(.system(size: 16))
                .foregroundStyle(OnboardingPalette.secondary)
                .lineSpacing(4)
                .frame(maxWidth: 400, alignment: .leading)
                .padding(.top, 14)
            Text("Nada é obrigatório: dá para pular qualquer passo e voltar a ele em Ajustes.")
                .font(.system(size: 13))
                .foregroundStyle(OnboardingPalette.tertiary)
                .frame(maxWidth: 400, alignment: .leading)
                .padding(.top, 18)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("O que ele faz").font(.system(size: 28, weight: .bold))
            Text("Tudo roda no seu Mac e fica atrás das janelas, sem atrapalhar.")
                .font(.system(size: 14))
                .foregroundStyle(OnboardingPalette.secondary)
                .padding(.top, 8)
            VStack(spacing: 8) {
                feature("sun.max", String(localized: "Papéis de parede vivos", bundle: .ui),
                        String(localized: "O céu segue a hora, o clima e a lua da sua cidade.", bundle: .ui))
                feature("square.grid.2x2", String(localized: "Widgets na mesa", bundle: .ui),
                        String(localized: "Clima, agenda, lembretes, o estado do Mac e avisos dos seus scripts.", bundle: .ui))
                feature("lock", String(localized: "Tela de bloqueio", bundle: .ui),
                        String(localized: "A mesma cena aparece quando o Mac está bloqueado.", bundle: .ui))
                feature("arrow.left.arrow.right", String(localized: "Perfis", bundle: .ui),
                        String(localized: "Trabalho, casa, reunião: a mesa muda sozinha pela rede ou pela agenda.", bundle: .ui))
            }
            .padding(.top, 18)
        }
    }

    private func feature(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(OnboardingPalette.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(.system(size: 15, weight: .semibold))
                Text(verbatim: text).font(.system(size: 13)).foregroundStyle(OnboardingPalette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(OnboardingPalette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private var interaction: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Modo interação").font(.system(size: 28, weight: .bold))
            Text("No dia a dia a mesa fica ao fundo e não recebe cliques. No modo interação ela vem para a frente e responde ao mouse e ao teclado.")
                .font(.system(size: 14))
                .foregroundStyle(OnboardingPalette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    ForEach(Shortcut.interactive.display.map(String.init), id: \.self) { KeyCap(symbol: $0) }
                }
                .accessibilityElement()
                .accessibilityLabel(Text("Control, Option, Command e I"))
                Text("Liga e desliga em qualquer app. Também está no menu da barra.")
                    .font(.system(size: 13))
                    .foregroundStyle(OnboardingPalette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 18)
            VStack(spacing: 8) {
                feature("hand.tap", String(localized: "Use os widgets", bundle: .ui),
                        String(localized: "Clique nos botões e nos links, direto na mesa.", bundle: .ui))
                feature("contextualmenu.and.cursorarrow", String(localized: "Menu da mesa", bundle: .ui),
                        String(localized: "O botão direito adiciona, configura e remove widgets.", bundle: .ui))
                feature("pin", String(localized: "Sempre ligado, se quiser", bundle: .ui),
                        String(localized: "Em Ajustes › Geral e Sobre. Os ícones do Finder saem da mesa.", bundle: .ui))
            }
            .padding(.top, 18)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Permissões").font(.system(size: 26, weight: .bold))
                Spacer()
                if model.permissions.contains(where: { model.states[$0] == .notAsked }) {
                    Button("Permitir todas") { model.allowAll() }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(OnboardingPalette.accent)
                }
            }
            Text("Todas são opcionais. O macOS só pergunta quando você clica em Permitir, e nada sai do seu Mac.")
                .font(.system(size: 14))
                .foregroundStyle(OnboardingPalette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            VStack(spacing: 6) {
                ForEach(model.permissions) { permissionRow($0) }
            }
            .padding(.top, 16)
            Text("Dá para mudar tudo depois em Ajustes do Sistema › Privacidade e Segurança.")
                .font(.system(size: 12.5))
                .foregroundStyle(OnboardingPalette.tertiary)
                .padding(.top, 12)
        }
    }

    private func permissionRow(_ permission: OnboardingModel.Permission) -> some View {
        let info = Self.info(permission)
        return HStack(spacing: 12) {
            Image(systemName: info.symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(OnboardingPalette.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: info.name).font(.system(size: 14, weight: .semibold))
                Text(verbatim: info.why).font(.system(size: 12.5)).foregroundStyle(OnboardingPalette.secondary)
            }
            Spacer(minLength: 8)
            switch model.states[permission] ?? .notAsked {
            case .granted:
                Label("Permitido", systemImage: "checkmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OnboardingPalette.ok)
            case .asking:
                ProgressView().controlSize(.small)
            case .denied:
                Button(permission == .login ? "Aprovar" : "Abrir Ajustes") { model.openSettings(permission) }
                    .buttonStyle(OnboardingOutlineButtonStyle(color: OnboardingPalette.secondary))
            case .notAsked:
                Button("Permitir") { model.allow(permission) }
                    .buttonStyle(OnboardingOutlineButtonStyle(color: OnboardingPalette.accent))
                    .accessibilityLabel(Text("Permitir \(info.name)"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 58)
        .background(OnboardingPalette.card, in: RoundedRectangle(cornerRadius: 12))
    }

    private static func info(_ permission: OnboardingModel.Permission) -> (symbol: String, name: String, why: String) {
        switch permission {
        case .calendars:
            return ("calendar", String(localized: "Calendários", bundle: .ui), String(localized: "Agenda na mesa e perfil de reunião.", bundle: .ui))
        case .reminders:
            return ("checklist", String(localized: "Lembretes", bundle: .ui), String(localized: "Seus lembretes por fazer na mesa.", bundle: .ui))
        case .location:
            return ("location", String(localized: "Localização", bundle: .ui), String(localized: "Céu e clima da sua cidade; perfil por Wi-Fi.", bundle: .ui))
        case .mail:
            return ("envelope", String(localized: "Mail", bundle: .ui), String(localized: "Para o widget de e-mail ler os não lidos.", bundle: .ui))
        case .login:
            return ("power", String(localized: "Abrir ao iniciar sessão", bundle: .ui), String(localized: "A mesa já pronta quando você liga o Mac.", bundle: .ui))
        }
    }

    private var scene: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Tudo pronto").font(.system(size: 30, weight: .bold))
            Text("O DeskWeb fica na barra de menus: por lá você troca de cena, arruma os widgets e abre os Ajustes.")
                .font(.system(size: 15))
                .foregroundStyle(OnboardingPalette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            OnboardingBackupOffer(backup: backup)
                .padding(.top, 16)
            HStack(alignment: .firstTextBaseline) {
                Text("Ou comece por um tema ou uma cena").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("Dá para trocar a qualquer hora").font(.system(size: 12)).foregroundStyle(OnboardingPalette.tertiary)
            }
            .padding(.top, 16)
            SceneGrid(model: model, gallery: model.gallery)
                .padding(.top, 10)
                .padding(.bottom, 14)
            if let message = model.message {
                Text(verbatim: message)
                    .font(.system(size: 12))
                    .foregroundStyle(OnboardingPalette.accent)
                    .padding(.top, 8)
            }
        }
    }

    // MARK: Rodapé

    private var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(OnboardingModel.Step.allCases, id: \.self) { step in
                    Capsule()
                        .fill(step == model.step ? OnboardingPalette.accent : OnboardingPalette.dot)
                        .frame(width: step == model.step ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Passo \(model.step.rawValue + 1) de \(OnboardingModel.Step.allCases.count)"))
            Spacer()
            if model.step == .welcome {
                Button("Pular apresentação") { model.step = .scene }
                    .buttonStyle(.plain)
                    .foregroundStyle(OnboardingPalette.secondary)
            } else if isRestoring && backup.phase == .done {
                Button("Rever permissões") { model.step = .permissions }
                    .buttonStyle(.plain)
                    .foregroundStyle(OnboardingPalette.secondary)
            } else {
                Button("Voltar", action: goBack)
                    .buttonStyle(.plain)
                    .foregroundStyle(OnboardingPalette.secondary)
                    .disabled(isBusy)
            }
            Button(action: goForward) {
                HStack(spacing: 8) {
                    if isBusy { ProgressView().controlSize(.small) }
                    Text(primaryTitle)
                }
            }
            .buttonStyle(FilledButtonStyle())
            .keyboardShortcut(.defaultAction)
            .disabled(isBusy || !canContinue)
        }
        .font(.system(size: 14))
        .animation(.easeInOut(duration: 0.2), value: model.step)
    }

    private var isRestoring: Bool { model.step == .scene && backup.phase != .idle }
    private var isBusy: Bool { model.installing || (isRestoring && backup.phase == .working) }

    private var canContinue: Bool {
        guard isRestoring else { return true }
        switch backup.phase {
        case .password: return !password.isEmpty
        case .choose: return !backup.selection.isEmpty
        default: return true
        }
    }

    private func goBack() {
        if isRestoring {
            password = ""
            backup.reset()
        } else {
            model.step = model.step.previous ?? .welcome
        }
    }

    private func goForward() {
        if let next = model.step.next {
            model.step = next
            return
        }
        switch backup.phase {
        case .password:
            backup.unlock(password)
            password = ""
        case .choose(let content): backup.restore(content)
        case .failed:
            backup.reset()
            backup.chooseFile()
        case .working: break
        case .idle, .done: model.complete()
        }
    }

    private var primaryTitle: LocalizedStringKey {
        if isRestoring {
            switch backup.phase {
            case .password: return "Abrir backup"
            case .choose: return "Restaurar"
            case .failed: return "Escolher outro…"
            case .working: return "Aguarde…"
            case .idle, .done: break
            }
        }
        switch model.step {
        case .welcome: return "Começar"
        case .scene: return "Usar o DeskWeb"
        default: return "Continuar"
        }
    }
}

/// Grade com as cenas da galeria (as prévias vêm do repositório).
private struct SceneGrid: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject var gallery: WallpaperGalleryService

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        if gallery.entries.isEmpty {
            HStack(spacing: 8) {
                if gallery.loading { ProgressView().controlSize(.small) }
                Text(gallery.loading ? "Carregando as cenas…" : "Sem conexão agora: escolha a cena depois, em Ajustes › Papéis de parede.")
                    .font(.system(size: 13))
                    .foregroundStyle(OnboardingPalette.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 8) {
                    // Temas escondidos até serem refeitos (SettingsPane.hidden).
                    // ForEach(model.themes.builtIn) { choice in
                    //     tile(OnboardingModel.themePrefix + choice.id, name: String(localized: "Tema \(choice.theme.name)", bundle: .ui)) {
                    //         ThemePreview(theme: choice.theme, url: model.themes.previewURL(choice.theme))
                    //     }
                    // }
                    ForEach(gallery.entries, id: \.id) { entry in
                        tile(entry.id, name: entry.name) { WallpaperPreviewImage(url: gallery.previewURL(entry), icon: entry.icon) }
                    }
                }
            }
            .frame(maxHeight: 300)
        }
    }

    private func tile(_ id: String, name: String, @ViewBuilder preview: () -> some View) -> some View {
        let selected = model.selectedWallpaper == id
        return Button { model.selectedWallpaper = id } label: {
            VStack(alignment: .leading, spacing: 6) {
                preview()
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                Text(verbatim: name)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 2)
            }
            .padding(4)
            .padding(.bottom, 2)
            .background(OnboardingPalette.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? OnboardingPalette.accent : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Tecla desenhada, para mostrar um atalho.
private struct KeyCap: View {
    let symbol: String

    var body: some View {
        Text(verbatim: symbol)
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .frame(width: 36, height: 36)
            .background(OnboardingPalette.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(OnboardingPalette.dot, lineWidth: 1))
    }
}

private struct FilledButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(OnboardingPalette.window)
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .background(OnboardingPalette.accent.opacity(configuration.isPressed || !isEnabled ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct OnboardingOutlineButtonStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}

/// O painel da esquerda: a mesma colina com a casa, do amanhecer (primeiro passo) à noite (último).
private struct OnboardingSky: View {
    let step: OnboardingModel.Step

    private struct Look {
        let sky: [Color]
        let body: Color
        let bodyX: CGFloat
        let bodyY: CGFloat
        let radius: CGFloat
        let back: Color
        let front: Color
        let stars: Bool
        let moon: Bool
    }

    private static func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    private var isDaytime: Bool { step == .features || step == .interaction }

    private var look: Look {
        switch step {
        case .welcome: return Look(sky: [0x262A66, 0x7A3D78, 0xE0705A, 0xFFD27A].map(Self.hex), body: Self.hex(0xFFE3A3),
                            bodyX: 0.62, bodyY: 0.71, radius: 46, back: Self.hex(0x4A2A52), front: Self.hex(0x2A1830), stars: true, moon: false)
        case .features: return Look(sky: [0x3B78C9, 0x8EC1EE, 0xD6ECFA].map(Self.hex), body: Self.hex(0xFFF1C4),
                            bodyX: 0.74, bodyY: 0.2, radius: 34, back: Self.hex(0x6FAE5F), front: Self.hex(0x4E8C46), stars: false, moon: false)
        case .interaction: return Look(sky: [0x4A74B8, 0xA9BFDC, 0xF7DDA8].map(Self.hex), body: Self.hex(0xFFE9B0),
                                       bodyX: 0.6, bodyY: 0.45, radius: 36, back: Self.hex(0x7E9A55), front: Self.hex(0x55753F), stars: false, moon: false)
        case .permissions: return Look(sky: [0x3A3E7A, 0xC9636A, 0xF6B35E, 0xFFD27A].map(Self.hex), body: Self.hex(0xFFE7AE),
                            bodyX: 0.34, bodyY: 0.76, radius: 40, back: Self.hex(0x5A2F55), front: Self.hex(0x2A1830), stars: false, moon: false)
        case .scene: return Look(sky: [0x0B0C10, 0x1B1E44, 0x262A66].map(Self.hex), body: Self.hex(0xEDEBDF),
                             bodyX: 0.74, bodyY: 0.21, radius: 26, back: Self.hex(0x15173A), front: Self.hex(0x0E0F22), stars: true, moon: true)
        }
    }

    var body: some View {
        let look = self.look
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                LinearGradient(colors: look.sky, startPoint: .top, endPoint: .bottom)
                if look.stars {
                    Canvas { context, size in
                        for (x, y, r) in Self.stars {
                            context.fill(Path(ellipseIn: CGRect(x: x * size.width, y: y * size.height, width: r, height: r)), with: .color(.white.opacity(0.75)))
                        }
                    }
                }
                Circle().fill(look.body)
                    .frame(width: look.radius * 2, height: look.radius * 2)
                    .position(x: look.bodyX * w, y: look.bodyY * h)
                if look.moon {
                    Circle().fill(look.sky[1])
                        .frame(width: look.radius * 1.85, height: look.radius * 1.85)
                        .position(x: look.bodyX * w + 12, y: look.bodyY * h - 8)
                }
                Hill(top: 0.745, mid: 0.69, end: 0.727).fill(look.back)
                Hill(top: 0.833, mid: 0.78, end: 0.85).fill(look.front)
                House(window: isDaytime ? Self.hex(0x3B78C9) : Self.hex(0xFFD27A),
                      wall: isDaytime ? Self.hex(0xF2E6D0) : look.front,
                      roof: isDaytime ? Self.hex(0xB5543E) : look.front)
                    .frame(width: 34, height: 30)
                    .position(x: 0.26 * w, y: 0.79 * h)
            }
            .animation(.easeInOut(duration: 0.6), value: step)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private static let stars: [(CGFloat, CGFloat, CGFloat)] = [
        (0.12, 0.10, 2.6), (0.30, 0.21, 2), (0.47, 0.08, 3), (0.22, 0.37, 2.2), (0.56, 0.32, 2.4),
        (0.90, 0.39, 2), (0.38, 0.51, 2.6), (0.81, 0.53, 2.2), (0.09, 0.58, 2), (0.63, 0.44, 1.8),
    ]
}

private struct Hill: Shape {
    let top: CGFloat, mid: CGFloat, end: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        path.move(to: CGPoint(x: 0, y: top * h))
        path.addCurve(to: CGPoint(x: 0.56 * w, y: top * h + 0.005 * h),
                      control1: CGPoint(x: 0.19 * w, y: mid * h), control2: CGPoint(x: 0.38 * w, y: mid * h + 0.02 * h))
        path.addCurve(to: CGPoint(x: w, y: end * h),
                      control1: CGPoint(x: 0.75 * w, y: top * h + 0.03 * h), control2: CGPoint(x: 0.88 * w, y: top * h + 0.04 * h))
        path.addLine(to: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: 0, y: h))
        path.closeSubpath()
        return path
    }
}

private struct House: View {
    let window: Color, wall: Color, roof: Color

    var body: some View {
        VStack(spacing: 0) {
            Triangle().fill(roof).frame(width: 34, height: 13)
            ZStack {
                Rectangle().fill(wall)
                Rectangle().fill(window).frame(width: 6, height: 6).offset(x: -3, y: -1)
            }
            .frame(width: 26, height: 17)
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
