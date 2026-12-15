import DeskWebCore
import SwiftUI

extension ProfileColor {
    var color: Color {
        switch self {
        case .blue: return .blue
        case .green: return .green
        case .orange: return .orange
        case .red: return .red
        case .purple: return .purple
        case .pink: return .pink
        case .teal: return .teal
        case .gray: return .gray
        }
    }

    var nsColor: NSColor {
        switch self {
        case .blue: return .systemBlue
        case .green: return .systemGreen
        case .orange: return .systemOrange
        case .red: return .systemRed
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .teal: return .systemTeal
        case .gray: return .systemGray
        }
    }
}

/// Quadradinho colorido com o símbolo do perfil.
struct ProfileIcon: View {
    let symbol: ProfileSymbol
    let color: ProfileColor
    var size: CGFloat = 26

    init(_ profile: Profile, size: CGFloat = 26) {
        self.symbol = profile.symbol
        self.color = profile.color
        self.size = size
    }

    init(symbol: ProfileSymbol, color: ProfileColor, size: CGFloat = 26) {
        self.symbol = symbol
        self.color = color
        self.size = size
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(color.color.gradient)
            .frame(width: size, height: size)
            .overlay(Image(systemName: symbol.systemName).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(.white))
    }
}

extension Profile {
    /// "Céu ao vivo · 3 widgets · 1 URL"
    var summary: String {
        var parts = [page.template.title]
        let widgets = widgetCount
        parts.append(widgets == 0 ? String(localized: "sem widgets", bundle: .ui)
                     : widgets == 1 ? String(localized: "1 widget", bundle: .ui) : String(localized: "\(widgets) widgets", bundle: .ui))
        let urls = urlCount
        if urls > 0 { parts.append(urls == 1 ? String(localized: "1 URL", bundle: .ui) : String(localized: "\(urls) URLs", bundle: .ui)) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Ajustes › Perfis

struct ProfilesPane: View {
    @ObservedObject var model: SettingsModel
    @State private var selected: String?
    @State private var creating = false
    @State private var pendingDelete: Profile?
    @State private var nameDraft = ""

    private var current: Profile? {
        model.profile(selected ?? model.activeProfile) ?? model.profiles.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Cada perfil guarda a página padrão, os widgets e as URLs de cada tela. Trocar de perfil muda as telas na hora. Idioma, Energia e Monitoramento valem para todos os perfis; os arquivos de widget também são de todos.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    SectionTitle(text: "Perfis")
                    Spacer()
                    Button { creating = true } label: { Label("Novo perfil…", systemImage: "plus") }
                    Button { duplicate() } label: { Label("Duplicar", systemImage: "plus.square.on.square") }
                        .disabled(current == nil)
                    Button(role: .destructive) { pendingDelete = current } label: { Label("Apagar", systemImage: "trash") }
                        .disabled(current?.isDefault ?? true)
                }
                .controlSize(.small)
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(model.profiles.enumerated()), id: \.element.id) { index, profile in
                            if index > 0 { Divider() }
                            row(profile)
                        }
                    }
                }
            }

            if let profile = current {
                detail(profile)
            }

            ProfileAutomationSection(model: model, automation: model.automation, wifi: model.automation.wifi,
                                     agenda: model.agendaMonitor)
        }
        .onAppear { nameDraft = current?.name ?? "" }
        .onChange(of: current?.id) { _ in nameDraft = current?.name ?? "" }
        .sheet(isPresented: $creating) {
            NewProfileSheet(model: model) { created in selected = created.id }
        }
        .alert(pendingDelete.map { String(localized: "Apagar o perfil “\($0.name)”?", bundle: .ui) } ?? "",
               isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
               presenting: pendingDelete) { profile in
            Button("Apagar", role: .destructive) {
                model.deleteProfile(profile.id)
                selected = nil
            }
            Button("Cancelar", role: .cancel) {}
        } message: { profile in
            Text(profile.id == model.activeProfile
                 ? "A página, os widgets e as URLs dele somem. Ele está ativo: as telas voltam para o Padrão."
                 : "A página, os widgets e as URLs dele somem. Os arquivos de widget continuam na biblioteca.")
        }
    }

    private func row(_ profile: Profile) -> some View {
        let isSelected = profile.id == current?.id
        return HStack(spacing: 12) {
            ProfileIcon(profile)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: profile.name).fontWeight(.semibold)
                Text(verbatim: profile.summary).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if profile.id == model.activeProfile {
                Label("Ativo", systemImage: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.green.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
            } else {
                Button("Ativar") { model.activateProfile(profile.id) }.controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { selected = profile.id }
    }

    private func detail(_ profile: Profile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(verbatim: profile.name)
            Card {
                VStack(spacing: 0) {
                    line("Nome") {
                        TextField("Nome", text: $nameDraft)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 260)
                            .onSubmit { model.updateProfile(profile.id, name: nameDraft) }
                        if nameDraft != profile.name {
                            Button("Renomear") { model.updateProfile(profile.id, name: nameDraft) }.controlSize(.small)
                        }
                    }
                    Divider()
                    line("Ícone e cor") {
                        SymbolPicker(selection: Binding(get: { profile.symbol }, set: { model.updateProfile(profile.id, symbol: $0) }),
                                     color: profile.color)
                        Divider().frame(height: 18)
                        ColorPickerRow(selection: Binding(get: { profile.color }, set: { model.updateProfile(profile.id, color: $0) }))
                    }
                    Divider()
                    contents("Papéis de parede", profile.page.wallpaperId ?? String(localized: "Nenhum", bundle: .ui), pane: .wallpapers, profile: profile)
                    Divider()
                    contents("Widgets", widgetsText(profile), pane: .widgets, profile: profile)
                    Divider()
                    contents("Telas e URLs", urlsText(profile), pane: .screens, profile: profile)
                    Divider()
                    MeetingSettingsLine(model: model, agenda: model.agendaMonitor, profile: profile)
                }
            }
            Text("“Editar” abre a seção já neste perfil, sem ativá-lo. O Padrão não pode ser apagado; apagar o perfil ativo volta para o Padrão.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    private func line<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 130, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func contents(_ title: LocalizedStringKey, _ value: String, pane: SettingsPane, profile: Profile) -> some View {
        line(title) {
            Text(verbatim: value).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Editar") {
                model.editProfile(profile.id)
                model.pane = pane
            }
            .controlSize(.small)
            .disabled(model.hasChanges && model.editingProfile != profile.id)
        }
    }

    private func widgetsText(_ profile: Profile) -> String {
        let names = Dictionary(uniqueKeysWithValues: model.connected.map { ($0.id, $0.name) })
        let parts = profile.widgets.compactMap { id, layer -> String? in
            guard !layer.widgets.isEmpty else { return nil }
            return "\(names[id] ?? id): \(layer.widgets.count)"
        }
        return parts.isEmpty ? String(localized: "Nenhum widget", bundle: .ui) : parts.sorted().joined(separator: " · ")
    }

    private func urlsText(_ profile: Profile) -> String {
        if profile.urlCount == 0 { return String(localized: "Sem URL: as telas usam a página padrão", bundle: .ui) }
        var parts: [String] = []
        if let url = profile.defaultURL { parts.append(String(localized: "Padrão: \(url)", bundle: .ui)) }
        if !profile.urls.isEmpty {
            parts.append(profile.urls.count == 1 ? String(localized: "1 tela com URL própria", bundle: .ui)
                         : String(localized: "\(profile.urls.count) telas com URL própria", bundle: .ui))
        }
        return parts.joined(separator: " · ")
    }

    private func duplicate() {
        guard let source = current else { return }
        let copy = model.createProfile(name: String(localized: "\(source.name) (cópia)", bundle: .ui), symbol: source.symbol,
                                       color: source.color, copying: source.id, activate: false)
        selected = copy.id
    }
}

struct SymbolPicker: View {
    @Binding var selection: ProfileSymbol
    let color: ProfileColor

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ProfileSymbol.allCases) { symbol in
                Button { selection = symbol } label: {
                    ProfileIcon(symbol: symbol, color: symbol == selection ? color : .gray, size: 22)
                        .opacity(symbol == selection ? 1 : 0.55)
                }
                .buttonStyle(.plain)
                .help(symbol.rawValue)
            }
        }
    }
}

struct ColorPickerRow: View {
    @Binding var selection: ProfileColor

    var body: some View {
        HStack(spacing: 7) {
            ForEach(ProfileColor.allCases) { color in
                Button { selection = color } label: {
                    Circle()
                        .fill(color.color)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().strokeBorder(Color.primary, lineWidth: color == selection ? 2 : 0).padding(-3))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Novo perfil

struct NewProfileSheet: View {
    @ObservedObject var model: SettingsModel
    let onCreate: (Profile) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var symbol: ProfileSymbol = .briefcase
    @State private var color: ProfileColor = .blue
    @State private var start: Start = .copyActive
    @State private var source: String = ""
    @State private var activate = true

    enum Start: Hashable { case copyActive, blank, copyOther }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ProfileIcon(symbol: symbol, color: color, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Novo perfil").font(.title3.weight(.semibold))
                    Text("Página, widgets e URLs próprios, que trocam juntos.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    Text("Nome").gridColumnAlignment(.trailing)
                    TextField("Nome", text: $name, prompt: Text("Trabalho, Pessoal, Foco…"))
                        .textFieldStyle(.roundedBorder)
                }
                GridRow {
                    Text("Ícone")
                    SymbolPicker(selection: $symbol, color: color)
                }
                GridRow {
                    Text("Cor")
                    ColorPickerRow(selection: $color)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Começar de").font(.callout.weight(.semibold))
                Picker("Começar de", selection: $start) {
                    Text("Uma cópia do perfil ativo (\(model.profile(model.activeProfile)?.name ?? ""))").tag(Start.copyActive)
                    Text("Em branco: Céu ao vivo, sem widgets e sem URLs").tag(Start.blank)
                    Text("Uma cópia de outro perfil").tag(Start.copyOther)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                if start == .copyOther {
                    Picker("Perfil", selection: $source) {
                        ForEach(model.profiles) { Text(verbatim: $0.name).tag($0.id) }
                    }
                    .fixedSize()
                    .padding(.leading, 20)
                }
            }
            Divider()
            Toggle("Ativar ao criar", isOn: $activate)
            HStack {
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.large)
                Button("Criar perfil") {
                    let from: String? = switch start {
                    case .copyActive: model.activeProfile
                    case .blank: nil
                    case .copyOther: source
                    }
                    onCreate(model.createProfile(name: name, symbol: symbol, color: color, copying: from, activate: activate))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { source = model.activeProfile }
    }
}

// MARK: - Peças nas outras seções

/// No alto de Página padrão, Widgets e Telas e URLs: qual perfil está sendo editado, com troca.
struct ProfileBanner: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if let profile = model.profile(model.editingProfile) {
            HStack(spacing: 10) {
                ProfileIcon(profile, size: 22)
                Group {
                    if model.isEditingActiveProfile {
                        Text("Você está editando o perfil **\(profile.name)**, que está ativo. Os outros perfis não mudam.")
                    } else {
                        Text("Você está editando o perfil **\(profile.name)**, que não está ativo: as telas só mudam ao ativá-lo.")
                    }
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if !model.isEditingActiveProfile {
                    Button("Ativar \(profile.name)") { model.activateProfile(profile.id) }.controlSize(.small)
                }
                Menu("Trocar") {
                    ForEach(model.profiles) { other in
                        Button { model.editProfile(other.id) } label: {
                            Label(other.name, systemImage: other.id == model.editingProfile ? "checkmark" : other.symbol.systemName)
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(model.hasChanges)
                .help(model.hasChanges ? "Salve ou reverta as alterações antes de trocar de perfil." : "Editar outro perfil sem ativá-lo")
            }
            .padding(10)
            .background(profile.color.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(profile.color.color.opacity(0.35)))
        }
    }
}

/// No alto da barra lateral: o perfil ativo, com troca rápida.
struct ActiveProfileMenu: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if let active = model.profile(model.activeProfile) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Perfil ativo").font(.caption2.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                Menu {
                    ForEach(model.profiles) { profile in
                        Button { model.activateProfile(profile.id) } label: {
                            Label(profile.name, systemImage: profile.id == model.activeProfile ? "checkmark" : profile.symbol.systemName)
                        }
                    }
                    Divider()
                    Button("Editar perfis…") { model.pane = .profiles }
                } label: {
                    HStack(spacing: 8) {
                        ProfileIcon(active, size: 20)
                        Text(verbatim: active.name).fontWeight(.semibold).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
            }
        }
    }
}
