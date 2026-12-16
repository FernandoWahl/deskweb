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

typealias WallpaperItem = CatalogItem<WallpaperGalleryEntry, LibraryWallpaper>

/// Ajustes › Papéis de parede: uma tela só para baixar, ver e escolher. Clicar num papel de parede abre o detalhe
/// (com Voltar), onde ficam as ações e, para o que está em uso, as opções dele e a opacidade (por perfil).
struct WallpapersPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var gallery: WallpaperGalleryService

    @State private var query = ""
    @State private var filter: CatalogFilter = .all
    @State private var category: WallpaperCategory?
    @State private var detailID: String?
    @State private var conflict: WallpaperGalleryEntry?
    @State private var message: String?
    @Environment(\.scrollToTop) private var scrollToTop

    private var items: [WallpaperItem] {
        Catalog.merge(entries: gallery.entries, locals: model.installedWallpapers, key: \.id, origin: \.id, status: gallery.status)
    }

    private var shownItems: [WallpaperItem] {
        Catalog.filter(items, by: filter).filter { item in
            if let category, item.entry?.category != category { return false }
            return Catalog.matches(query: query, text: "\(name(item)) \(summary(item))")
        }
    }

    private var activeItem: WallpaperItem? {
        guard let id = model.page.wallpaperId else { return nil }
        return items.first { $0.local?.id == id }
    }

    var body: some View {
        Group {
            if let id = detailID, let item = items.first(where: { $0.id == id }) {
                detail(item)
            } else {
                grid
            }
        }
        .onChange(of: detailID) { _ in scrollToTop() }
        .onAppear {
            if gallery.entries.isEmpty || gallery.lastUpdated.map({ Date().timeIntervalSince($0) > 10 * 60 }) ?? true {
                gallery.refresh()
            }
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

    // MARK: Grade

    private var grid: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                Text("Baixe, veja e escolha o papel de parede da página padrão. Clique em um para ver a prévia e, no que está em uso, ajustar as opções.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { model.openWallpaperFolder() } label: { Label("Abrir pasta", systemImage: "folder") }
                    .controlSize(.small)
            }
            if let activeItem { inUse(activeItem) }
            if !gallery.updates.isEmpty { updatesBanner }
            if let message {
                Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            CatalogFilterBar(filter: $filter, query: $query, counts: Catalog.counts(items), searchPrompt: "Buscar papel de parede") {
                Picker("Categoria", selection: $category) {
                    Text("Todas").tag(WallpaperCategory?.none)
                    ForEach(WallpaperCategory.allCases, id: \.self) { Text($0.title).tag(WallpaperCategory?.some($0)) }
                }
                .fixedSize()
                .controlSize(.small)
            }
            gridContent
            footer
        }
    }

    private func inUse(_ item: WallpaperItem) -> some View {
        HStack(spacing: 16) {
            WallpaperPreviewImage(url: previewURL(item), icon: icon(item))
                .frame(width: 180)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("Em uso").font(.caption.weight(.semibold)).foregroundStyle(.green)
                Text(verbatim: name(item)).font(.title3.weight(.semibold))
                Text(verbatim: summary(item)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                HStack(spacing: 8) {
                    Text("Opacidade").font(.caption)
                    Slider(value: $model.page.opacity, in: PageSettings.minOpacity...1).frame(maxWidth: 180)
                    Text(verbatim: "\(Int((model.page.opacity * 100).rounded()))%").font(.caption.monospacedDigit()).frame(width: 36, alignment: .leading)
                }
                .padding(.top, 4)
            }
            Spacer()
            Button("Configurar…") { detailID = item.id }
                .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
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

    @ViewBuilder
    private var gridContent: some View {
        if gallery.loading && items.isEmpty {
            ProgressView("Carregando galeria…")
                .frame(maxWidth: .infinity, minHeight: 120)
        } else if let error = gallery.fetchError, items.isEmpty {
            VStack(spacing: 8) {
                Label(error, systemImage: "wifi.slash").foregroundStyle(.secondary)
                Button("Tentar de novo") { gallery.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        } else if shownItems.isEmpty {
            Text("Nenhum papel de parede encontrado.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 100)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14, alignment: .top)], spacing: 14) {
                ForEach(shownItems) { card($0) }
            }
        }
    }

    private func card(_ item: WallpaperItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { detailID = item.id } label: {
                VStack(alignment: .leading, spacing: 8) {
                    WallpaperPreviewImage(url: previewURL(item), icon: icon(item))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: name(item)).font(.callout.weight(.semibold)).lineLimit(1)
                        Text(verbatim: summary(item)).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                    }
                    .padding(.horizontal, 12)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ver detalhes")
            HStack(spacing: 6) {
                CatalogBadge(kind: badge(item))
                Spacer(minLength: 4)
                cardAction(item)
            }
            .padding(12)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isActive(item) ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.1))
        )
    }

    @ViewBuilder
    private func cardAction(_ item: WallpaperItem) -> some View {
        if let entry = item.entry, gallery.busy.contains(entry.id) {
            ProgressView().controlSize(.small)
        } else if isActive(item) {
            Button("Configurar…") { detailID = item.id }.controlSize(.small)
        } else if let entry = item.entry, item.hasUpdate {
            Button("Atualizar") { update(entry) }.buttonStyle(.borderedProminent).controlSize(.small)
        } else if let local = item.local, local.compiled != nil {
            Button("Usar") { model.selectWallpaper(id: local.id) }.controlSize(.small)
        } else if let entry = item.entry, !item.isInstalled {
            Button("Baixar") { install(entry) }.buttonStyle(.borderedProminent).controlSize(.small)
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

    // MARK: Detalhe

    private func detail(_ item: WallpaperItem) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            CatalogBackButton(title: String(localized: "Papéis de parede", bundle: .ui)) { detailID = nil }
            HStack(alignment: .top, spacing: 20) {
                WallpaperPreviewImage(url: previewURL(item), icon: icon(item))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
                    .frame(maxWidth: .infinity)
                detailInfo(item)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let message {
                Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            detailOptions(item)
        }
    }

    private func detailInfo(_ item: WallpaperItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CatalogBadge(kind: badge(item))
            Text(verbatim: name(item)).font(.title2.weight(.semibold))
            Text(verbatim: byline(item)).font(.caption).foregroundStyle(.secondary)
            if let error = item.local?.error {
                Text(verbatim: error.text).font(.caption.monospaced()).foregroundStyle(.red).textSelection(.enabled)
            } else {
                Text(verbatim: summary(item)).fixedSize(horizontal: false, vertical: true)
            }
            if let entry = item.entry {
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
                if item.hasUpdate, let changes = entry.changes {
                    Text(String(localized: "Novo na \(entry.version): \(changes)", bundle: .ui))
                        .font(.caption)
                        .padding(10)
                        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if entry.interactive {
                    Label("Responde a cliques no modo interação", systemImage: "hand.tap").font(.caption).foregroundStyle(.secondary)
                }
                if entry.lockScreen {
                    Label("Serve para a tela de bloqueio", systemImage: "lock.display").font(.caption).foregroundStyle(.secondary)
                }
            }
            detailActions(item).padding(.top, 4)
        }
    }

    @ViewBuilder
    private func detailActions(_ item: WallpaperItem) -> some View {
        HStack(spacing: 8) {
            if let entry = item.entry, gallery.busy.contains(entry.id) {
                ProgressView().controlSize(.small)
            } else if let entry = item.entry, !item.isInstalled {
                Button("Baixar") { install(entry) }.buttonStyle(.borderedProminent)
            } else if let entry = item.entry, item.hasUpdate {
                Button(String(localized: "Atualizar para \(entry.version)", bundle: .ui)) { update(entry) }.buttonStyle(.borderedProminent)
            }
            if let local = item.local, local.compiled != nil, !isActive(item) {
                if item.hasUpdate {
                    Button("Usar") { model.selectWallpaper(id: local.id) }
                } else {
                    Button("Usar") { model.selectWallpaper(id: local.id) }.buttonStyle(.borderedProminent)
                }
            }
            if let local = item.local {
                Button("Mostrar no Finder") { model.reveal(local.file) }
            }
            if let entry = item.entry {
                Button("Ver código") { NSWorkspace.shared.open(gallery.sourceURL(entry)) }
                if item.isInstalled {
                    Button("Remover", role: .destructive) { remove(entry) }
                }
            }
        }
        .controlSize(.small)
    }

    @ViewBuilder
    private func detailOptions(_ item: WallpaperItem) -> some View {
        if isActive(item) {
            if let local = item.local, let compiled = local.compiled, !compiled.manifest.options.isEmpty {
                optionsSection(manifest: compiled.manifest)
            }
            OpacityCard(opacity: $model.page.opacity)
        } else {
            Text(item.isInstalled
                 ? String(localized: "As opções aparecem aqui quando este papel de parede estiver em uso. Clique em Usar.", bundle: .ui)
                 : String(localized: "Baixe este papel de parede para usar e ver as opções dele.", bundle: .ui))
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5])))
        }
    }

    private func optionsSection(manifest: WallpaperManifest) -> some View {
        let binding = Binding<[String: WallpaperOptionValue]>(
            get: { model.page.wallpaperOptions ?? manifest.defaults },
            set: { model.page.wallpaperOptions = $0 }
        )
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Opções").font(.headline)
                Text("valem para o perfil em edição").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Restaurar padrões") { model.page.wallpaperOptions = manifest.defaults }
                    .controlSize(.small)
            }
            if !manifest.cityKeys.isEmpty {
                FollowLocationRow(isOn: $model.followsLocation, location: model.location)
                Divider()
            }
            WallpaperOptionsView(manifest: manifest, values: binding, hidesCity: model.followsLocation)
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
    }

    // MARK: Dados do item

    private func name(_ item: WallpaperItem) -> String { item.entry?.name ?? item.local?.title ?? item.id }

    private func summary(_ item: WallpaperItem) -> String {
        item.entry?.description ?? item.local?.compiled?.manifest.description ?? item.local?.fileName ?? ""
    }

    private func icon(_ item: WallpaperItem) -> String { item.entry?.icon ?? item.local?.symbol ?? "photo" }

    private func previewURL(_ item: WallpaperItem) -> URL? { item.entry.flatMap(gallery.previewURL) }

    private func isActive(_ item: WallpaperItem) -> Bool {
        guard let local = item.local, let id = model.page.wallpaperId else { return false }
        return local.id == id
    }

    private func badge(_ item: WallpaperItem) -> CatalogBadge.Kind {
        if item.local?.error != nil { return .error }
        if isActive(item) { return .active }
        if item.hasUpdate { return .update }
        if item.isMine { return .mine }
        return item.isInstalled ? .installed : .available
    }

    private func byline(_ item: WallpaperItem) -> String {
        guard let entry = item.entry else {
            return String(localized: "Seu · \(item.local?.fileName ?? "")", bundle: .ui)
        }
        let author = entry.author.map { " · \($0)" } ?? ""
        return String(localized: "Versão \(entry.version) · \(entry.category.title)", bundle: .ui) + author
    }

    // MARK: Ações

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

    private func remove(_ entry: WallpaperGalleryEntry) {
        let wasActive = items.first { $0.id == entry.id }.map(isActive) ?? false
        gallery.remove(entry)
        if wasActive { model.page.wallpaperId = nil }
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
