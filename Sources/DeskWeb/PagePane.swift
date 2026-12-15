import DeskWebCore
import SwiftUI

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
