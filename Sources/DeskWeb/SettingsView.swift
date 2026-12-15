import DeskWebCore
import EventKit
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case wallpapers, lockScreen, wallpaperGuide, widgets, gallery, widgetGuide, accounts, screens, metrics, params, agents, profiles, energy, language, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screens: return String(localized: "Telas e URLs", bundle: .ui)
        case .wallpapers: return String(localized: "Papéis de parede", bundle: .ui)
        case .lockScreen: return String(localized: "Tela de bloqueio", bundle: .ui)
        case .wallpaperGuide: return String(localized: "Guia de papéis de parede", bundle: .ui)
        case .widgets: return String(localized: "Widgets", bundle: .ui)
        case .gallery: return String(localized: "Galeria de widgets", bundle: .ui)
        case .widgetGuide: return String(localized: "Guia de widgets", bundle: .ui)
        case .metrics: return String(localized: "Monitoramento", bundle: .ui)
        case .params: return String(localized: "Parâmetros", bundle: .ui)
        case .agents: return String(localized: "Agentes de IA", bundle: .ui)
        case .accounts: return String(localized: "Contas", bundle: .ui)
        case .profiles: return String(localized: "Perfis", bundle: .ui)
        case .energy: return String(localized: "Energia", bundle: .ui)
        case .language: return String(localized: "Idioma e formatos", bundle: .ui)
        case .about: return String(localized: "Sobre", bundle: .ui)
        }
    }

    var symbol: String {
        switch self {
        case .screens: return "display.2"
        case .wallpapers: return "photo.on.rectangle.angled"
        case .lockScreen: return "lock.display"
        case .wallpaperGuide: return "book.closed"
        case .widgets: return "square.grid.2x2"
        case .gallery: return "square.grid.3x2"
        case .widgetGuide: return "book"
        case .metrics: return "gauge.with.dots.needle.33percent"
        case .params: return "curlybraces"
        case .agents: return "sparkles"
        case .accounts: return "person.badge.key"
        case .profiles: return "person.crop.rectangle.stack"
        case .energy: return "leaf"
        case .language: return "globe"
        case .about: return "info.circle"
        }
    }

    /// Grupos do menu lateral. Monitoramento e Parâmetros são os dados do Mac, usados pela página padrão
    /// (Painel do Mac), pelos widgets e pelas páginas abertas por URL; por isso têm grupo próprio.
    enum Group: CaseIterable {
        case page, data, urls, integrations

        var title: String? {
            switch self {
            case .page: return nil
            case .data: return String(localized: "Dados do Mac", bundle: .ui)
            case .urls: return String(localized: "Páginas por URL", bundle: .ui)
            case .integrations: return String(localized: "Integrações", bundle: .ui)
            }
        }

        var panes: [SettingsPane] {
            switch self {
            case .page: return [.wallpapers, .lockScreen, .wallpaperGuide, .widgets, .gallery, .widgetGuide]
            case .data: return [.metrics, .params]
            case .urls: return [.screens]
            case .integrations: return [.accounts, .agents]
            }
        }
    }

    /// Seções no rodapé do menu (fora dos grupos).
    static let footer: [SettingsPane] = [.profiles, .energy, .language, .about]

    /// Toda seção precisa estar num grupo ou no rodapé; senão some do menu (aconteceu com Contas na 0.17.0).
    static var unlisted: [SettingsPane] {
        let listed = Set(Group.allCases.flatMap(\.panes) + footer)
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
            // Perfis, Energia, Idioma e formatos e Sobre valem para o app todo: ficam fora dos grupos, no pé da barra lateral.
            .safeAreaInset(edge: .bottom) { FooterButtons(selection: $model.pane) }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            let current = model.pane ?? .wallpapers
            VStack(spacing: 0) {
                ScrollView {
                    if current.perProfile {
                        ProfileBanner(model: model).padding([.horizontal, .top], 24).padding(.bottom, -8)
                    }
                    Group {
                        switch current {
                        case .screens: ScreensPane(model: model)
                        case .wallpapers: WallpaperGalleryPane(model: model, gallery: model.wallpaperGallery)
                        case .lockScreen: LockScreenPane(model: model, lockScreen: model.lockScreen)
                        case .wallpaperGuide: WallpaperGuidePane(model: model)
                        case .widgets: WidgetsPane(model: model, gallery: model.gallery)
                        case .gallery: GalleryPane(model: model, gallery: model.gallery)
                        case .widgetGuide: WidgetGuidePane(model: model)
                        case .metrics: MetricsPane(model: model, monitor: model.monitor, agenda: model.agenda)
                        case .params: ParamsPane(enabledGroups: model.metrics.groups)
                        case .agents: AgentsPane(agents: model.agents)
                        case .accounts: AccountsPane(model: model)
                        case .profiles: ProfilesPane(model: model)
                        case .energy: EnergyPane(model: model, energy: model.energy)
                        case .language: LanguagePane(model: model)
                        case .about: AboutPane(updates: model.updates)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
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

private struct URLField: View {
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

// MARK: - Telas e URLs

private struct ScreensPane: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "URL padrão")
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Usada por toda tela sem URL própria, inclusive telas novas").fontWeight(.medium)
                        URLField(text: $model.defaultURL, prompt: "Vazio = página padrão do DeskWeb", error: model.defaultError)
                    }
                    .padding(14)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Telas conectadas")
                Card {
                    ForEach(Array($model.connected.enumerated()), id: \.element.id) { offset, $row in
                        if offset > 0 { Divider() }
                        ScreenRow(row: $row, meta: model.meta(for: row.id), actionTitle: "Recarregar", actionSymbol: "arrow.clockwise") {
                            model.reloadScreen(id: row.id)
                        }
                    }
                }
            }

            if !model.saved.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: "Telas salvas (desconectadas)")
                    Card {
                        ForEach(Array($model.saved.enumerated()), id: \.element.id) { offset, $row in
                            if offset > 0 { Divider() }
                            ScreenRow(row: $row, meta: "Desconectada", actionTitle: "Esquecer", actionSymbol: "trash") {
                                model.forget(id: row.id)
                            }
                        }
                    }
                }
            }

            Text("Aceita https://site.com, site.com, localhost:5173 ou ~/pasta/pagina.html. Campo vazio na tela = usa a URL padrão. Telas desconectadas ficam salvas e voltam com a mesma URL.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ScreenRow: View {
    @Binding var row: SettingsModel.ScreenRow
    let meta: String
    let actionTitle: String
    let actionSymbol: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "display")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(row.name).fontWeight(.semibold)
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                    Spacer()
                    Button(action: action) { Label(actionTitle, systemImage: actionSymbol) }
                        .controlSize(.small)
                }
                URLField(text: $row.url, prompt: "Usa a URL padrão", error: row.error)
                Text(row.id)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }
        }
        .padding(14)
    }
}

// MARK: - Página padrão

private struct PagePane: View {
    @ObservedObject var model: SettingsModel
    @StateObject private var search = CitySearch()

    private var meta: String {
        model.connected.first.map { "\($0.name) · \(model.meta(for: $0.id))" } ?? ""
    }

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 18) {
                templatePicker
                switch model.page.template {
                case .sky: skyOptions
                case .classic: classicOptions
                case .panel: panelOptions
                }
                opacityCard
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Prévia")
                switch model.page.template {
                case .sky: SkyPreview(settings: model.page, meta: model.connected.first.map { model.meta(for: $0.id) } ?? "")
                case .classic: PagePreview(settings: model.page, meta: meta)
                case .panel: PanelPreview(settings: model.page)
                }
                Text(previewNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 290)
        }
    }

    private var previewNote: String {
        switch model.page.template {
        case .sky: return String(localized: "A busca usa o próprio macOS e não pede permissão de localização. A página calcula o céu sem acessar a rede; o tempo, quando ligado, quem busca é o app.", bundle: .ui)
        case .classic: return String(localized: "A página padrão original, mantida como opção.", bundle: .ui)
        case .panel: return String(localized: "Os dados vêm do Monitoramento e não saem do Mac. O canto superior direito fica livre para os ícones da mesa.", bundle: .ui)
        }
    }

    private var templatePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Template")
            HStack(spacing: 10) {
                ForEach(PageTemplate.allCases) { template in
                    TemplateCard(template: template, selected: model.page.template == template) {
                        model.page.template = template
                    }
                }
            }
        }
    }

    private var skyOptions: some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Localização")
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            TextField("Cidade", text: $search.query, prompt: Text("Cidade, bairro ou endereço"))
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .onSubmit { search.search() }
                            Button("Buscar") { search.search() }
                                .disabled(search.query.trimmingCharacters(in: .whitespaces).isEmpty)
                            if search.searching { ProgressView().controlSize(.small) }
                        }
                        if !search.results.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(Array(search.results.enumerated()), id: \.element.id) { offset, result in
                                    if offset > 0 { Divider() }
                                    Button {
                                        model.page.city = result.city
                                        model.page.latitude = result.latitude
                                        model.page.longitude = result.longitude
                                        search.clear()
                                        search.query = ""
                                    } label: {
                                        HStack {
                                            Text(result.label)
                                            Spacer()
                                            Text(Self.coordinates(result.latitude, result.longitude))
                                                .font(.system(.caption, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                        }
                                        .contentShape(Rectangle())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.separator))
                        }
                        if let message = search.message {
                            Text(message).font(.caption).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                            Text(model.page.city).fontWeight(.medium)
                            Text(Self.coordinates(model.page.latitude, model.page.longitude))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Exibição")
                Card {
                    VStack(spacing: 0) {
                        ToggleRow(title: "Relógio", isOn: $model.page.skyClock)
                        Divider()
                        ToggleRow(title: "Data", isOn: $model.page.skyDate)
                        Divider()
                        ToggleRow(title: "Local (cidade)", isOn: $model.page.skyPlace)
                        Divider()
                        LandscapeRow(selection: $model.page.landscape)
                        Divider()
                        ToggleRow(title: "Faixa de informações (nascer, pôr, lua)", isOn: $model.page.info)
                        if model.page.info {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Distância da borda inferior")
                                    Spacer()
                                    Text("\(model.page.infoBottom) pt").monospacedDigit().foregroundStyle(.secondary)
                                }
                                Slider(value: Binding(
                                    get: { Double(model.page.infoBottom) },
                                    set: { model.page.infoBottom = Int(($0 / 2).rounded() * 2) }
                                ), in: Double(PageSettings.infoBottomRange.lowerBound)...Double(PageSettings.infoBottomRange.upperBound))
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 10)
                        }
                        Divider()
                        ToggleRow(title: "Pontilhado do caminho do sol", isOn: $model.page.sunPath)
                        Divider()
                        ToggleRow(title: "Tela e mesa", isOn: $model.page.skyContext)
                    }
                }
            }

            WeatherCard(page: $model.page, monitor: model.weather, saved: model.savedWeather)
        }
    }

    private var classicOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Exibição")
            Card {
                VStack(spacing: 0) {
                    ToggleRow(title: "Relógio", isOn: $model.page.clock)
                    Divider()
                    ToggleRow(title: "Mostrar segundos", isOn: $model.page.seconds)
                        .disabled(!model.page.clock)
                    Divider()
                    ToggleRow(title: "Data", isOn: $model.page.date)
                    Divider()
                    ToggleRow(title: "Tela e mesa", isOn: $model.page.context)
                }
            }
        }
    }

    private var panelOptions: some View {
        Group {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionTitle(text: "Informações")
                    Spacer()
                    Button("Ligar tudo") { setAllPanel(true) }
                        .disabled(model.page.panelGroups.count == MetricGroup.allCases.count)
                    Button("Desligar tudo") { setAllPanel(false) }
                        .disabled(model.page.panelGroups.isEmpty)
                }
                .buttonStyle(.link)
                .font(.caption)
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(MetricGroup.allCases.enumerated()), id: \.element) { offset, group in
                            if offset > 0 { Divider() }
                            PanelGroupRow(group: group,
                                          isOn: panelBinding(group),
                                          collected: model.metrics.groups.contains(group))
                        }
                    }
                }
                Text("Ligar um item aqui também liga a coleta dele no Monitoramento.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Exibição")
                Card {
                    VStack(spacing: 0) {
                        HStack {
                            Text("Disposição")
                            Spacer()
                            Picker("Disposição", selection: $model.page.panelLayout) {
                                ForEach(PanelLayout.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        Divider()
                        ToggleRow(title: "Relógio e data", isOn: $model.page.panelClock)
                        Divider()
                        ToggleRow(title: "Gráficos do último minuto", isOn: $model.page.panelCharts)
                        Divider()
                        ToggleRow(title: "Alertas", isOn: $model.page.panelAlerts)
                        if model.page.panelAlerts {
                            Text("CPU acima de 85% por mais de 1 minuto, memória sob pressão ou bateria abaixo de 20% fora da tomada.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 10)
                        }
                    }
                }
            }
        }
    }

    /// Ligar um cartão liga também a coleta do grupo; desligar não mexe no Monitoramento.
    private func panelBinding(_ group: MetricGroup) -> Binding<Bool> {
        Binding(
            get: { model.page.panelGroups.contains(group) },
            set: { on in
                model.page.setPanel(group, on)
                if on { model.metrics.groups.insert(group) }
            }
        )
    }

    private func setAllPanel(_ on: Bool) {
        for group in MetricGroup.allCases { panelBinding(group).wrappedValue = on }
    }

    private var opacityCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Opacidade")
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Opacidade").fontWeight(.medium)
                        Spacer()
                        Text("\(Int((model.page.opacity * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $model.page.opacity, in: PageSettings.minOpacity...1)
                    Text("Vale para qualquer URL. Abaixo de 100%, o papel de parede do macOS aparece por trás.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
            }
            Text("Esses ajustes também chegam a qualquer página como deskweb_template, deskweb_lat etc. Veja Parâmetros.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    static func coordinates(_ lat: Double, _ lon: Double) -> String {
        String(format: "%.4f, %.4f", locale: Locale(identifier: "en_US_POSIX"), lat, lon)
    }
}

private struct TemplateCard: View {
    let template: PageTemplate
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    switch template {
                    case .sky:
                        LinearGradient(colors: SkyPreview.sunsetColors, startPoint: .top, endPoint: .bottom)
                        Text("18:40").font(.system(size: 15, weight: .ultraLight)).foregroundStyle(.white).padding(6)
                    case .panel:
                        PanelPreview.background
                        VStack(alignment: .leading, spacing: 4) {
                            Text("18:40").font(.system(size: 13, weight: .light)).foregroundStyle(.white)
                            HStack(spacing: 3) {
                                ForEach([MetricGroup.cpu, .memory, .network], id: \.self) { group in
                                    RoundedRectangle(cornerRadius: 2).fill(.white.opacity(0.1))
                                        .overlay(alignment: .bottom) {
                                            Rectangle().fill(group.tint).frame(height: 2)
                                        }
                                        .frame(height: 22)
                                }
                            }
                        }
                        .padding(6)
                    case .classic:
                        RadialGradient(colors: [Color(red: 0.11, green: 0.13, blue: 0.19), Color(red: 0.055, green: 0.067, blue: 0.086)],
                                       center: .center, startRadius: 0, endRadius: 90)
                        Text("18:40").font(.system(size: 17, weight: .ultraLight)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(template.title).fontWeight(.semibold)
                    Text(template.summary).font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Miniatura do Céu ao vivo (cena de pôr do sol do design), em escala da tela de 1440 pt.
private struct SkyPreview: View {
    let settings: PageSettings
    let meta: String

    static let sunsetColors = [Color(hex: 0x241F4D), Color(hex: 0x6A3767), Color(hex: 0xD4605A), Color(hex: 0xF6A85C), Color(hex: 0xFBD38A)]
    private static let ridgeColors: [UInt32] = [0x7A3C5A, 0x4F2747, 0x2B1730]

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 1440
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: Self.sunsetColors, startPoint: .top, endPoint: .bottom)
                Circle()
                    .fill(Color(hex: 0xFFD08A))
                    .frame(width: 76 * scale, height: 76 * scale)
                    .shadow(color: Color(hex: 0xFF9650).opacity(0.7), radius: 40 * scale)
                    .position(x: 1308 * scale, y: geo.size.height - 320 * scale)
                let layers = PreviewLandscape.layers(settings.landscape)
                ForEach(0..<layers.count, id: \.self) { i in
                    Ridge(points: layers[i].points, smooth: layers[i].smooth)
                        .fill(Color(hex: Self.ridgeColors[min(i, 2)]))
                        .frame(height: 340 * scale)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                VStack(alignment: .leading, spacing: 4 * scale) {
                    if settings.skyClock {
                        Text("18:40").font(.system(size: 112 * scale, weight: .ultraLight)).tracking(-4 * scale)
                    }
                    if settings.skyDate {
                        Text("quinta-feira, 10 de dezembro").font(.system(size: 20 * scale, weight: .light)).padding(.top, 6 * scale)
                    }
                    if settings.skyPlace {
                        Text("\(settings.city) · Pôr do sol").font(.system(size: 14 * scale)).opacity(0.8)
                    }
                    if settings.skyContext && !meta.isEmpty {
                        Text(meta)
                            .font(.system(size: 12 * scale))
                            .padding(.horizontal, 12 * scale)
                            .padding(.vertical, 5 * scale)
                            .background(.white.opacity(0.12), in: Capsule())
                            .padding(.top, 8 * scale)
                    }
                }
                .foregroundStyle(.white)
                .padding(.leading, 64 * scale)
                .padding(.top, 56 * scale)
                if settings.info {
                    HStack(spacing: 48 * scale) {
                        ForEach([String(localized: "NASCER 05:14", bundle: .ui), String(localized: "PÔR 18:46", bundle: .ui), String(localized: "LUA · NOVA 4%", bundle: .ui)], id: \.self) { Text($0) }
                        Spacer()
                        Text("Hora dourada · pôr em 6 min").opacity(0.75)
                    }
                    .font(.system(size: 13 * scale, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 64 * scale)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, CGFloat(settings.infoBottom) * scale)
                }
            }
            .opacity(settings.opacity)
        }
        .background(LinearGradient(colors: [Color(red: 0.23, green: 0.36, blue: 0.48), Color(red: 0.42, green: 0.32, blue: 0.5)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }
}

/// Montanha do design: pontos num quadro de 1440×340, fechada até a base.
private struct Ridge: Shape {
    let points: [CGPoint]
    var smooth = false

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 1440, sy = rect.height / 340
        let pts = points.map { CGPoint(x: $0.x * sx, y: $0.y * sy) }
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: first)
        for i in 1..<max(pts.count, 1) {
            guard smooth else { path.addLine(to: pts[i]); continue }
            // Catmull-Rom, igual à página (smoothLine em landscapes.ts).
            let p0 = pts[max(i - 2, 0)], p1 = pts[i - 1], p2 = pts[i], p3 = pts[min(i + 1, pts.count - 1)]
            path.addCurve(to: p2,
                          control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Escolha da paisagem do Céu, com uma linha sobre o que ela tem.
private struct LandscapeRow: View {
    @Binding var selection: SkyLandscape

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Paisagem")
                Text(selection.summary).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Paisagem", selection: $selection) {
                ForEach(SkyLandscape.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

/// Silhuetas simplificadas das paisagens para a prévia (o desenho completo, com animações, está na página).
/// Pontos num quadro de 1440×340, do fundo para a frente.
private enum PreviewLandscape {
    typealias Layer = (points: [CGPoint], smooth: Bool)

    static func layers(_ landscape: SkyLandscape) -> [Layer] {
        switch landscape {
        case .mountains:
            return mountains.map { ($0, false) }
        case .hills:
            return [curve([(0, 110), (240, 70), (520, 105), (800, 60), (1100, 100), (1440, 75)]),
                    curve([(0, 150), (300, 105), (640, 145), (960, 110), (1260, 140), (1440, 120)]),
                    curve([(0, 185), (360, 150), (760, 180), (1120, 150), (1440, 175)])]
        case .dunes:
            return [curve([(0, 140), (420, 108), (900, 140), (1300, 104), (1440, 118)]),
                    curve([(0, 172), (520, 136), (1020, 168), (1440, 142)]),
                    curve([(0, 190), (640, 160), (1200, 188), (1440, 176)])]
        case .field:
            return [curve([(0, 150), (360, 128), (760, 150), (1120, 124), (1440, 145)]),
                    curve([(0, 176), (420, 154), (900, 180), (1440, 160)]),
                    curve([(0, 198), (500, 182), (1000, 198), (1440, 188)])]
        case .sea:
            return [curve([(0, 112), (110, 100), (240, 124), (360, 146), (430, 150), (1440, 150)]),
                    wave(top: 196, amplitude: 4, wavelength: 180),
                    wave(top: 232, amplitude: 6, wavelength: 240)]
        case .lake:
            return [(mountains[0], false), (mountains[1], false), (points([(0, 200), (1440, 200)]), false)]
        case .city:
            return [skyline(seed: 3, width: 28...70, top: 60...135),
                    skyline(seed: 5, width: 40...90, top: 100...165),
                    skyline(seed: 9, width: 60...140, top: 172...200)]
        case .forest:
            return [trees(base: 150, height: 40, step: 16), trees(base: 182, height: 60, step: 24), trees(base: 205, height: 80, step: 34)]
        case .station:
            return [skyline(seed: 11, width: 32...68, top: 76...142),
                    curve([(0, 186), (520, 186), (620, 152), (720, 138), (820, 152), (920, 186), (1440, 186)]),
                    (points([(0, 204), (1440, 204)]), false)]
        }
    }

    private static let mountains: [[CGPoint]] = [
        points([(0, 120), (140, 70), (260, 110), (420, 40), (560, 100), (700, 60), (860, 120), (1010, 50), (1180, 105), (1310, 70), (1440, 100)]),
        points([(0, 140), (180, 90), (330, 130), (500, 75), (690, 135), (860, 95), (1040, 140), (1220, 90), (1440, 130)]),
        points([(0, 190), (220, 150), (460, 185), (720, 155), (980, 190), (1200, 160), (1440, 185)]),
    ]

    private static func points(_ list: [(CGFloat, CGFloat)]) -> [CGPoint] { list.map { CGPoint(x: $0.0, y: $0.1) } }
    private static func curve(_ list: [(CGFloat, CGFloat)]) -> Layer { (points(list), true) }

    private static func wave(top: CGFloat, amplitude: CGFloat, wavelength: CGFloat) -> Layer {
        let pts = stride(from: CGFloat(0), through: 1440, by: wavelength / 4).map {
            CGPoint(x: $0, y: top + amplitude * sin($0 / wavelength * 2 * .pi))
        }
        return (pts, true)
    }

    /// Prédios em degraus; sorteio fixo para a prévia não mudar a cada redesenho.
    private static func skyline(seed: UInt64, width: ClosedRange<CGFloat>, top: ClosedRange<CGFloat>) -> Layer {
        var state = seed
        func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(state >> 33) / CGFloat(UInt32.max >> 1)
        }
        var pts: [CGPoint] = [], x: CGFloat = 0
        while x < 1440 {
            let w = width.lowerBound + next() * (width.upperBound - width.lowerBound)
            let y = top.lowerBound + next() * (top.upperBound - top.lowerBound)
            pts += [CGPoint(x: x, y: y), CGPoint(x: min(x + w, 1440), y: y)]
            x += w
        }
        return (pts, false)
    }

    /// Serra de triângulos sobre uma base, como fileiras de pinheiros.
    private static func trees(base: CGFloat, height: CGFloat, step: CGFloat) -> Layer {
        var pts = [CGPoint(x: 0, y: base)], x: CGFloat = 0, i = 0
        while x < 1440 {
            let h = height * (i % 3 == 0 ? 1 : i % 3 == 1 ? 0.75 : 0.88)
            pts += [CGPoint(x: x + step / 2, y: base - h), CGPoint(x: x + step, y: base)]
            x += step; i += 1
        }
        return (pts, false)
    }
}

private struct WeatherCard: View {
    @Binding var page: PageSettings
    @ObservedObject var monitor: WeatherMonitor
    /// Clima ligado no que está salvo (o monitor só segue os ajustes salvos).
    let saved: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SectionTitle(text: "Clima")
            }
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        ToggleRow(title: "Clima ao vivo", isOn: $page.weather)
                        Text("Busca o tempo da cidade na Open-Meteo a cada 15 minutos. Gratuita e sem cadastro.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 9)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if page.weather {
                        Divider()
                        statusRow
                        Divider()
                        ToggleRow(title: "Efeitos na cena (chuva, nuvens, neve…)", isOn: $page.weatherEffects)
                        Divider()
                        ToggleRow(title: "Tempo na faixa de informações", isOn: $page.weatherInfo)
                            .disabled(!page.info)
                    }
                }
            }
            Text("Com o clima ligado, só a coordenada da cidade vai para a Open-Meteo. Sem internet, a cena mantém o último tempo por até 3 horas e depois volta ao céu limpo.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
            Text(statusText)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            if monitor.status == .loading {
                ProgressView().controlSize(.small)
            } else if saved {
                Button("Atualizar agora") { monitor.refresh() }
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private var statusText: String {
        guard saved else { return String(localized: "Salve para buscar o tempo.", bundle: .ui) }
        let time = { (date: Date) in date.formatted(date: .omitted, time: .shortened) }
        switch monitor.status {
        case .off: return String(localized: "Desligado (ative o DeskWeb).", bundle: .ui)
        case .loading: return monitor.latest?.summary ?? String(localized: "Buscando o tempo…", bundle: .ui)
        case .updated(let date): return String(localized: "\(monitor.latest?.summary ?? "—") · atualizado às \(time(date))", bundle: .ui)
        case .failed(let message):
            return monitor.latest.map { "\($0.summary) · \(message)" } ?? message
        }
    }

    private var symbol: String {
        guard let code = monitor.latest?.code else { return "cloud.sun" }
        switch code {
        case 0: return "sun.max"
        case 1, 2: return "cloud.sun"
        case 3: return "cloud"
        case 45, 48: return "cloud.fog"
        case 51...57: return "cloud.drizzle"
        case 61...67, 80...82: return "cloud.rain"
        case 71...77, 85, 86: return "cloud.snow"
        case 95...99: return "cloud.bolt.rain"
        default: return "cloud"
        }
    }
}

private struct PanelGroupRow: View {
    let group: MetricGroup
    @Binding var isOn: Bool
    let collected: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Circle().fill(group.tint).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.title)
                Text(isOn && !collected ? String(localized: "Coleta desligada no Monitoramento: o cartão fica vazio.", bundle: .ui) : group.summary)
                    .font(.caption)
                    .foregroundStyle(isOn && !collected ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(group.title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }
}

extension MetricGroup {
    /// Cor do grupo, a mesma dos cartões na página.
    var tint: Color {
        switch self {
        case .cpu: return Color(red: 0.04, green: 0.52, blue: 1)
        case .memory: return Color(red: 0.75, green: 0.35, blue: 0.95)
        case .network: return Color(red: 0.19, green: 0.82, blue: 0.75)
        case .disk: return Color(red: 1, green: 0.62, blue: 0.04)
        case .power: return Color(red: 0.2, green: 0.84, blue: 0.29)
        case .gpu: return Color(red: 1, green: 0.22, blue: 0.37)
        case .system: return Color(red: 0.6, green: 0.6, blue: 0.62)
        case .activity: return Color(red: 1, green: 0.84, blue: 0.04)
        }
    }
}

/// Miniatura do Painel do Mac: relógio e os cartões ligados, na disposição escolhida.
private struct PanelPreview: View {
    let settings: PageSettings

    static let background = LinearGradient(colors: [Color(red: 0.07, green: 0.08, blue: 0.11), Color(red: 0.03, green: 0.04, blue: 0.06)],
                                           startPoint: .top, endPoint: .bottom)

    var body: some View {
        GeometryReader { geo in
            let column = settings.panelLayout == .column
            ZStack(alignment: column ? .topTrailing : .center) {
                Self.background
                if column && settings.panelClock {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("18:40").font(.system(size: 26, weight: .ultraLight)).foregroundStyle(.white)
                        Text("sexta-feira, 11 de dezembro").font(.system(size: 6)).foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.leading, 12)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                VStack(alignment: column ? .leading : .center, spacing: 6) {
                    if settings.panelClock && !column {
                        Text("18:40").font(.system(size: column ? 16 : 22, weight: .ultraLight)).foregroundStyle(.white)
                    }
                    if settings.panelGroups.isEmpty {
                        Text("Nenhum cartão ligado").font(.caption2).foregroundStyle(.white.opacity(0.5))
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(column ? 76 : 50), spacing: 4),
                                                 count: column ? 1 : Self.columns(settings.panelGroups.count)),
                                  spacing: 4) {
                            ForEach(settings.panelGroups) { group in
                                card(group, compact: column)
                            }
                        }
                    }
                }
                .padding(column ? EdgeInsets(top: 24, leading: 0, bottom: 0, trailing: 12) : EdgeInsets())
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
        .opacity(settings.opacity)
    }

    /// O mesmo da página: até 4 numa linha, 5 e 6 em 3 colunas, 7 e 8 em 4.
    static func columns(_ count: Int) -> Int {
        count <= 4 ? max(1, count) : count <= 6 ? 3 : 4
    }

    private func card(_ group: MetricGroup, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(group.title).font(.system(size: 6, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 0)
            if settings.panelCharts {
                Path { path in
                    let ys: [CGFloat] = [0.6, 0.4, 0.55, 0.3, 0.45, 0.2, 0.35]
                    for (i, y) in ys.enumerated() {
                        let point = CGPoint(x: CGFloat(i) * 7, y: y * 10)
                        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }
                .stroke(group.tint, lineWidth: 1)
                .frame(height: 10)
            } else {
                Capsule().fill(group.tint).frame(width: 24, height: 2)
            }
        }
        .padding(4)
        .frame(height: compact ? 36 : 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 3))
    }
}

private struct ToggleRow: View {
    let title: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

private struct PagePreview: View {
    let settings: PageSettings
    let meta: String

    var body: some View {
        ZStack {
            // simula o papel de parede do macOS por trás
            LinearGradient(colors: [Color(red: 0.23, green: 0.36, blue: 0.48), Color(red: 0.42, green: 0.32, blue: 0.5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            ZStack {
                Color(red: 0.055, green: 0.067, blue: 0.086)
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    VStack(spacing: 6) {
                        if settings.context && !meta.isEmpty {
                            Text(meta)
                                .font(.system(size: 10))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if settings.clock {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(timeline.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                                    .font(.system(size: 52, weight: .ultraLight))
                                if settings.seconds {
                                    Text(timeline.date, format: .dateTime.second(.twoDigits))
                                        .font(.system(size: 18, weight: .light))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }
                            .monospacedDigit()
                        }
                        if settings.date {
                            Text(timeline.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "pt_BR"))).capitalizedFirst)
                                .font(.system(size: 12, weight: .light))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .foregroundStyle(.white)
                }
            }
            .opacity(settings.opacity)
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Monitoramento

private struct MetricsPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var agenda: AgendaMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Dados do Mac por grupo, usados pelo Painel do Mac, pelos widgets e pelas páginas por URL: na URL (valor do momento do carregamento) e ao vivo em window.deskweb.system, com o evento deskweb:system.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Atualização")
                Card {
                    HStack {
                        Text("Coletar a cada").fontWeight(.medium)
                        Spacer()
                        Picker("Intervalo", selection: $model.metrics.interval) {
                            ForEach(SystemSettings.intervals, id: \.self) { Text("\(Int($0)) s").tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 260)
                    }
                    .padding(14)
                }
                if !model.isEnabled {
                    Label("O DeskWeb está desativado: nada é coletado até ativar.", systemImage: "pause.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionTitle(text: "Grupos")
                    Spacer()
                    Button("Ligar todos") { model.setAllGroups(true) }.controlSize(.small)
                    Button("Desligar todos") { model.setAllGroups(false) }.controlSize(.small)
                }
                Card {
                    ForEach(Array(MetricGroup.allCases.enumerated()), id: \.element) { offset, group in
                        if offset > 0 { Divider() }
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: group.symbol)
                                .font(.system(size: 18))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.title).fontWeight(.semibold)
                                Text(group.summary)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let live = MetricSummary.text(for: group, in: monitor.latest) {
                                    Text(live)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            Spacer()
                            Toggle(group.title, isOn: Binding(
                                get: { model.binding(for: group) },
                                set: { model.setGroup(group, on: $0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }
                        .padding(14)
                    }
                }
            }

            AgendaSection(model: model, agenda: agenda)
        }
    }
}

/// Calendários e Lembretes do Mac para os widgets Agenda e Lembretes. Desligados por padrão: pedem permissão.
private struct AgendaSection: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var agenda: AgendaMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Agenda e lembretes")
            Card {
                row(title: Text("Calendários"), symbol: "calendar",
                    summary: Text("Eventos de hoje até 7 dias à frente, de todas as contas do app Calendário (iCloud, Google, Exchange…)."),
                    isOn: $model.metrics.calendar, access: agenda.calendar.access, type: .event,
                    live: agenda.calendar.access == .granted
                        ? String(localized: "agora: \(agenda.calendar.events.count) eventos nos próximos 7 dias", bundle: .ui) : nil)
                Divider()
                row(title: Text("Lembretes"), symbol: "checklist",
                    summary: Text("Lembretes por fazer de todas as listas do app Lembretes."),
                    isOn: $model.metrics.reminders, access: agenda.reminders.access, type: .reminder,
                    live: agenda.reminders.access == .granted
                        ? String(localized: "agora: \(agenda.reminders.items.count) lembretes por fazer", bundle: .ui) : nil)
            }
            Label("Só a página padrão, onde ficam os widgets, recebe estes dados; páginas por URL, não. Widgets com acesso à internet também os veem: instale só os que você confia.", systemImage: "lock")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(title: Text, symbol: String, summary: Text, isOn: Binding<Bool>,
                     access: AgendaAccess, type: EKEntityType, live: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(Color.accentColor)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                title.fontWeight(.semibold)
                summary
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                status(isOn: isOn.wrappedValue, access: access, type: type, live: live)
            }
            Spacer()
            Toggle(isOn: isOn) { title }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(14)
    }

    @ViewBuilder
    private func status(isOn: Bool, access: AgendaAccess, type: EKEntityType, live: String?) -> some View {
        if isOn && access == .off {
            Text("Clique em Salvar para pedir a permissão ao macOS.")
                .font(.caption)
                .foregroundStyle(.orange)
        } else if isOn && access == .pending {
            Text("Responda ao pedido de permissão do macOS.")
                .font(.caption)
                .foregroundStyle(.orange)
        } else if access == .denied {
            HStack(spacing: 8) {
                Text("O macOS negou o acesso.")
                    .font(.caption)
                    .foregroundStyle(.red)
                Button("Abrir Ajustes do Sistema") { AgendaMonitor.openPrivacySettings(for: type) }
                    .controlSize(.small)
            }
        } else if let live {
            Text(verbatim: live)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
    }
}

/// Uma linha com os valores atuais de cada grupo, para conferir nos ajustes.
enum MetricSummary {
    private static func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .memory)
    }

    private static func rate(_ value: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary) + "/s"
    }

    static func text(for group: MetricGroup, in snapshot: SystemSnapshot?) -> String? {
        guard let snapshot else { return nil }
        switch group {
        case .cpu:
            return snapshot.cpu.map { String(localized: "agora: \(Int($0.usage))% · \($0.count) núcleos · \($0.thermal)", bundle: .ui) }
        case .memory:
            return snapshot.memory.map { String(localized: "agora: \(bytes($0.used)) de \(bytes($0.total)) · pressão \($0.pressure)", bundle: .ui) }
        case .network:
            return snapshot.network.map { String(localized: "agora: ↓ \(rate($0.download)) ↑ \(rate($0.upload)) · \($0.type)", bundle: .ui) + ($0.vpn ? " · VPN" : "") }
        case .disk:
            return snapshot.disk.map { String(localized: "agora: \(bytes($0.free)) livres · leitura \(rate($0.read)) · escrita \(rate($0.write))", bundle: .ui) }
        case .power:
            return snapshot.power.map { p in
                guard p.hasBattery else { return String(localized: "agora: sem bateria", bundle: .ui) }
                return String(localized: "agora: \(p.percent ?? 0)%", bundle: .ui) + (p.charging ? String(localized: " · carregando", bundle: .ui) : "") + (p.pluggedIn ? String(localized: " · na tomada", bundle: .ui) : "")
            }
        case .gpu:
            return snapshot.gpu.map { String(localized: "agora: \($0.usage.map { "\(Int($0))%" } ?? String(localized: "indisponível"))", bundle: .ui) }
        case .system:
            return snapshot.system.map { String(localized: "agora: \($0.chip) · macOS \($0.osVersion) · \($0.appearance)", bundle: .ui) }
        case .activity:
            return snapshot.activity.map { String(localized: "agora: \($0.frontApp ?? "—") · \($0.idle) s sem uso", bundle: .ui) + ($0.volume.map { String(localized: " · volume \($0)%", bundle: .ui) } ?? "") }
        }
    }
}

// MARK: - Parâmetros

private struct ParamsPane: View {
    let enabledGroups: Set<MetricGroup>

    private let code = """
    window.deskweb
    // { version, interactive,
    //   screen:   { id, name, index },
    //   space:    { index, id, count, fullscreen },
    //   settings: { opacity, clock, seconds, date, context },
    //   system:   { cpu, memory, network, disk, power, gpu, system, activity } }

    addEventListener('deskweb:change', (e) => {
      // troca de mesa, modo interação ou ajuste salvo
    })

    addEventListener('deskweb:system', (e) => {
      // novas métricas a cada intervalo (só os grupos ligados)
      cpu.textContent = e.detail.cpu?.usage + '%'
    })
    """

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Toda página aberta pelo DeskWeb recebe estes dados de duas formas: na URL, com o valor do momento do carregamento, e no JavaScript, ao vivo. Os widgets recebem os mesmos dados nas props system (métricas) e context (tela, mesa, ajustes e clima), atualizados ao vivo. Grupos de monitoramento desligados não são enviados.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "JavaScript, ao vivo")
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
            }

            ForEach(ParamCatalog.sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: section.symbol).foregroundStyle(.secondary)
                        SectionTitle(verbatim: section.title)
                        if let group = section.group, !enabledGroups.contains(group) {
                            Text("desligado")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                    Card {
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 0) {
                            ForEach(Array(section.params.enumerated()), id: \.offset) { offset, param in
                                if offset > 0 { Divider().gridCellUnsizedAxes(.horizontal) }
                                GridRow {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(param.urlName ?? String(localized: "só no JavaScript", bundle: .ui))
                                            .font(.system(.callout, design: .monospaced))
                                            .foregroundStyle(param.urlName == nil ? Color.secondary : Color.accentColor)
                                        Text(param.jsPath)
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .textSelection(.enabled)
                                    Text(param.example)
                                        .font(.system(.callout, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(param.detail).fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, 7)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                    }
                }
            }

            Text("Na URL: objetos aninhados viram _ (deskweb_network_wifi_rssi), listas viram valores separados por vírgula, verdadeiro/falso viram 1/0. Listas de objetos (volumes) só no JavaScript. A query e o #fragmento originais são mantidos.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Sobre

private struct AboutPane: View {
    @ObservedObject var updates: UpdateChecker
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    private let shortcuts: [(String, String)] = [
        (String(localized: "Modo interação", bundle: .ui), Shortcut.interactive.display),
        (String(localized: "Abrir ajustes", bundle: .ui), Shortcut.settings.display),
        (String(localized: "Recarregar todas (com o menu aberto)", bundle: .ui), "⌘R"),
    ]

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                AppIcon(size: 72)
                Text("DeskWeb").font(.title2.bold())
                Text("Versão \(AppInfo.version) · \(AppInfo.bundleID)").foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text("Feito por")
                    Link("Fernando Wahl", destination: URL(string: "https://github.com/FernandoWahl")!)
                        .fontWeight(.medium)
                }
                Text("Qualquer página web como papel de parede do macOS, com uma URL por monitor e acesso à tela e à mesa atual.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 440)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Geral")
                Card {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Abrir ao iniciar sessão")
                            if LoginItem.needsApproval {
                                Button("Aprovar em Itens de Início…") { LoginItem.openSystemSettings() }
                                    .buttonStyle(.link).font(.caption)
                            } else if let loginError {
                                Text(loginError).font(.caption).foregroundStyle(.red)
                            }
                        }
                        Spacer()
                        Toggle("Abrir ao iniciar sessão", isOn: Binding(get: { opensAtLogin }, set: { setLogin($0) }))
                            .labelsHidden().toggleStyle(.switch)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    Divider()
                    updatesRow
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
            }
            .frame(maxWidth: 520)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Atalhos")
                Card {
                    ForEach(Array(shortcuts.enumerated()), id: \.offset) { offset, item in
                        if offset > 0 { Divider() }
                        HStack {
                            Text(item.0)
                            Spacer()
                            Text(item.1)
                                .font(.system(.callout, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
            }
            .frame(maxWidth: 520)

            Link(destination: URL(string: "https://github.com/\(UpdateChecker.repository)")!) {
                Label("github.com/\(UpdateChecker.repository)", systemImage: "arrow.up.right.square")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var updatesRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Procurar atualizações automaticamente")
                    Text("Uma vez por dia, nos releases do GitHub. Só avisa: você baixa pela página do release.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Procurar atualizações automaticamente", isOn: $updates.automatic)
                    .labelsHidden().toggleStyle(.switch)
            }
            HStack(spacing: 10) {
                switch updates.state {
                case .idle:
                    EmptyView()
                case .checking:
                    ProgressView().controlSize(.small)
                    Text("Procurando…").foregroundStyle(.secondary)
                case .upToDate(let date):
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Você tem a versão mais recente (consultado \(date.formatted(date: .omitted, time: .shortened))).")
                        .foregroundStyle(.secondary)
                case .available(let release):
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.accentColor)
                    Text("Versão \(release.version?.description ?? release.tagName) disponível.")
                    Button("Abrir página do release") { updates.openRelease() }
                case .failed(let message):
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Não consegui consultar: \(message)").foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Button("Procurar agora") { updates.check() }
                    .disabled(updates.state == .checking)
            }
            .font(.callout)
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            loginError = nil
        } catch {
            loginError = String(localized: "Não deu certo: \(error.localizedDescription)", bundle: .ui)
        }
        opensAtLogin = LoginItem.isEnabled
    }
}
