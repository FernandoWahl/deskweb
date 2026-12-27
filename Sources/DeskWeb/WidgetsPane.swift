import AppKit
import DeskWebCore
import SwiftUI
import UniformTypeIdentifiers

/// Ajustes › Widgets: ícones da mesa e o que está em cada tela. A biblioteca fica na Galeria de widgets.
struct WidgetsPane: View {
    @ObservedObject var model: SettingsModel
    @State private var editingOptions: OptionsTarget?
    /// Tela mostrada em "Nas telas" (nil = a primeira conectada).
    @State private var screen: String?

    struct OptionsTarget: Identifiable {
        let id: String // instância
        let screen: String
        let widget: String
        let title: String
        /// "2 × 1 quadros"
        let subtitle: String
        let options: [String: WidgetOptionValue]?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            intro
            screensSection
        }
        .sheet(item: $editingOptions) { target in
            WidgetOptionsSheet(title: target.title, manifest: model.libraryWidget(target.widget)?.compiled?.manifest,
                               subtitle: target.subtitle, chosen: target.options,
                               accounts: model.accounts, onManageAccounts: { model.pane = .accounts }) { values in
                model.setOptions(values, for: target.id, on: target.screen)
            }
        }
    }

    // MARK: Topo

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Uma camada por cima da página padrão, em quadros que encaixam na tela. Cada tela tem os seus widgets. Para mudar a posição ou o tamanho, use Editar posições e arraste na própria tela.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let message = model.widgetMessage {
                Text(message).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
        }
    }

    // MARK: Opacidade

    /// Vale para os widgets de todas as telas; a opacidade da página fica em Página.
    private var opacityCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Opacidade dos widgets").fontWeight(.medium)
                    Spacer()
                    Text("\(Int((model.page.widgetOpacity * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { model.page.widgetOpacity }, set: { model.setWidgetOpacity($0) }), in: PageSettings.minOpacity...1)
                Text("Só os widgets, em todas as telas: a página por trás continua como está. Editando posições, eles aparecem inteiros.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
    }

    // MARK: Nas telas

    private var currentScreen: SettingsModel.ScreenRow? {
        model.connected.first { $0.id == screen } ?? model.connected.first
    }

    private var screensSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: "Nas telas")
                Spacer()
                if model.connected.count > 1 {
                    Picker("Tela", selection: Binding(get: { currentScreen?.id ?? "" }, set: { screen = $0 })) {
                        ForEach(model.connected) { Text(verbatim: $0.title).tag($0.id) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            if let current = currentScreen {
                screenCard(current)
                gridCard(current)
                opacityCard
            } else {
                Text("Nenhuma tela conectada.").foregroundStyle(.secondary)
            }
        }
    }

    /// Ícones da mesa (ajuste do Finder, vale para todas as telas), linhas da grade e espaço dos ícones nesta tela.
    private func gridCard(_ screen: SettingsModel.ScreenRow) -> some View {
        let layer = model.widgets(for: screen.id)
        let grid = model.grid(for: screen.id)
        return Card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mostrar os ícones na mesa")
                        Text(model.desktopIcons
                             ? "Ajuste do Finder, vale para todas as telas e perfis. Mudar reinicia o Finder (as janelas dele voltam sozinhas)."
                             : "O Finder não mostra nenhum ícone na mesa (os arquivos continuam na pasta Mesa) e nenhum quadro fica reservado.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Toggle("Mostrar os ícones na mesa", isOn: Binding(get: { model.desktopIcons }, set: { model.setDesktopIcons($0) }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                Divider()
                iconArea(layer: layer, grid: grid, screen: screen.id)
                Divider()
                rowsPicker(layer: layer, grid: grid, screen: screen.id)
                Divider()
                cellLimits(layer: layer, screen: screen.id)
            }
        }
    }

    // MARK: Telas

    /// Mapa da tela com os widgets do perfil e a lista deles (Opções, remover, adicionar).
    private func screenCard(_ screen: SettingsModel.ScreenRow) -> some View {
        let layer = model.widgets(for: screen.id)
        let grid = model.grid(for: screen.id)
        return Card {
            VStack(alignment: .leading, spacing: 0) {
                if let reason = model.widgetsBlockedReason(for: screen.id) {
                    Label(reason, systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    Divider()
                }
                if let grid {
                    ScreenMap(grid: grid, items: layer.widgets, iconsVisible: model.desktopIcons) { item in
                        (title(of: item), symbol(of: item))
                    }
                    .frame(height: 190)
                    .padding(14)
                    Divider()
                }
                if layer.widgets.isEmpty {
                    Text("Nenhum widget nesta tela.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    Divider()
                }
                ForEach(layer.widgets) { item in
                    placementRow(item, screen: screen.id)
                    Divider()
                }
                HStack {
                    addMenu(screen: screen.id)
                    Spacer()
                    Button {
                        model.editWidgets()
                    } label: {
                        Label("Editar posições", systemImage: "hand.draw")
                    }
                    .controlSize(.small)
                    .disabled(!model.isEnabled || !model.isEditingActiveProfile)
                    .help(model.isEditingActiveProfile ? "Arraste os widgets na própria tela" : "Ative este perfil para arrastar os widgets na tela")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
    }

    private func title(of item: WidgetPlacement) -> String {
        model.specs[item.widget]?.title ?? model.libraryWidget(item.widget)?.title ?? item.widget
    }

    private func symbol(of item: WidgetPlacement) -> String {
        model.specs[item.widget]?.symbol ?? model.libraryWidget(item.widget)?.symbol ?? "questionmark.square.dashed"
    }

    private func rowsPicker(layer: ScreenWidgets, grid: WidgetGrid?, screen: String) -> some View {
        HStack {
            Text("Linhas")
            Spacer()
            if let grid {
                Text("\(grid.columns) × \(grid.rows) quadros de \(Int(grid.cellWidth.rounded())) × \(Int(grid.cell.rounded())) pt").foregroundStyle(.secondary).monospacedDigit()
            }
            Picker("Linhas", selection: Binding(get: { layer.rows ?? 0 }, set: { model.setRows($0 == 0 ? nil : $0, for: screen) })) {
                Text("Automático").tag(0)
                ForEach(Array(ScreenWidgets.rowsRange), id: \.self) { Text("\($0)").tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    /// Menor e maior lado do quadro no modo automático: a grade ocupa a tela toda com quadros nessa faixa.
    private func cellLimits(layer: ScreenWidgets, screen: String) -> some View {
        let limits = layer.cellLimits
        let step = 4
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tamanho do quadro")
                Text(layer.rows == nil
                     ? "A grade ocupa a tela toda, com quadros entre o mínimo e o máximo."
                     : "Vale no modo automático de linhas.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Stepper(value: Binding(get: { limits.lowerBound },
                                   set: { model.setCellLimits(min: $0, max: max($0, limits.upperBound), for: screen) }),
                    in: ScreenWidgets.cellRange, step: step) {
                Text("Mín. \(limits.lowerBound) pt").monospacedDigit()
            }
            .fixedSize()
            Stepper(value: Binding(get: { limits.upperBound },
                                   set: { model.setCellLimits(min: min($0, limits.lowerBound), max: $0, for: screen) }),
                    in: ScreenWidgets.cellRange, step: step) {
                Text("Máx. \(limits.upperBound) pt").monospacedDigit()
            }
            .fixedSize()
            if layer.cellMin != nil || layer.cellMax != nil {
                Button("Padrão") { model.setCellLimits(min: nil, max: nil, for: screen) }
                    .buttonStyle(.link)
            }
        }
        .disabled(layer.rows != nil)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func iconArea(layer: ScreenWidgets, grid: WidgetGrid?, screen: String) -> some View {
        HStack {
            Text("Espaço para os ícones da mesa")
            Spacer()
            Picker("Colunas", selection: Binding(get: { layer.iconColumns },
                                                 set: { model.setIconArea(columns: $0, rows: layer.iconRows, for: screen) })) {
                Text("Nenhum").tag(0)
                ForEach(1...ScreenWidgets.iconColumnsRange.upperBound, id: \.self) { Text("\($0) \($0 == 1 ? "coluna" : "colunas")").tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            if layer.iconColumns > 0 {
                Text("×").foregroundStyle(.secondary)
                Picker("Linhas", selection: Binding(get: { layer.iconRows ?? 0 },
                                                    set: { model.setIconArea(columns: layer.iconColumns, rows: $0 == 0 ? nil : $0, for: screen) })) {
                    ForEach(1...max(1, grid?.rows ?? ScreenWidgets.rowsRange.upperBound), id: \.self) {
                        Text("\($0) \($0 == 1 ? "linha" : "linhas")").tag($0)
                    }
                    Text("Altura toda").tag(0)
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .disabled(!model.desktopIcons)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func placementRow(_ item: WidgetPlacement, screen: String) -> some View {
        let file = model.libraryWidget(item.widget)
        let spec = model.specs[item.widget]
        let title = spec?.title ?? file?.title ?? item.widget
        let hasOptions = !model.optionSpecs(for: item.widget).isEmpty
        return HStack(spacing: 10) {
            Image(systemName: spec?.symbol ?? file?.symbol ?? "questionmark.square.dashed")
                .frame(width: 18)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if file == nil && spec == nil {
                    Text("Arquivo não encontrado (apagado ou renomeado)").font(.caption).foregroundStyle(.red)
                } else if let error = file?.error {
                    Text(error.text).font(.caption).foregroundStyle(.red).lineLimit(1)
                } else {
                    Text("\(item.w) × \(item.h) quadros · coluna \(item.x + 1), linha \(item.y + 1)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if hasOptions {
                Button("Opções…") {
                    editingOptions = OptionsTarget(id: item.id, screen: screen, widget: item.widget, title: title,
                                                   subtitle: String(localized: "\(item.w) × \(item.h) quadros", bundle: .ui), options: item.options)
                }
                .controlSize(.small)
            }
            Button(role: .destructive) {
                model.removeWidget(item.id, from: screen)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Remover da tela")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }

    /// Adiciona e, se o widget tem opções, já abre a tela de Opções da instância nova.
    private func add(_ widget: LibraryWidget, to screen: String) {
        guard let item = model.addWidget(widget.id, to: screen), !model.optionSpecs(for: widget.id).isEmpty else { return }
        editingOptions = OptionsTarget(id: item.id, screen: screen, widget: item.widget, title: widget.title,
                                       subtitle: String(localized: "\(item.w) × \(item.h) quadros", bundle: .ui), options: item.options)
    }

    private func addMenu(screen: String) -> some View {
        Menu {
            let files = model.library.filter { $0.compiled != nil }
            if files.isEmpty {
                Button("Abrir a Galeria de widgets") { model.pane = .gallery }
            } else {
                Section("Da biblioteca") {
                    ForEach(files) { widget in
                        Button { add(widget, to: screen) } label: {
                            Label(widget.title, systemImage: widget.symbol)
                        }
                    }
                }
            }
        } label: {
            Label("Adicionar widget", systemImage: "plus")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

}

// MARK: - Opções da instância

struct WidgetOptionsSheet: View {
    let title: String
    let manifest: WidgetManifest?
    let subtitle: String
    let specs: [WidgetOptionSpec]
    let onSave: ([String: WidgetOptionValue]?) -> Void
    /// Contas de Ajustes › Contas, para as opções com `account`.
    let accounts: [Account]
    /// Abre Ajustes › Contas (fecha esta janela antes).
    let onManageAccounts: (() -> Void)?
    /// Fecha a janela quando a tela não está num sheet (painel do modo de edição); nil = dismiss do sheet.
    let onClose: (() -> Void)?
    @State private var values: [String: WidgetOptionValue]
    /// Campos secretos que estão à mostra (o olho).
    @State private var revealed: Set<String> = []
    /// Altura medida do conteúdo, para a janela ter o tamanho certo (rola acima de `maxContent`).
    @State private var contentHeight: CGFloat = 240
    @Environment(\.dismiss) private var dismiss

    private static let maxContent: CGFloat = 560

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }
    /// Largura dos controles que ficam ao lado do rótulo (escolhas, números, datas, contas).
    private static let controlWidth: CGFloat = 250

    init(title: String, manifest: WidgetManifest?, subtitle: String, chosen: [String: WidgetOptionValue]?,
         accounts: [Account] = [], onManageAccounts: (() -> Void)? = nil, onClose: (() -> Void)? = nil,
         onSave: @escaping ([String: WidgetOptionValue]?) -> Void) {
        self.title = title
        self.manifest = manifest
        self.subtitle = subtitle
        self.specs = manifest?.options ?? []
        self.accounts = accounts
        self.onManageAccounts = onManageAccounts
        self.onClose = onClose
        self.onSave = onSave
        _values = State(initialValue: Dictionary(uniqueKeysWithValues: (manifest?.options ?? []).map { ($0.key, $0.resolve(chosen?[$0.key])) }))
    }

    /// Seções na ordem em que o grupo aparece pela primeira vez; campos sem grupo vão para a primeira, sem título.
    private var sections: [(title: String?, specs: [WidgetOptionSpec])] {
        var order: [String?] = []
        var byGroup: [String?: [WidgetOptionSpec]] = [:]
        for spec in specs {
            let group = spec.group
            if byGroup[group] == nil { order.append(group) }
            byGroup[group, default: []].append(spec)
        }
        return order.map { ($0, byGroup[$0] ?? []) }
    }

    private var missing: [WidgetOptionSpec] { specs.filter { $0.isMissing(values[$0.key]) } }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: 6) {
                            if let title = section.title {
                                Text(title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 4)
                            }
                            VStack(spacing: 0) {
                                ForEach(Array(section.specs.enumerated()), id: \.element.key) { index, spec in
                                    if index > 0 { Divider().padding(.leading, 14) }
                                    field(spec)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(nsColor: .separatorColor)))
                        }
                    }
                }
                .padding(20)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: OptionsHeightKey.self, value: proxy.size.height)
                })
            }
            .frame(height: min(contentHeight, Self.maxContent))
            .onPreferenceChange(OptionsHeightKey.self) { contentHeight = $0 }
            Divider()
            footer
        }
        .frame(width: 560)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: manifest?.icon ?? "square.dashed")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(LinearGradient(colors: [.accentColor, .accentColor.opacity(0.7)], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.weight(.semibold))
                let detail = [manifest?.description ?? "", subtitle].filter { !$0.isEmpty }.joined(separator: " · ")
                if !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                AuthorLabel(author: manifest?.author, github: manifest?.github)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Restaurar padrões") {
                values = Dictionary(uniqueKeysWithValues: specs.map { ($0.key, $0.default) })
            }
            if let first = missing.first {
                Label(String(localized: "Preencha \(first.label)", bundle: .ui), systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button("Cancelar") { close() }.keyboardShortcut(.cancelAction)
            Button("Salvar") {
                let resolved = Dictionary(uniqueKeysWithValues: specs.map { ($0.key, $0.resolve(values[$0.key])) })
                let defaults = Dictionary(uniqueKeysWithValues: specs.map { ($0.key, $0.default) })
                onSave(resolved == defaults ? nil : resolved)
                close()
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!missing.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    /// Rótulo e controle na mesma linha: o rótulo à esquerda, o controle encostado à direita.
    private func inline<Control: View>(_ spec: WidgetOptionSpec, @ViewBuilder control: () -> Control) -> some View {
        HStack(alignment: .center, spacing: 16) {
            label(spec)
            Spacer(minLength: 0)
            control()
        }
    }

    /// Rótulo e ajuda em cima, campo na largura toda embaixo (textos, chaves, endereços).
    private func stacked<Control: View>(_ spec: WidgetOptionSpec, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            label(spec)
            control()
        }
    }

    /// Rótulo com a ajuda embaixo e o asterisco dos obrigatórios.
    private func label(_ spec: WidgetOptionSpec) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 2) {
                Text(spec.label)
                if spec.isRequired { Text(verbatim: "*").foregroundStyle(.red) }
            }
            if let help = spec.help {
                Text(help).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func string(_ key: String) -> Binding<String> {
        Binding(get: { values[key]?.string ?? "" }, set: { values[key] = .string($0) })
    }

    @ViewBuilder
    private func field(_ spec: WidgetOptionSpec) -> some View {
        switch spec.type {
        case .text:
            if let service = spec.accountService {
                accountField(spec, service: service)
            } else {
                textField(spec)
            }
        case .number:
            let number = Binding<Double>(get: { values[spec.key]?.number ?? 0 }, set: { values[spec.key] = .number($0) })
            inline(spec) {
                HStack(spacing: 6) {
                    TextField(spec.label, value: number, format: .number)
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 72)
                    if let unit = spec.unit { Text(unit).foregroundStyle(.secondary) }
                    Stepper(spec.label, value: number, in: (spec.min ?? -1e9)...(spec.max ?? 1e9), step: spec.step ?? 1).labelsHidden()
                }
            }
        case .toggle:
            inline(spec) {
                Toggle(spec.label, isOn: Binding(get: { values[spec.key]?.bool ?? false }, set: { values[spec.key] = .bool($0) }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
        case .choice:
            let choices = spec.choices ?? []
            if Self.fitsSegmented(choices) {
                inline(spec) {
                    Picker(spec.label, selection: string(spec.key)) {
                        ForEach(choices, id: \.value) { Text($0.label).tag($0.value) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: Self.controlWidth)
                }
            } else {
                inline(spec) {
                    Picker(spec.label, selection: string(spec.key)) {
                        ForEach(choices, id: \.value) { Text($0.label).tag($0.value) }
                    }
                    .labelsHidden()
                    .frame(width: Self.controlWidth)
                }
            }
        case .date:
            inline(spec) {
                DatePicker(spec.label, selection: Binding(get: { Self.date(values[spec.key]?.string) },
                                                          set: { values[spec.key] = .string(Self.dayFormatter.string(from: $0)) }),
                           displayedComponents: .date)
                    .labelsHidden()
                    .fixedSize()
            }
        case .color:
            inline(spec) {
                ColorPicker(spec.label, selection: Binding(get: { Self.color(values[spec.key]?.string) },
                                                           set: { values[spec.key] = .string(Self.hex($0)) }),
                            supportsOpacity: false)
                    .labelsHidden()
            }
        }
    }

    @ViewBuilder
    private func textField(_ spec: WidgetOptionSpec) -> some View {
        // Sem exemplo, o campo fica vazio (sem repetir o rótulo como texto apagado).
        let prompt = Text(spec.placeholder ?? "")
        let missing = spec.isMissing(values[spec.key])
        if spec.isTime {
            inline(spec) {
                DatePicker(spec.label, selection: Binding(get: { Self.time(values[spec.key]?.string) },
                                                          set: { values[spec.key] = .string(Self.timeFormatter.string(from: $0)) }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .fixedSize()
            }
        } else if spec.isMultiline {
            stacked(spec) {
                TextField(spec.label, text: string(spec.key), prompt: prompt, axis: .vertical)
                    .labelsHidden()
                    .lineLimit(3...6)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.leading)
            }
        } else {
            stacked(spec) {
                HStack(spacing: 6) {
                    Group {
                        if spec.isSecret && !revealed.contains(spec.key) {
                            SecureField(spec.label, text: string(spec.key), prompt: prompt)
                        } else {
                            TextField(spec.label, text: string(spec.key), prompt: prompt)
                        }
                    }
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.leading)
                    .font(spec.isSecret ? .system(.body, design: .monospaced) : .body)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(missing ? Color.red.opacity(0.7) : .clear))
                    .frame(maxWidth: .infinity)
                    if spec.isSecret {
                        Button {
                            if revealed.contains(spec.key) { revealed.remove(spec.key) } else { revealed.insert(spec.key) }
                        } label: {
                            Image(systemName: revealed.contains(spec.key) ? "eye.slash" : "eye")
                                .frame(width: 20)
                        }
                        .buttonStyle(.borderless)
                        .help(revealed.contains(spec.key) ? String(localized: "Esconder", bundle: .ui) : String(localized: "Mostrar", bundle: .ui))
                    }
                }
            }
        }
    }

    /// Escolha de uma conta do serviço (Ajustes › Contas). "Nenhuma" deixa o widget usar os próprios campos.
    private func accountField(_ spec: WidgetOptionSpec, service: AccountService) -> some View {
        let options = accounts.filter { $0.service == service }
        let selected = values[spec.key]?.string ?? ""
        let missingAccount = !selected.isEmpty && !options.contains { $0.id == selected }
        return inline(spec) {
            HStack(spacing: 8) {
                Picker(spec.label, selection: string(spec.key)) {
                    Text("Nenhuma").tag("")
                    if missingAccount { Text("Conta apagada").tag(selected) }
                    ForEach(options) { Text($0.name).tag($0.id) }
                }
                .labelsHidden()
                .frame(maxWidth: Self.controlWidth - 70)
                if let onManageAccounts {
                    Button("Contas…") {
                        close()
                        onManageAccounts()
                    }
                    .help(String(localized: "Abrir Ajustes › Contas", bundle: .ui))
                }
            }
        }
    }

    /// Até 4 escolhas curtas viram botões lado a lado.
    static func fitsSegmented(_ choices: [WidgetOptionSpec.Choice]) -> Bool {
        (2...4).contains(choices.count) && choices.reduce(0) { $0 + $1.label.count } <= 32
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static func time(_ text: String?) -> Date {
        text.flatMap { timeFormatter.date(from: $0) } ?? timeFormatter.date(from: "09:00")!
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func date(_ text: String?) -> Date {
        text.flatMap { dayFormatter.date(from: $0) } ?? Date()
    }

    /// "#rgb" ou "#rrggbb" → Color (sRGB).
    private static func color(_ text: String?) -> Color {
        var hex = (text ?? "#ffffff").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return .white }
        return Color(.sRGB, red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255, blue: Double(value & 0xff) / 255)
    }

    private static func hex(_ color: Color) -> String {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return "#ffffff" }
        let channel = { (v: CGFloat) in Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", channel(rgb.redComponent), channel(rgb.greenComponent), channel(rgb.blueComponent))
    }
}

/// Altura do conteúdo da tela de Opções, medida para a janela não sobrar nem faltar.
private struct OptionsHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Miniatura da tela: a grade, o espaço dos ícones da mesa e cada widget no lugar e no tamanho dele.
private struct ScreenMap: View {
    let grid: WidgetGrid
    let items: [WidgetPlacement]
    let iconsVisible: Bool
    let describe: (WidgetPlacement) -> (String, String)

    var body: some View {
        GeometryReader { geo in
            let columns = CGFloat(max(grid.columns, 1))
            let rows = CGFloat(max(grid.rows, 1))
            let cell = min(geo.size.width / columns, geo.size.height / rows)
            let size = CGSize(width: cell * columns, height: cell * rows)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [Color(red: 0.18, green: 0.36, blue: 0.6), Color(red: 0.45, green: 0.62, blue: 0.8)],
                                         startPoint: .top, endPoint: .bottom))
                Path { path in
                    for c in 1..<Int(columns) { path.move(to: CGPoint(x: CGFloat(c) * cell, y: 0)); path.addLine(to: CGPoint(x: CGFloat(c) * cell, y: size.height)) }
                    for r in 1..<Int(rows) { path.move(to: CGPoint(x: 0, y: CGFloat(r) * cell)); path.addLine(to: CGPoint(x: size.width, y: CGFloat(r) * cell)) }
                }
                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
                if iconsVisible, let reserved = grid.reserved {
                    block(reserved, cell: cell) {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Color.white.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                            .overlay(Image(systemName: "doc.on.doc").font(.caption2).foregroundStyle(.white.opacity(0.7)))
                    }
                    .help("Espaço dos ícones da mesa")
                }
                ForEach(items) { item in
                    let (title, symbol) = describe(item)
                    block(item, cell: cell) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.black.opacity(0.35))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.35)))
                            .overlay {
                                VStack(spacing: 2) {
                                    Image(systemName: symbol).font(.system(size: max(8, min(cell * 0.45, 14))))
                                    if CGFloat(item.w) * cell > 54 && CGFloat(item.h) * cell > 30 {
                                        Text(verbatim: title).font(.system(size: 9)).lineLimit(1)
                                    }
                                }
                                .foregroundStyle(.white)
                                .padding(2)
                            }
                    }
                    .help("\(title) · \(item.w) × \(item.h)")
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func block<Content: View>(_ item: WidgetPlacement, cell: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(1.5)
            .frame(width: CGFloat(item.w) * cell, height: CGFloat(item.h) * cell)
            .offset(x: CGFloat(item.x) * cell, y: CGFloat(item.y) * cell)
    }
}
