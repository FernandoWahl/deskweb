import AppKit
import DeskWebCore
import SwiftUI

/// "+ Adicionar widget" do modo de edição: um painel com a prévia e o nome de cada widget da Galeria.
/// Fica aberto enquanto você adiciona (um clique põe o widget na tela), pode ser arrastado e fecha
/// sozinho quando o modo de edição termina. Um por vez, sempre para a tela em que o botão foi clicado.
final class WidgetPickerPanel: NSObject, NSWindowDelegate {
    private weak var manager: WallpaperManager?
    private var panel: NSPanel?
    private let model = WidgetPickerModel()
    /// Onde você deixou o painel em cada tela, para ele voltar ao mesmo lugar.
    private var lastFrames: [String: NSRect] = [:]
    private var observers: [NSObjectProtocol] = []

    init(manager: WallpaperManager) {
        self.manager = manager
        super.init()
    }

    func show(screen id: String) {
        guard let manager else { return }
        if let panel, model.screen == id {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        close()
        model.screen = id
        model.message = nil
        reload()

        let view = WidgetPickerView(
            model: model,
            onAdd: { [weak self] item in self?.add(item) },
            onOpenGallery: { [weak manager] in
                manager?.setEditingWidgets(false)
                manager?.openSettings?(.gallery)
            },
            onClose: { [weak self] in self?.close() }
        )
        let host = NSHostingView(rootView: view)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 600),
                            styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        panel.title = title(for: id)
        panel.contentView = host
        panel.contentMinSize = NSSize(width: 360, height: 340)
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.level = .floating // acima das janelas da mesa no modo de edição
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.delegate = self
        position(panel, on: id)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel

        let center = NotificationCenter.default
        observers = [Notification.Name.deskwebWidgetsChanged, .deskwebWidgetLibraryChanged].map {
            center.addObserver(forName: $0, object: nil, queue: .main) { [weak self] _ in self?.reload() }
        }
    }

    func close() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let panel else { return }
        panel.delegate = nil
        if let id = model.screen { lastFrames[id] = panel.frame }
        panel.orderOut(nil)
        self.panel = nil
        model.screen = nil
    }

    func windowWillClose(_ notification: Notification) { close() }

    // MARK: - Itens

    private func reload() {
        guard let manager, let id = model.screen else { return }
        let onScreen = Dictionary(grouping: manager.placements(for: id), by: \.widget).mapValues(\.count)
        model.items = manager.library.widgets.compactMap { widget in
            guard let manifest = widget.compiled?.manifest else { return nil }
            let entry = manager.gallery.origin(ofFile: widget.fileName)?.entry
            return WidgetPickerItem(
                id: widget.id, title: widget.title, description: manifest.description, symbol: widget.symbol,
                preview: entry.flatMap(manager.gallery.previewURL), size: manifest.size.default,
                onScreen: onScreen[widget.id] ?? 0, network: manifest.network
            )
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private func add(_ item: WidgetPickerItem) {
        guard let manager, let id = model.screen,
              let widget = manager.library.widget(id: item.id) else { return }
        guard let instance = manager.addWidget(widget.id, to: id) else {
            model.message = .init(text: String(localized: "Não há espaço livre para \(widget.title) nessa tela.", bundle: .ui), isError: true)
            return
        }
        model.message = .init(text: String(localized: "\(widget.title) entrou na tela.", bundle: .ui), isError: false)
        if widget.compiled?.manifest.options.isEmpty == false {
            manager.widgetOptions.show(instance: instance, screen: id)
        }
    }

    // MARK: - Janela

    private func title(for id: String) -> String {
        guard let manager, manager.connected.count > 1,
              let screen = manager.connected.first(where: { $0.id == DeskID.screen(of: id) }) else {
            return String(localized: "Adicionar widgets", bundle: .ui)
        }
        return String(localized: "Adicionar widgets em \(manager.title(of: screen))", bundle: .ui)
    }

    /// Onde estava da última vez nessa tela; na primeira, encostado à direita, no meio da altura.
    private func position(_ panel: NSPanel, on id: String) {
        if let frame = lastFrames[id] {
            panel.setFrame(frame, display: false)
            return
        }
        guard let screen = manager?.screenFrame(for: id) else { panel.center(); return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: screen.maxX - size.width - 40, y: screen.midY - size.height / 2))
    }
}

struct WidgetPickerItem: Identifiable, Equatable {
    let id: String
    let title: String
    let description: String
    let symbol: String
    let preview: URL?
    let size: WidgetSize
    let onScreen: Int
    let network: Bool
}

final class WidgetPickerModel: ObservableObject {
    struct Message: Equatable {
        let text: String
        let isError: Bool
    }

    @Published var screen: String?
    @Published var items: [WidgetPickerItem] = []
    @Published var message: Message?
}

private struct WidgetPickerView: View {
    @ObservedObject var model: WidgetPickerModel
    let onAdd: (WidgetPickerItem) -> Void
    let onOpenGallery: () -> Void
    let onClose: () -> Void
    @State private var query = ""

    private var shown: [WidgetPickerItem] {
        model.items.filter { Catalog.matches(query: query, text: "\($0.title) \($0.description)") }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.items.isEmpty {
                empty
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        ForEach(shown) { item in
                            WidgetPickerCard(item: item) { onAdd(item) }
                        }
                    }
                    .padding(14)
                }
            }
            Divider()
            footer
        }
        .frame(minWidth: 360, minHeight: 340)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Clique num widget para pôr na tela. O painel continua aberto para você adicionar outros.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Buscar", text: $query)
                .textFieldStyle(.roundedBorder)
        }
        .padding(14)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "square.grid.2x2").font(.system(size: 34)).foregroundStyle(.secondary)
            Text("Nenhum widget instalado ainda.").font(.headline)
            Button("Abrir a Galeria de widgets", action: onOpenGallery)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let message = model.message {
                Label(message.text, systemImage: message.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(message.isError ? Color.orange : Color.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Galeria…", action: onOpenGallery)
            Button("Concluir", action: onClose)
                .keyboardShortcut(.defaultAction)
        }
        .padding(12)
    }
}

private struct WidgetPickerCard: View {
    let item: WidgetPickerItem
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    WidgetPreviewImage(url: item.preview, height: 96, padding: 8, iconSize: 22)
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .padding(6)
                        .opacity(hovering ? 1 : 0)
                }
                HStack(spacing: 5) {
                    Image(systemName: item.symbol).foregroundStyle(.secondary)
                    Text(item.title).font(.callout.weight(.medium)).lineLimit(1)
                }
                HStack(spacing: 6) {
                    Text(verbatim: "\(item.size.w) × \(item.size.h)")
                    if item.onScreen > 0 {
                        Text("· \(item.onScreen) nesta tela")
                    }
                    if item.network {
                        Image(systemName: "wifi").help("Usa a internet")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(hovering ? Color.primary.opacity(0.07) : Color.primary.opacity(0.03))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(item.description.isEmpty ? item.title : item.description)
        .onHover { hovering = $0 }
    }
}
