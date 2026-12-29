import DeskWebCore
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case wallpapers, themes, lockScreen, wallpaperGuide, widgets, gallery, widgetGuide, accounts, screens, metrics, params, agents, mcp, profiles, backup, energy, language, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screens: return String(localized: "Telas", bundle: .ui)
        case .wallpapers: return String(localized: "Papéis de parede", bundle: .ui)
        case .themes: return String(localized: "Temas", bundle: .ui)
        case .lockScreen: return String(localized: "Tela de bloqueio", bundle: .ui)
        case .wallpaperGuide: return String(localized: "Guia de papéis de parede", bundle: .ui)
        case .widgets: return String(localized: "Widgets", bundle: .ui)
        case .gallery: return String(localized: "Galeria de widgets", bundle: .ui)
        case .widgetGuide: return String(localized: "Guia de widgets", bundle: .ui)
        case .metrics: return String(localized: "Monitoramento", bundle: .ui)
        case .params: return String(localized: "Parâmetros", bundle: .ui)
        case .agents: return String(localized: "Agentes", bundle: .ui)
        case .mcp: return "MCP"
        case .accounts: return String(localized: "Contas", bundle: .ui)
        case .profiles: return String(localized: "Perfis", bundle: .ui)
        case .backup: return String(localized: "Backup", bundle: .ui)
        case .energy: return String(localized: "Energia", bundle: .ui)
        case .language: return String(localized: "Idioma e formatos", bundle: .ui)
        case .about: return String(localized: "Geral e Sobre", bundle: .ui)
        }
    }

    var symbol: String {
        switch self {
        case .screens: return "display.2"
        case .wallpapers: return "photo.on.rectangle.angled"
        case .themes: return "paintpalette"
        case .lockScreen: return "lock.display"
        case .wallpaperGuide: return "book.closed"
        case .widgets: return "square.grid.2x2"
        case .gallery: return "square.grid.3x2"
        case .widgetGuide: return "book"
        case .metrics: return "gauge.with.dots.needle.33percent"
        case .params: return "curlybraces"
        case .agents: return "sparkles"
        case .mcp: return "point.3.connected.trianglepath.dotted"
        case .accounts: return "person.badge.key"
        case .profiles: return "person.crop.rectangle.stack"
        case .backup: return "archivebox"
        case .energy: return "leaf"
        case .language: return "globe"
        case .about: return "info.circle"
        }
    }

    /// Grupos do menu lateral. Monitoramento escolhe os dados do Mac usados pela página padrão (Painel do Mac),
    /// pelos widgets e pelas páginas por URL. Os dois guias e Parâmetros (a referência desses dados) são leitura:
    /// ficam juntos em Documentação, no fim.
    enum Group: CaseIterable {
        case page, screens, data, agents, integrations, docs

        var title: String? {
            switch self {
            case .page: return nil
            case .screens: return String(localized: "Telas e perfis", bundle: .ui)
            case .data: return String(localized: "Dados do Mac", bundle: .ui)
            case .agents: return String(localized: "Agentes de IA", bundle: .ui)
            case .integrations: return String(localized: "Integrações", bundle: .ui)
            case .docs: return String(localized: "Documentação", bundle: .ui)
            }
        }

        var panes: [SettingsPane] {
            switch self {
            // Com os temas de volta: [.wallpapers, .themes, .lockScreen, .widgets, .gallery]
            case .page: return [.wallpapers, .lockScreen, .widgets, .gallery]
            case .screens: return [.screens, .profiles]
            case .data: return [.metrics]
            case .agents: return [.agents, .mcp]
            case .integrations: return [.accounts]
            case .docs: return [.wallpaperGuide, .widgetGuide, .params]
            }
        }
    }

    /// Seções no rodapé do menu (fora dos grupos).
    static let footer: [SettingsPane] = [.backup, .energy, .language, .about]

    /// Fora do menu de propósito: os temas serão refeitos. A tela ainda abre com um arquivo `.deskwebtheme`.
    static let hidden: [SettingsPane] = [.themes]

    /// Toda seção precisa estar num grupo ou no rodapé; senão some do menu (aconteceu com Contas na 0.17.0).
    static var unlisted: [SettingsPane] {
        let listed = Set(Group.allCases.flatMap(\.panes) + footer + hidden)
        return allCases.filter { !listed.contains($0) }
    }

    /// Seções com algo para salvar mostram a barra Reverter/Salvar.
    /// Seções que mostram e gravam um perfil (com o aviso de qual).
    var perProfile: Bool { self == .wallpapers || self == .widgets || self == .screens }

    var editable: Bool {
        self == .screens || self == .wallpapers || self == .lockScreen || self == .metrics || self == .energy || self == .language
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            List(selection: $model.pane) {
                ForEach(SettingsPane.Group.allCases, id: \.self) { group in
                    Section {
                        ForEach(group.panes) { item in
                            Label(item.title, systemImage: item.symbol).tag(item)
                        }
                    } header: {
                        if let title = group.title { Text(title) }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                VStack(alignment: .leading, spacing: 10) {
                    AppBadge()
                    ActiveProfileMenu(model: model)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            // Perfis, Backup, Energia, Idioma e formatos e Sobre valem para o app todo: ficam fora dos grupos, no pé da barra lateral.
            .safeAreaInset(edge: .bottom) { FooterButtons(selection: $model.pane) }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            let current = model.pane ?? .wallpapers
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                ScrollView {
                    Color.clear.frame(height: 0).id(ScrollToTopAction.anchor)
                    if current.perProfile {
                        ProfileBanner(model: model).padding([.horizontal, .top], 24).padding(.bottom, -8)
                    }
                    Group {
                        switch current {
                        case .screens: ScreensPane(model: model)
                        case .wallpapers: WallpapersPane(model: model, gallery: model.wallpaperGallery)
                        case .themes: ThemesPane(themes: model.themes)
                        case .lockScreen: LockScreenPane(model: model, lockScreen: model.lockScreen)
                        case .wallpaperGuide: WallpaperGuidePane(model: model)
                        case .widgets: WidgetsPane(model: model)
                        case .gallery: GalleryPane(model: model, gallery: model.gallery)
                        case .widgetGuide: WidgetGuidePane(model: model)
                        case .metrics: MetricsPane(model: model, monitor: model.monitor, agenda: model.agenda, nowPlaying: model.nowPlaying)
                        case .params: ParamsPane(enabledGroups: model.metrics.groups)
                        case .agents: AgentsPane(agents: model.agents)
                        case .mcp: MCPPane(agents: model.agents)
                        case .accounts: AccountsPane(model: model)
                        case .profiles: ProfilesPane(model: model)
                        case .backup: BackupPane(backup: model.backup)
                        case .energy: EnergyPane(model: model, energy: model.energy)
                        case .language: LanguagePane(model: model)
                        case .about: AboutPane(updates: model.updates, model: model, lab: model.lab)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
                }
                .environment(\.scrollToTop, ScrollToTopAction { proxy.scrollTo(ScrollToTopAction.anchor, anchor: .top) })
                }
                if current.editable {
                    Divider()
                    SaveBar(model: model)
                }
            }
        }
        .frame(minWidth: 820, minHeight: 560)
    }
}

// MARK: - Peças comuns

/// Rola o painel de Ajustes para o topo (ao abrir ou fechar o detalhe de uma galeria).
struct ScrollToTopAction {
    static let anchor = "settings-top"
    var action: () -> Void = {}
    func callAsFunction() { action() }
}

private struct ScrollToTopKey: EnvironmentKey {
    static let defaultValue = ScrollToTopAction()
}

extension EnvironmentValues {
    var scrollToTop: ScrollToTopAction {
        get { self[ScrollToTopKey.self] }
        set { self[ScrollToTopKey.self] = newValue }
    }
}

private struct FooterButtons: View {
    @Binding var selection: SettingsPane?

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            VStack(spacing: 2) {
                ForEach(SettingsPane.footer) { pane in
                    let selected = selection == pane
                    Button { selection = pane } label: {
                        Label(pane.title, systemImage: pane.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.accentColor : Color.clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
    }
}

private struct AppBadge: View {
    var body: some View {
        HStack(spacing: 10) {
            AppIcon(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text("DeskWeb").font(.headline)
                Text("Versão \(AppInfo.version)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

struct AppIcon: View {
    let size: CGFloat

    var body: some View {
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") != nil {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: size, height: size)
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            .fill(Color.accentColor.gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "macwindow.on.rectangle")
                    .font(.system(size: size * 0.5, weight: .medium))
                    .foregroundStyle(.white)
            )
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    }

    static var bundleID: String {
        Bundle.main.bundleIdentifier ?? "me.fwahl.deskweb"
    }
}

struct SectionTitle: View {
    let text: Text

    init(text: LocalizedStringKey) { self.text = Text(text) }
    init(verbatim: String) { self.text = Text(verbatim: verbatim) }

    var body: some View {
        text
            .textCase(.uppercase)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .tracking(0.6)
    }
}

/// Cartão com fundo e borda sutis, no estilo dos Ajustes do Sistema.
struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }
}

struct URLField: View {
    @Binding var text: String
    let prompt: LocalizedStringKey
    let error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            TextField("URL", text: $text, prompt: Text(prompt))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }
}

private struct SaveBar: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        HStack {
            Text(model.status ?? String(localized: "Nada é gravado até salvar.", bundle: .ui)).foregroundStyle(.secondary)
            Spacer()
            Button("Reverter") { model.reload() }
                .disabled(!model.hasChanges)
            Button("Salvar") { model.save() }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.hasChanges)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

// MARK: - Telas
