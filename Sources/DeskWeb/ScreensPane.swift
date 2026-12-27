import DeskWebCore
import SwiftUI

struct ScreensPane: View {
    @ObservedObject var model: SettingsModel
    @State private var selected: String?

    private var current: String? {
        model.connected.contains { $0.id == selected } ? selected : model.connected.first?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionTitle(text: "Telas conectadas")
                    Spacer()
                    Button { model.identifyScreens() } label: { Label("Identificar", systemImage: "number.square") }
                        .controlSize(.small)
                        .help("Mostra o número e o nome em cada tela por alguns segundos.")
                }
                Card { MonitorMap(model: model, selected: current) { selected = $0 } }
                ForEach($model.connected) { $row in
                    if row.id == current {
                        Card {
                            ScreenRow(model: model, row: $row, meta: model.meta(for: row.id), actionTitle: "Recarregar", actionSymbol: "arrow.clockwise") {
                                model.reloadScreen(id: row.id)
                            }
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
                            ScreenRow(model: model, row: $row, meta: String(localized: "Desconectada", bundle: .ui),
                                      actionTitle: "Esquecer", actionSymbol: "trash") {
                                model.forget(id: row.id)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Site padrão")
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Aparece em toda tela sem escolha própria, inclusive telas novas").fontWeight(.medium)
                        URLField(text: $model.defaultURL, prompt: "Vazio = papel de parede", error: model.defaultError)
                        Text("Aceita https://site.com, site.com, localhost:5173 ou ~/pasta/pagina.html.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                }
            }
        }
    }
}

/// Os monitores no tamanho e na posição em que estão na mesa.
private struct MonitorMap: View {
    @ObservedObject var model: SettingsModel
    let selected: String?
    let onSelect: (String) -> Void

    var body: some View {
        GeometryReader { box in
            let all = model.connected.map(\.frame).reduce(CGRect.null) { $0.union($1) }
            let scale = min(box.size.width / max(all.width, 1), box.size.height / max(all.height, 1))
            let left = (box.size.width - all.width * scale) / 2
            let top = (box.size.height - all.height * scale) / 2
            ForEach(Array(model.connected.enumerated()), id: \.element.id) { offset, row in
                MonitorTile(model: model, row: row, number: offset + 1, isSelected: row.id == selected) { onSelect(row.id) }
                    .frame(width: max(row.frame.width * scale - 6, 1), height: max(row.frame.height * scale - 6, 1))
                    // No macOS o y cresce para cima.
                    .position(x: left + (row.frame.midX - all.minX) * scale, y: top + (all.maxY - row.frame.midY) * scale)
            }
        }
        .frame(height: 190)
        .padding(14)
    }
}

private struct MonitorTile: View {
    @ObservedObject var model: SettingsModel
    let row: SettingsModel.ScreenRow
    let number: Int
    let isSelected: Bool
    let action: () -> Void

    private var profile: Profile? { model.profile(row.profile.isEmpty ? model.activeProfile : row.profile) }

    var body: some View {
        let color = profile?.color.color ?? .gray
        Button(action: action) {
            VStack(spacing: 3) {
                Text(verbatim: "\(number)").font(.title2.weight(.semibold))
                Text(verbatim: row.title).font(.callout.weight(.medium)).lineLimit(1)
                if let profile { Text(verbatim: profile.name).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(color.opacity(isSelected ? 0.28 : 0.12), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isSelected ? Color.accentColor : color.opacity(0.5), lineWidth: isSelected ? 2.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(number), \(row.title), \(profile?.name ?? "")"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ScreenRow: View {
    @ObservedObject var model: SettingsModel
    @Binding var row: SettingsModel.ScreenRow
    let meta: String
    let actionTitle: LocalizedStringKey
    let actionSymbol: String
    let action: () -> Void

    /// O perfil fixo da tela, quando as opções abaixo (do perfil em edição) não valem para ela.
    private var otherProfile: Profile? {
        row.profile.isEmpty || row.profile == model.editingProfile ? nil : model.profile(row.profile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(verbatim: row.title).fontWeight(.semibold)
                if !meta.isEmpty {
                    Text(verbatim: meta)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
                Spacer()
                Button(action: action) { Label(actionTitle, systemImage: actionSymbol) }
                    .controlSize(.small)
            }
            .help(row.id)
            HStack {
                Text("Apelido")
                Spacer()
                TextField("Apelido", text: $row.alias, prompt: Text(verbatim: row.name))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .frame(maxWidth: 260)
            }
            Picker("Perfil desta tela", selection: $row.profile) {
                Text("Seguir o perfil ativo").tag("")
                Divider()
                ForEach(model.profiles) { Text(verbatim: $0.name).tag($0.id) }
            }
            if let otherProfile {
                HStack {
                    Text("O que ela mostra vem do perfil “\(otherProfile.name)”.").foregroundStyle(.secondary)
                    Spacer()
                    Button(model.hasChanges ? "Salvar e editar esse perfil" : "Editar esse perfil") {
                        if model.hasChanges { model.save() }
                        model.editProfile(otherProfile.id)
                    }
                    .controlSize(.small)
                }
            } else {
                content
            }
            if row.desks.count > 1 || row.desks.contains(where: { !$0.profile.isEmpty }) { desks }
        }
        .padding(14)
    }

    @ViewBuilder private var desks: some View {
        Divider()
        VStack(alignment: .leading, spacing: 2) {
            Text("Mesas desta tela").fontWeight(.medium)
            Text("Todas mostram o mesmo que a tela. Escolha um perfil só para a mesa que deve ser diferente.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        ForEach($row.desks) { $desk in
            HStack {
                Picker(selection: $desk.profile) {
                    Text("Igual à tela").tag("")
                    Divider()
                    ForEach(model.profiles) { Text(verbatim: $0.name).tag($0.id) }
                } label: {
                    Text("Mesa \(desk.index)")
                }
                if !desk.profile.isEmpty {
                    Button("Editar widgets…") {
                        if model.hasChanges { model.save() }
                        model.editProfile(desk.profile)
                        model.pane = .widgets
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        Picker("O que ela mostra", selection: $row.content.kind) {
            Text("Papel de parede").tag(ScreenContent.Kind.wallpaper)
            Text("Fotos e vídeos").tag(ScreenContent.Kind.media)
            Text("Site").tag(ScreenContent.Kind.site)
            Text("Nada").tag(ScreenContent.Kind.nothing)
        }
        .pickerStyle(.segmented)
        switch row.content.kind {
        case .wallpaper:
            HStack {
                Text("O papel de parede do perfil, com os widgets.").foregroundStyle(.secondary)
                Spacer()
                Button("Escolher papel de parede…") { model.pane = .wallpapers }.controlSize(.small)
            }
        case .media:
            MediaField(label: String(localized: "Só nesta tela, com os widgets por cima", bundle: .ui), paths: $row.content.media)
        case .site:
            URLField(text: $row.url, prompt: "Usa o site padrão", error: row.error)
            if row.url.isEmpty, model.defaultURL.isEmpty {
                Text("Sem endereço, a tela continua no papel de parede.").font(.caption).foregroundStyle(.secondary)
            }
        case .nothing:
            Text("O DeskWeb não aparece nesta tela: fica o papel de parede do macOS.").foregroundStyle(.secondary)
        }
    }
}
