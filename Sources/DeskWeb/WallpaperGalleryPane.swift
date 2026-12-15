import AppKit
import DeskWebCore
import SwiftUI

extension WallpaperCategory {
    var title: String {
        switch self {
        case .sky: return String(localized: "Céu ao vivo", bundle: .ui)
        case .clock: return String(localized: "Relógios", bundle: .ui)
        case .system: return String(localized: "Painéis", bundle: .ui)
        case .ambient: return String(localized: "Ambiente", bundle: .ui)
        }
    }
}

/// Ajustes › Papéis de parede: instalar da Galeria, selecionar o papel ativo e configurar suas opções dinâmicas.
struct WallpaperGalleryPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var gallery: WallpaperGalleryService

    @State private var query = ""
    @State private var category: WallpaperCategory?
    @State private var installedOnly = false
    @State private var conflict: WallpaperGalleryEntry?
    @State private var message: String?
    @State private var detail: WallpaperGalleryEntry?

    private var activeLibraryItem: LibraryWallpaper? {
        guard let id = model.page.wallpaperId else { return nil }
        return model.installedWallpapers.first { $0.id == id }
    }

    private var filteredEntries: [WallpaperGalleryEntry] {
        WallpaperGalleryPolicy.filter(gallery.entries, category: category, installedOnly: installedOnly, query: query) {
            gallery.status($0)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if !gallery.updates.isEmpty { updatesBanner }
            if let message {
                Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            if let active = activeLibraryItem, let compiled = active.compiled, !compiled.manifest.options.isEmpty {
                activeOptionsSection(active: active, manifest: compiled.manifest)
            }
            filters
            galleryGrid
            opacityCard
            footer
        }
        .onAppear {
            if gallery.entries.isEmpty || gallery.lastUpdated.map({ Date().timeIntervalSince($0) > 10 * 60 }) ?? true {
                gallery.refresh()
            }
        }
        .sheet(item: $detail) { entry in
            WallpaperDetailSheet(
                entry: entry,
                previewURL: gallery.previewURL(entry),
                status: gallery.status(entry),
                isActive: model.page.wallpaperId == entry.id,
                busy: gallery.busy.contains(entry.id),
                install: { install(entry) },
                update: { update(entry) },
                use: { model.selectWallpaper(id: entry.id); detail = nil }
            )
        }
        .confirmationDialog(
            conflict.map { String(localized: "Você mudou o arquivo de \($0.name)", bundle: .ui) } ?? "",
            isPresented: Binding(get: { conflict != nil }, set: { if !$0 { conflict = nil } }),
            titleVisibility: .visible,
            presenting: conflict
        ) { entry in
            Button("Guardar o meu como cópia e atualizar") { run(entry) { gallery.updateKeepingCopy(entry, completion: $0) } }
            Button("Atualizar e descartar as minhas mudanças", role: .destructive) { run(entry) { gallery.install(entry, completion: $0) } }
            Button("Manter o meu e não avisar desta versão") { gallery.skip(entry) }
            Button("Cancelar", role: .cancel) {}
        } message: { entry in
            Text("A versão \(entry.version) da galeria substitui o arquivo .wallpaper.vue. As opções escolhidas no perfil continuam salvas.")
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            Text("Instale papéis de parede animados da Galeria ou adicione seus arquivos .wallpaper.vue na pasta local.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                model.openWallpaperFolder()
            } label: {
                Label("Abrir pasta", systemImage: "folder")
            }
            .controlSize(.small)
        }
    }

    private var updatesBanner: some View {
        let names = gallery.updates.map(\.name).formatted(.list(type: .and))
        return HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(.orange)
            Text(String(localized: "Atualização disponível na galeria: \(names).", bundle: .ui))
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

    private func activeOptionsSection(active: LibraryWallpaper, manifest: WallpaperManifest) -> some View {
        let binding = Binding<[String: WallpaperOptionValue]>(
            get: { model.page.wallpaperOptions ?? manifest.defaults },
            set: { model.page.wallpaperOptions = $0 }
        )
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(String(localized: "Opções de \(active.title)", bundle: .ui), systemImage: active.symbol)
                    .font(.headline)
                Spacer()
                Button("Restaurar padrões") {
                    model.page.wallpaperOptions = manifest.defaults
                }
                .controlSize(.small)
            }
            WallpaperOptionsView(manifest: manifest, values: binding)
        }
        .padding(14)
        .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor.opacity(0.22)))
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Buscar papéis de parede", text: $query)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 260)
            HStack(spacing: 6) {
                chip(String(localized: "Todos (\(gallery.entries.count))", bundle: .ui), selected: category == nil && !installedOnly) {
                    category = nil; installedOnly = false
                }
                ForEach(WallpaperCategory.allCases, id: \.self) { item in
                    chip(item.title, selected: category == item) { category = item; installedOnly = false }
                }
                chip(String(localized: "Instalados", bundle: .ui), selected: installedOnly) { installedOnly = true; category = nil }
            }
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.caption.weight(selected ? .semibold : .regular))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(selected ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.06), in: Capsule())
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
    }

    @ViewBuilder
    private var galleryGrid: some View {
        if gallery.loading && gallery.entries.isEmpty {
            ProgressView("Carregando galeria…")
                .frame(maxWidth: .infinity, minHeight: 120)
        } else if let error = gallery.fetchError, gallery.entries.isEmpty {
            VStack(spacing: 8) {
                Label(error, systemImage: "wifi.slash").foregroundStyle(.secondary)
                Button("Tentar de novo") { gallery.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        } else if filteredEntries.isEmpty {
            Text("Nenhum papel de parede encontrado.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 100)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                ForEach(filteredEntries) { entry in
                    card(entry)
                }
            }
        }
    }

    private func card(_ entry: WallpaperGalleryEntry) -> some View {
        let status = gallery.status(entry)
        let isActive = model.page.wallpaperId == entry.id
        let isBusy = gallery.busy.contains(entry.id)

        return VStack(alignment: .leading, spacing: 8) {
            Button { detail = entry } label: {
                WallpaperPreviewImage(url: gallery.previewURL(entry), icon: entry.icon)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ver prévia")
            HStack(spacing: 8) {
                Image(systemName: entry.icon)
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28, height: 28)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.name).font(.headline).lineLimit(1)
                    Text(entry.category.title).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                if entry.lockScreen {
                    Image(systemName: "lock.display")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help("Serve para a tela de bloqueio")
                }
                if isActive {
                    Text("Ativo")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.18), in: Capsule())
                        .foregroundStyle(.green)
                }
            }
            Text(entry.description)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(minHeight: 28, alignment: .topLeading)

            HStack(spacing: 6) {
                if isBusy {
                    ProgressView().controlSize(.small)
                } else if status.hasUpdate {
                    Button("Atualizar") { update(entry) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                } else if status.isInstalled {
                    Button(isActive ? "Ativo" : "Usar") {
                        model.selectWallpaper(id: entry.id)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(isActive)
                    Button("Remover", role: .destructive) {
                        gallery.remove(entry)
                        if model.page.wallpaperId == entry.id { model.page.wallpaperId = nil }
                    }
                    .controlSize(.small)
                } else {
                    Button("Instalar") { install(entry) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                Spacer()
                Text(verbatim: "v\(entry.version)").font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isActive ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.08))
        )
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
        }
    }

    private var footer: some View {
        HStack {
            Button("Atualizar lista") { gallery.refresh() }
                .disabled(gallery.loading)
                .controlSize(.small)
            Toggle("Atualizar instalados sozinho", isOn: $gallery.autoUpdate)
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .help(Text("Instala a versão nova dos papéis de parede da Galeria assim que ela sai. Os que você editou continuam esperando sua escolha."))
            Spacer()
            if let error = gallery.fetchError {
                Text(error).font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private func install(_ entry: WallpaperGalleryEntry) {
        run(entry) { gallery.install(entry, completion: $0) }
    }

    private func update(_ entry: WallpaperGalleryEntry) {
        if gallery.status(entry).isEdited {
            conflict = entry
        } else {
            run(entry) { gallery.install(entry, completion: $0) }
        }
    }

    private func run(_ entry: WallpaperGalleryEntry, _ work: (@escaping (Result<URL, Error>) -> Void) -> Void) {
        message = nil
        work { result in
            switch result {
            case .success:
                message = String(localized: "\(entry.name) instalado.", bundle: .ui)
            case .failure(let error):
                message = String(localized: "Não foi possível instalar \(entry.name): \(GalleryService.describe(error))", bundle: .ui)
            }
        }
    }
}

/// Prévia (captura) do papel de parede; sem imagem, mostra o ícone.
struct WallpaperPreviewImage: View {
    let url: URL?
    let icon: String

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            case .empty where url != nil:
                ZStack { Color.primary.opacity(0.06); ProgressView().controlSize(.small) }
            default:
                ZStack {
                    Color.primary.opacity(0.06)
                    Image(systemName: icon).font(.system(size: 28)).foregroundStyle(.secondary)
                }
            }
        }
        .aspectRatio(16.0 / 10.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// Folha com prévia grande, detalhes e as ações do item da Galeria.
private struct WallpaperDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let entry: WallpaperGalleryEntry
    let previewURL: URL?
    let status: GalleryStatus
    let isActive: Bool
    let busy: Bool
    let install: () -> Void
    let update: () -> Void
    let use: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            WallpaperPreviewImage(url: previewURL, icon: entry.icon)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: entry.name).font(.title2.weight(.semibold))
                Text(verbatim: "v\(entry.version)").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Text(entry.category.title).font(.caption).foregroundStyle(.secondary)
            }
            Text(verbatim: entry.description).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !entry.capabilities.isEmpty {
                HStack(spacing: 6) {
                    ForEach(entry.capabilities, id: \.self) { capability in
                        Text(verbatim: capability.rawValue)
                            .font(.caption2.monospaced())
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                }
            }
            if let changes = entry.changes {
                Text(verbatim: changes).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    if entry.interactive {
                        Label("Responde a cliques no modo interação", systemImage: "hand.tap").font(.caption).foregroundStyle(.secondary)
                    }
                    if entry.lockScreen {
                        Label("Serve para a tela de bloqueio", systemImage: "lock.display").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }
                if busy {
                    ProgressView().controlSize(.small)
                } else if status.hasUpdate {
                    Button("Atualizar") { update(); dismiss() }.buttonStyle(.borderedProminent)
                } else if status.isInstalled {
                    Button(isActive ? "Ativo" : "Usar", action: use).buttonStyle(.borderedProminent).disabled(isActive)
                } else {
                    Button("Instalar") { install(); dismiss() }.buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(width: 560)
    }
}
