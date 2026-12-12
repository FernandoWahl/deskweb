import AppKit
import DeskWebCore
import SwiftUI

extension GalleryCategory {
    var title: String {
        switch self {
        case .mac: return String(localized: "Métricas do Mac", bundle: .ui)
        case .sky: return String(localized: "Clima e céu", bundle: .ui)
        case .time: return String(localized: "Tempo e datas", bundle: .ui)
        case .productivity: return String(localized: "Produtividade", bundle: .ui)
        }
    }

    var color: Color {
        switch self {
        case .mac: return .blue
        case .sky: return .orange
        case .time: return .purple
        case .productivity: return .teal
        }
    }
}

/// Ajustes › Galeria de widgets: instalar e atualizar os widgets da pasta `gallery/` do repositório.
struct GalleryPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var gallery: GalleryService

    @State private var query = ""
    @State private var category: GalleryCategory?
    @State private var installedOnly = false
    @State private var detail: GalleryEntry?
    @State private var conflict: GalleryEntry?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Widgets prontos para instalar. Instalar copia o arquivo para a sua biblioteca, onde ele aparece em Widgets para pôr nas telas. Valem para todos os perfis.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !gallery.updates.isEmpty { updatesBanner }
            if let message {
                Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            filters
            content
            footer
        }
        .onAppear {
            if gallery.entries.isEmpty || gallery.lastUpdated.map({ Date().timeIntervalSince($0) > 10 * 60 }) ?? true { gallery.refresh() }
            openFocus()
        }
        .onChange(of: model.galleryFocus) { _ in openFocus() }
        .onChange(of: gallery.entries) { _ in openFocus() }
        .sheet(item: $detail) { entry in
            GalleryDetail(gallery: gallery, entry: entry, update: { update(entry) }, install: { install(entry) },
                          placeOnScreens: { detail = nil; model.pane = .widgets })
        }
        .confirmationDialog(conflictTitle, isPresented: Binding(get: { conflict != nil }, set: { if !$0 { conflict = nil } }),
                            titleVisibility: .visible, presenting: conflict) { entry in
            Button("Guardar a minha como cópia e atualizar") { run(entry) { gallery.updateKeepingCopy(entry, completion: $0) } }
            Button("Atualizar e descartar as minhas mudanças", role: .destructive) { run(entry) { gallery.install(entry, completion: $0) } }
            Button("Manter a minha e não avisar desta versão") { gallery.skip(entry) }
            Button("Cancelar", role: .cancel) {}
        } message: { entry in
            Text("A versão \(entry.version) da galeria substitui o arquivo, e as suas mudanças se perdem. As telas que usam o widget continuam com ele, no mesmo lugar e com as mesmas opções.")
        }
    }

    private var conflictTitle: String {
        conflict.map { String(localized: "Você mudou o arquivo do widget \($0.name)", bundle: .ui) } ?? ""
    }

    // MARK: Partes

    private var updatesBanner: some View {
        let names = gallery.updates.map(\.name).formatted(.list(type: .and))
        return HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.orange)
            Text(gallery.updates.count == 1
                 ? String(localized: "1 widget instalado tem versão nova: \(names).", bundle: .ui)
                 : String(localized: "\(gallery.updates.count) widgets instalados têm versão nova: \(names).", bundle: .ui))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Atualizar todos") { gallery.updates.forEach(update) }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(10)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.3)))
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Buscar widgets", text: $query)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 260)
            HStack(spacing: 6) {
                chip(String(localized: "Todos (\(gallery.entries.count))", bundle: .ui), selected: category == nil && !installedOnly) {
                    category = nil; installedOnly = false
                }
                ForEach(GalleryCategory.allCases, id: \.self) { item in
                    chip(item.title, selected: category == item) { category = item; installedOnly = false }
                }
                chip(String(localized: "Instalados", bundle: .ui), selected: installedOnly) { installedOnly = true; category = nil }
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(selected ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var content: some View {
        let list = GalleryPolicy.filter(gallery.entries, category: category, installedOnly: installedOnly, query: query, status: gallery.status)
        if gallery.entries.isEmpty {
            HStack(spacing: 8) {
                if gallery.loading { ProgressView().controlSize(.small) }
                Text(gallery.loading ? "Buscando a galeria…" : "A galeria não carregou. Veja a conexão e tente de novo.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 160)
        } else if list.isEmpty {
            Text("Nenhum widget com esse filtro.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3), spacing: 10) {
                ForEach(list) { entry in
                    GalleryCard(entry: entry, status: gallery.status(entry), busy: gallery.busy.contains(entry.id),
                                open: { detail = entry }, install: { install(entry) }, update: { update(entry) })
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Image(systemName: "shippingbox").foregroundStyle(.tertiary)
            Group {
                if let error = gallery.fetchError {
                    Text("Não foi possível atualizar a lista: \(error)").foregroundStyle(.red)
                } else if let date = gallery.lastUpdated {
                    Text("Da pasta gallery do repositório \(UpdateChecker.repository) · atualizada \(date.formatted(.relative(presentation: .named)))")
                } else {
                    Text("Da pasta gallery do repositório \(UpdateChecker.repository)")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            Spacer()
            if gallery.loading { ProgressView().controlSize(.small) }
            Button { gallery.refresh() } label: { Label("Recarregar", systemImage: "arrow.clockwise") }
                .controlSize(.small)
                .disabled(gallery.loading)
        }
    }

    // MARK: Ações

    private func openFocus() {
        guard let id = model.galleryFocus, let entry = gallery.entry(id: id) else { return }
        model.galleryFocus = nil
        detail = entry
    }

    private func install(_ entry: GalleryEntry) {
        run(entry) { gallery.install(entry, completion: $0) }
    }

    /// Arquivo editado pela pessoa: pergunta antes de sobrescrever.
    private func update(_ entry: GalleryEntry) {
        if gallery.status(entry).isEdited {
            detail = nil
            conflict = entry
        } else {
            install(entry)
        }
    }

    private func run(_ entry: GalleryEntry, _ action: (@escaping (Result<URL, Error>) -> Void) -> Void) {
        let wasInstalled = gallery.status(entry).isInstalled
        action { result in
            switch result {
            case .success:
                message = wasInstalled
                    ? String(localized: "\(entry.name) atualizado para a versão \(entry.version).", bundle: .ui)
                    : String(localized: "\(entry.name) instalado. Ponha nas telas em Widgets.", bundle: .ui)
            case .failure(let error):
                message = String(localized: "Não foi possível instalar \(entry.name): \(GalleryService.describe(error))", bundle: .ui)
            }
        }
    }
}

/// Selos dos widgets da galeria.
struct GalleryBadge: View {
    let text: String
    let symbol: String
    let color: Color

    var body: some View {
        Label { Text(verbatim: text) } icon: { Image(systemName: symbol) }
            .labelStyle(.titleAndIcon)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: Capsule())
            .fixedSize()
    }

    static func installed() -> GalleryBadge { GalleryBadge(text: String(localized: "Instalado", bundle: .ui), symbol: "checkmark", color: .green) }
    static func update() -> GalleryBadge { GalleryBadge(text: String(localized: "Versão nova", bundle: .ui), symbol: "arrow.triangle.2.circlepath", color: .orange) }
    static func network() -> GalleryBadge { GalleryBadge(text: String(localized: "Usa a internet", bundle: .ui), symbol: "wifi", color: .cyan) }
}

private struct GalleryIcon: View {
    let entry: GalleryEntry
    var size: CGFloat = 34

    var body: some View {
        RoundedRectangle(cornerRadius: size / 4, style: .continuous)
            .fill(entry.category.color.gradient)
            .frame(width: size, height: size)
            .overlay(Image(systemName: entry.icon).font(.system(size: size * 0.48, weight: .medium)).foregroundStyle(.white))
    }
}

private struct GalleryCard: View {
    let entry: GalleryEntry
    let status: GalleryStatus
    let busy: Bool
    let open: () -> Void
    let install: () -> Void
    let update: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 10) {
                        GalleryIcon(entry: entry)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: entry.name).font(.callout.weight(.semibold)).lineLimit(1)
                            Text("\(entry.columns) × \(entry.rows) quadros")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Text(verbatim: entry.description)
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.8))
                        .lineLimit(2, reservesSpace: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ver detalhes")
            HStack(spacing: 4) {
                if status.hasUpdate { GalleryBadge.update() } else if status.isInstalled { GalleryBadge.installed() }
                if entry.network {
                    Image(systemName: "wifi")
                        .font(.caption)
                        .foregroundStyle(.cyan)
                        .help("Usa a internet")
                        .accessibilityLabel("Usa a internet")
                }
                Spacer(minLength: 4)
                action.fixedSize()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }

    @ViewBuilder private var action: some View {
        if busy {
            ProgressView().controlSize(.small)
        } else if status.hasUpdate {
            Button("Atualizar", action: update).buttonStyle(.borderedProminent).controlSize(.small)
        } else if !status.isInstalled {
            Button(action: install) { Label("Instalar", systemImage: "arrow.down.circle") }.controlSize(.small)
        }
    }
}

/// Folha com prévia, versão, o que mudou e as ações.
private struct GalleryDetail: View {
    @ObservedObject var gallery: GalleryService
    let entry: GalleryEntry
    let update: () -> Void
    let install: () -> Void
    let placeOnScreens: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var status: GalleryStatus { gallery.status(entry) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                GalleryIcon(entry: entry, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: entry.name).font(.title3.weight(.semibold))
                    HStack(spacing: 4) {
                        Text(verbatim: entry.category.title)
                        if entry.author != nil || entry.github != nil {
                            Text(verbatim: "·")
                            AuthorLabel(author: entry.author, github: entry.github)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                if status.hasUpdate {
                    GalleryBadge(text: String(localized: "Versão nova: \(entry.version)", bundle: .ui), symbol: "arrow.triangle.2.circlepath", color: .orange)
                } else if status.isInstalled {
                    GalleryBadge.installed()
                }
            }
            preview
            Text(verbatim: entry.description).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                row("Versão", versionText)
                if let changes = entry.changes, !changes.isEmpty { row("Novidades", changes) }
                row("Tamanho", String(localized: "\(entry.columns) × \(entry.rows) quadros", bundle: .ui))
                row("Internet", entry.network
                    ? String(localized: "Usa: busca dados na internet direto da página", bundle: .ui)
                    : String(localized: "Não usa", bundle: .ui))
                if status.isEdited { row("Arquivo", String(localized: "Você mudou o arquivo depois de instalar", bundle: .ui)) }
            }
            HStack {
                Button { NSWorkspace.shared.open(gallery.sourceURL(entry)) } label: { Label("Ver código", systemImage: "chevron.left.forwardslash.chevron.right") }
                    .buttonStyle(.link)
                Spacer()
                Button("Fechar") { dismiss() }.keyboardShortcut(.cancelAction)
                if status.isInstalled && !status.hasUpdate {
                    Button("Pôr nas telas…", action: placeOnScreens).keyboardShortcut(.defaultAction)
                } else if gallery.busy.contains(entry.id) {
                    ProgressView().controlSize(.small)
                } else if status.hasUpdate {
                    Button("Atualizar", action: update).keyboardShortcut(.defaultAction)
                } else {
                    Button("Instalar", action: install).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private var versionText: String {
        guard let install = gallery.installs.install(for: entry.id), status.isInstalled, install.version != entry.version else { return entry.version }
        return String(localized: "\(entry.version) · você tem a \(install.version)", bundle: .ui)
    }

    @ViewBuilder private var preview: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.14, green: 0.27, blue: 0.44), Color(red: 0.43, green: 0.58, blue: 0.76)], startPoint: .top, endPoint: .bottom)
            if let url = gallery.previewURL(entry) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit().padding(12)
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var placeholder: some View {
        Image(systemName: entry.icon).font(.system(size: 56, weight: .light)).foregroundStyle(.white.opacity(0.85))
    }

    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack(alignment: .top) {
                Text(label).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                Text(verbatim: value).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .font(.callout)
            .padding(.vertical, 6)
        }
    }
}
