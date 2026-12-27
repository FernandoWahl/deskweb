import AppKit
import DeskWebCore
import SwiftUI

extension GalleryGroup {
    var title: String {
        switch self {
        case .computer: return String(localized: "Computador", bundle: .ui)
        case .computerPerformance: return String(localized: "Desempenho", bundle: .ui)
        case .computerNetwork: return String(localized: "Disco e rede", bundle: .ui)
        case .computerSystem: return String(localized: "Sistema", bundle: .ui)
        case .computerDeskWeb: return "DeskWeb"
        case .development: return String(localized: "Desenvolvimento", bundle: .ui)
        case .developmentGitHub: return "GitHub"
        case .developmentGitLab: return "GitLab"
        case .developmentKanban: return "Kanban"
        case .developmentAgents: return String(localized: "Agentes de IA", bundle: .ui)
        case .time: return String(localized: "Tempo e datas", bundle: .ui)
        case .timeClocks: return String(localized: "Relógios", bundle: .ui)
        case .timeCalendar: return String(localized: "Calendário", bundle: .ui)
        case .weather: return String(localized: "Clima e céu", bundle: .ui)
        case .weatherForecast: return String(localized: "Clima", bundle: .ui)
        case .weatherSky: return String(localized: "Sol e lua", bundle: .ui)
        case .productivity: return String(localized: "Produtividade", bundle: .ui)
        case .health: return String(localized: "Saúde", bundle: .ui)
        case .music: return String(localized: "Música", bundle: .ui)
        case .information: return String(localized: "Informação", bundle: .ui)
        }
    }
}

typealias WidgetItem = CatalogItem<GalleryEntry, LibraryWidget>

/// Ajustes › Galeria de widgets: os widgets da Galeria e os seus (criados ou importados) numa grade só, com o
/// estado de cada um. Clicar abre o detalhe (com Voltar): instalar, atualizar, exportar, apagar. Pôr nas telas fica em Widgets.
struct GalleryPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var gallery: GalleryService

    @State private var query = ""
    @State private var category: GalleryGroup?
    @State var filter: CatalogFilter = .all
    @State var detailID: String?
    @State private var conflict: GalleryEntry?
    @State private var message: String?
    @Environment(\.scrollToTop) private var scrollToTop
    // Criar, importar e apagar (GalleryLibrary.swift)
    @State var creating = false
    @State var importPreview: SettingsModel.ImportPreview?
    @State var pendingDelete: LibraryWidget?
    @State var dropTargeted = false

    private var items: [WidgetItem] {
        Catalog.merge(entries: gallery.entries, locals: model.library, key: \.id,
                      origin: { gallery.origin(ofFile: $0.fileName)?.install.id }, status: gallery.status)
    }

    private var shownItems: [WidgetItem] {
        Catalog.filter(items, by: filter).filter { item in
            if let category, !category.contains(item.entry?.group) { return false }
            return Catalog.matches(query: query, text: "\(name(item)) \(summary(item))")
        }
    }

    var body: some View {
        Group {
            if let id = detailID, let item = items.first(where: { $0.id == id }) {
                detail(item)
            } else {
                grid
            }
        }
        .modifier(LibraryActions(pane: self))
        .onChange(of: detailID) { _ in scrollToTop() }
        .onAppear {
            if gallery.entries.isEmpty || gallery.lastUpdated.map({ Date().timeIntervalSince($0) > 10 * 60 }) ?? true { gallery.refresh() }
            openFocus()
        }
        .onChange(of: model.galleryFocus) { _ in openFocus() }
        .onChange(of: gallery.entries) { _ in openFocus() }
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

    // MARK: Grade

    private var grid: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                Text("Instale widgets prontos ou crie e importe os seus. Para pôr nas telas, use Widgets. Valem para todos os perfis.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { creating = true } label: { Label("Novo widget…", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                Button {
                    if let url = model.chooseImportFile() { importPreview = model.previewImport(url) }
                } label: { Label("Importar…", systemImage: "square.and.arrow.down") }
                Button { model.openFolder() } label: { Label("Abrir pasta", systemImage: "folder") }
                Button { model.pane = .widgetGuide } label: { Image(systemName: "book") }
                    .help("Guia: como escrever um widget")
                Button { model.reloadLibrary(); gallery.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .help("Recarregar a galeria e os seus arquivos")
                    .disabled(gallery.loading)
            }
            .controlSize(.small)
            if !gallery.updates.isEmpty { updatesBanner }
            if let bulk = gallery.bulk {
                bulkProgress(bulk)
            } else if !gallery.missing.isEmpty {
                missingBanner
            }
            if let message {
                Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            if let message = model.widgetMessage {
                Text(message).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            CatalogFilterBar(filter: $filter, query: $query, counts: Catalog.counts(items), searchPrompt: "Buscar widget") {
                Picker("Categoria", selection: $category) {
                    Text("Todas").tag(GalleryGroup?.none)
                    ForEach(GalleryGroup.allCases, id: \.self) { Text(verbatim: ($0.isSubgroup ? "    " : "") + $0.title).tag(GalleryGroup?.some($0)) }
                }
                .fixedSize()
                .controlSize(.small)
            }
            gridContent
            footer
        }
    }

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

    private var missingBanner: some View {
        let count = gallery.missing.count
        return HStack(spacing: 10) {
            Image(systemName: "square.and.arrow.down.on.square").foregroundStyle(.secondary)
            Text(count == 1
                 ? String(localized: "1 widget da galeria ainda não está neste Mac.", bundle: .ui)
                 : String(localized: "\(count) widgets da galeria ainda não estão neste Mac.", bundle: .ui))
                .font(.callout)
            Spacer()
            Button("Baixar todos", action: installMissing)
                .controlSize(.small)
                .help("Baixa os widgets que faltam. Nenhum vai para as telas sozinho.")
        }
        .modifier(BulkBox())
    }

    private func bulkProgress(_ bulk: GalleryBulkInstall) -> some View {
        HStack(spacing: 10) {
            Text(String(localized: "Baixando widgets: \(bulk.processed) de \(bulk.total)", bundle: .ui))
                .font(.callout)
                .monospacedDigit()
            ProgressView(value: Double(bulk.processed), total: Double(max(bulk.total, 1)))
            Button("Cancelar") { gallery.cancelBulk() }
                .controlSize(.small)
                .disabled(bulk.cancelled)
        }
        .modifier(BulkBox())
    }

    @ViewBuilder private var gridContent: some View {
        if items.isEmpty {
            HStack(spacing: 8) {
                if gallery.loading { ProgressView().controlSize(.small) }
                Text(gallery.loading ? "Buscando a galeria…" : "A galeria não carregou. Veja a conexão e tente de novo.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 160)
        } else if shownItems.isEmpty {
            Text("Nenhum widget com esse filtro.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12, alignment: .top)], spacing: 12) {
                ForEach(shownItems) { card($0) }
            }
        }
    }

    private func card(_ item: WidgetItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { detailID = item.id } label: {
                VStack(alignment: .leading, spacing: 8) {
                    WidgetPreviewImage(url: previewURL(item), height: 120, padding: 10, iconSize: 26)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: name(item)).font(.callout.weight(.semibold)).lineLimit(1)
                        Text(verbatim: summary(item))
                            .font(.caption)
                            .foregroundStyle(item.local?.error != nil ? Color.red : Color.secondary)
                            .lineLimit(2, reservesSpace: true)
                    }
                    .padding(.horizontal, 12)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ver detalhes")
            HStack(spacing: 6) {
                CatalogBadge(kind: badge(item))
                if network(item) {
                    Image(systemName: "wifi").font(.caption).foregroundStyle(.cyan)
                        .help("Usa a internet").accessibilityLabel("Usa a internet")
                }
                Spacer(minLength: 4)
                cardAction(item)
            }
            .padding(12)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
    }

    @ViewBuilder private func cardAction(_ item: WidgetItem) -> some View {
        if let entry = item.entry {
            if gallery.busy.contains(entry.id) {
                ProgressView().controlSize(.small)
            } else if item.hasUpdate {
                Button("Atualizar") { update(entry) }.buttonStyle(.borderedProminent).controlSize(.small)
            } else if !item.isInstalled {
                Button("Instalar") { install(entry) }.controlSize(.small)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Seus widgets ficam em \(abbreviated(model.widgetFolder.path)). Arraste um .widget.vue para esta janela para importar. Ao salvar um arquivo, os widgets nas telas se atualizam sozinhos.")
            Group {
                if let error = gallery.fetchError {
                    Text("Não foi possível atualizar a lista: \(error)").foregroundStyle(.red)
                } else if let date = gallery.lastUpdated {
                    Text("Da pasta gallery do repositório \(UpdateChecker.repository) · atualizada \(date.formatted(.relative(presentation: .named)))")
                } else {
                    Text("Da pasta gallery do repositório \(UpdateChecker.repository)")
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Detalhe

    private func detail(_ item: WidgetItem) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            CatalogBackButton(title: String(localized: "Galeria de widgets", bundle: .ui)) { detailID = nil }
            if let message {
                Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 22) {
                WidgetPreviewImage(url: previewURL(item), height: 260, padding: 18, iconSize: 44, caption: item.isMine)
                    .frame(width: 300)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        CatalogBadge(kind: badge(item))
                        if network(item) { CatalogNetworkBadge() }
                    }
                    Text(verbatim: name(item)).font(.title2.weight(.semibold))
                    byline(item).font(.caption).foregroundStyle(.secondary)
                    if let error = item.local?.error {
                        Text(verbatim: error.text).font(.caption.monospaced()).foregroundStyle(.red).textSelection(.enabled)
                    } else {
                        Text(verbatim: summary(item)).fixedSize(horizontal: false, vertical: true)
                    }
                    facts(item)
                    if item.hasUpdate, let changes = item.entry?.changes, !changes.isEmpty, let version = item.entry?.version {
                        Text(String(localized: "Novo na \(version): \(changes)", bundle: .ui))
                            .font(.caption)
                            .padding(10)
                            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    detailActions(item).padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func facts(_ item: WidgetItem) -> some View {
        VStack(spacing: 0) {
            if let version = versionText(item) { fact("Versão", version) }
            if let size = sizeText(item) { fact("Tamanho", size) }
            fact("Internet", network(item)
                 ? String(localized: "Usa: busca dados na internet direto da página", bundle: .ui)
                 : String(localized: "Não usa", bundle: .ui))
            if let local = item.local {
                fact("Nas telas", screensText(model.screensUsing(local.id)))
                fact("Arquivo", item.status.isEdited
                     ? String(localized: "\(local.fileName) · você mudou depois de instalar", bundle: .ui)
                     : local.fileName)
            }
            fact("Opções", String(localized: "Ajustadas em cada tela, em Widgets", bundle: .ui))
        }
        .padding(.horizontal, 12)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }

    private func fact(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
            Text(verbatim: value).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .font(.callout)
        .padding(.vertical, 6)
    }

    @ViewBuilder private func detailActions(_ item: WidgetItem) -> some View {
        HStack(spacing: 8) {
            if let entry = item.entry, gallery.busy.contains(entry.id) {
                ProgressView().controlSize(.small)
            } else if let entry = item.entry, !item.isInstalled {
                Button("Instalar") { install(entry) }.buttonStyle(.borderedProminent)
            } else if let entry = item.entry, item.hasUpdate {
                Button(String(localized: "Atualizar para \(entry.version)", bundle: .ui)) { update(entry) }.buttonStyle(.borderedProminent)
            }
            if let local = item.local, local.compiled != nil {
                if item.hasUpdate {
                    Button("Pôr nas telas…") { model.pane = .widgets }
                } else {
                    Button("Pôr nas telas…") { model.pane = .widgets }.buttonStyle(.borderedProminent)
                }
            }
            if let local = item.local {
                Menu {
                    Button("Editar no app padrão") { model.openInEditor(local.file) }
                    Button("Mostrar no Finder") { model.reveal(local.file) }
                    Button("Exportar…") { model.export(local) }
                    if let entry = item.entry {
                        Button("Ver código na galeria") { NSWorkspace.shared.open(gallery.sourceURL(entry)) }
                    }
                } label: {
                    Text("Mais")
                }
                .fixedSize()
                Button("Apagar…", role: .destructive) { pendingDelete = local }
            } else if let entry = item.entry {
                Button("Ver código") { NSWorkspace.shared.open(gallery.sourceURL(entry)) }
            }
        }
        .controlSize(.small)
    }

    // MARK: Dados do item

    private func name(_ item: WidgetItem) -> String { item.entry?.name ?? item.local?.title ?? item.id }

    private func summary(_ item: WidgetItem) -> String {
        if let error = item.local?.error { return error.text }
        if let description = item.entry?.description ?? item.local?.compiled?.manifest.description, !description.isEmpty { return description }
        return item.local?.fileName ?? ""
    }

    private func previewURL(_ item: WidgetItem) -> URL? { item.entry.flatMap(gallery.previewURL) }

    private func network(_ item: WidgetItem) -> Bool { item.entry?.network ?? (item.local?.compiled?.manifest.network == true) }

    private func badge(_ item: WidgetItem) -> CatalogBadge.Kind {
        if item.local?.error != nil { return .error }
        if item.hasUpdate { return .update }
        if item.isMine { return .mine }
        return item.isInstalled ? .installed : .available
    }

    @ViewBuilder private func byline(_ item: WidgetItem) -> some View {
        let author = item.entry?.author ?? item.local?.compiled?.manifest.author
        let github = item.entry?.github ?? item.local?.compiled?.manifest.github
        HStack(spacing: 4) {
            if let entry = item.entry {
                Text(verbatim: GalleryGroup.path(of: entry.group).map(\.title).joined(separator: " › "))
            } else {
                Text("Criado ou importado por você")
            }
            if author != nil || github != nil {
                Text(verbatim: "·")
                AuthorLabel(author: author, github: github)
            }
        }
    }

    private func versionText(_ item: WidgetItem) -> String? {
        guard let entry = item.entry else { return nil }
        guard let install = gallery.installs.install(for: entry.id), item.isInstalled, install.version != entry.version else { return entry.version }
        return String(localized: "\(entry.version) · você tem a \(install.version)", bundle: .ui)
    }

    private func sizeText(_ item: WidgetItem) -> String? {
        if let manifest = item.local?.compiled?.manifest {
            let spec = WidgetSpec(manifest: manifest)
            return String(localized: "\(spec.defaultSize.w)×\(spec.defaultSize.h) · \(spec.minSize.w)×\(spec.minSize.h) a \(spec.maxSize.w)×\(spec.maxSize.h)", bundle: .ui)
        }
        return item.entry.map { String(localized: "\($0.columns) × \($0.rows) quadros", bundle: .ui) }
    }

    private func screensText(_ count: Int) -> String {
        switch count {
        case 0: return String(localized: "Em nenhuma tela", bundle: .ui)
        case 1: return String(localized: "Em 1 tela", bundle: .ui)
        default: return String(localized: "Em \(count) telas", bundle: .ui)
        }
    }

    // MARK: Ações

    private func openFocus() {
        guard let id = model.galleryFocus, gallery.entry(id: id) != nil else { return }
        model.galleryFocus = nil
        detailID = id
    }

    private func install(_ entry: GalleryEntry) {
        run(entry) { gallery.install(entry, completion: $0) }
    }

    private func installMissing() {
        message = nil
        gallery.installMissing { message = bulkMessage($0) }
    }

    private func bulkMessage(_ bulk: GalleryBulkInstall) -> String {
        if let reason = bulk.stopReason {
            return String(localized: "O download parou com \(bulk.installed) de \(bulk.total) widgets: \(reason)", bundle: .ui)
        }
        if !bulk.failed.isEmpty {
            let names = bulk.failed.formatted(.list(type: .and))
            return String(localized: "\(bulk.installed) de \(bulk.total) widgets baixados. Não foi possível baixar: \(names).", bundle: .ui)
        }
        if bulk.installed < bulk.total {
            return String(localized: "Download cancelado: \(bulk.installed) de \(bulk.total) widgets baixados.", bundle: .ui)
        }
        return String(localized: "Todos os widgets da galeria estão neste Mac. Ponha nas telas em Widgets.", bundle: .ui)
    }

    /// Arquivo editado pela pessoa: pergunta antes de sobrescrever.
    private func update(_ entry: GalleryEntry) {
        if gallery.status(entry).isEdited {
            conflict = entry
        } else {
            install(entry)
        }
    }

    private func run(_ entry: GalleryEntry, _ action: (@escaping (Result<URL, Error>) -> Void) -> Void) {
        let wasInstalled = gallery.status(entry).isInstalled
        message = nil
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

/// Caixa neutra de "Baixar todos" e do andamento.
private struct BulkBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(10)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
    }
}

/// Selo "Usa a internet" do detalhe.
private struct CatalogNetworkBadge: View {
    var body: some View {
        Label("Usa a internet", systemImage: "wifi")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(.cyan)
            .background(Color.cyan.opacity(0.15), in: Capsule())
            .fixedSize()
    }
}

/// Prévia do widget (PNG transparente da Galeria) sobre um fundo de mesa; sem imagem (os seus), "Sem prévia".
struct WidgetPreviewImage: View {
    let url: URL?
    var height: CGFloat
    var padding: CGFloat
    var iconSize: CGFloat
    /// No detalhe, explica por que não há prévia.
    var caption = false

    var body: some View {
        ZStack {
            Color(red: 0.18, green: 0.23, blue: 0.32)
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFit().padding(padding)
                    case .empty: ProgressView().controlSize(.small)
                    default: NoPreview(iconSize: iconSize)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    NoPreview(iconSize: iconSize)
                    if caption {
                        Text("A Galeria traz a imagem dos widgets dela. Os seus aparecem direto nas telas.")
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 24)
                    }
                }
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
