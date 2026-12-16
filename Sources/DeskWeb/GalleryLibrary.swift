import AppKit
import DeskWebCore
import SwiftUI
import UniformTypeIdentifiers

// Ajustes › Galeria de widgets: criar, importar (também arrastando o arquivo para a janela) e apagar os seus `.widget.vue`.
extension GalleryPane {

    // MARK: Arrastar para importar

    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.canLoadObject(ofClass: URL.self) }) else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            DispatchQueue.main.async {
                if url.lastPathComponent.lowercased().hasSuffix(".vue") {
                    importPreview = model.previewImport(url)
                } else {
                    model.widgetMessage = String(localized: "Só arquivos .widget.vue (ou .vue) podem ser importados.", bundle: .ui)
                }
            }
        }
        return true
    }

    func abbreviated(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}

/// Arrastar para importar, as folhas de novo widget e de importar e a confirmação de apagar.
struct LibraryActions: ViewModifier {
    let pane: GalleryPane

    func body(content: Content) -> some View {
        content
            .onDrop(of: [UTType.fileURL], isTargeted: pane.$dropTargeted, perform: pane.handleDrop)
            .overlay {
                if pane.dropTargeted {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6]))
                        .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(Label("Solte o .widget.vue para importar", systemImage: "square.and.arrow.down").font(.headline))
                        .allowsHitTesting(false)
                }
            }
            .sheet(isPresented: pane.$creating) {
                NewWidgetSheet(model: pane.model)
            }
            .sheet(item: pane.$importPreview) { preview in
                ImportWidgetSheet(preview: preview) { pane.model.importWidget(preview); pane.filter = .mine; pane.detailID = nil }
            }
            .alert(pane.pendingDelete.map { "Apagar “\($0.title)”?" } ?? "", isPresented: Binding(get: { pane.pendingDelete != nil }, set: { if !$0 { pane.pendingDelete = nil } }),
                   presenting: pane.pendingDelete) { widget in
                Button("Apagar", role: .destructive) { pane.model.deleteWidget(widget) }
                Button("Cancelar", role: .cancel) {}
            } message: { widget in
                let screens = pane.model.screensUsing(widget.id)
                Text(String(localized: "O arquivo \(widget.fileName) vai para o Lixo (dá para recuperar de lá).", bundle: .ui)
                     + (screens == 0 ? "" : " " + (screens == 1 ? String(localized: "Ele está em 1 tela e sai dela.", bundle: .ui)
                                                                : String(localized: "Ele está em \(screens) telas e sai delas.", bundle: .ui))))
            }
    }
}

// MARK: - Novo widget

struct NewWidgetSheet: View {
    @ObservedObject var model: SettingsModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String = WidgetLibrary.exampleTemplate
    @State private var name = ""
    @State private var openInEditor = true

    /// Em branco primeiro; o resto na ordem do nome.
    private var templates: [WidgetTemplate] {
        model.templates.sorted { a, b in
            if (a.id == "em-branco") != (b.id == "em-branco") { return a.id == "em-branco" }
            return a.title.localizedCompare(b.title) == .orderedAscending
        }
    }

    private var template: WidgetTemplate? { templates.first { $0.id == selected } ?? templates.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Novo widget").font(.title3.weight(.semibold))
            if templates.isEmpty {
                Label("Os modelos não foram encontrados no app.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Começar de").font(.subheadline.weight(.medium))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(templates) { item in
                        templateCard(item)
                    }
                }
            }
            Form {
                TextField("Nome", text: $name, prompt: Text("Ex.: Viagem para Lisboa"))
                LabeledContent("Arquivo") {
                    Text(model.plannedFile(for: name.isEmpty ? "widget" : name))
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
                Toggle("Abrir no editor padrão", isOn: $openInEditor)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 150)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Criar") {
                    guard let template else { return }
                    if model.createWidget(name: name, from: template, openInEditor: openInEditor) != nil { dismiss() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || template == nil)
            }
        }
        .padding(20)
        .frame(width: 540)
        .onAppear { name = template?.title ?? "" }
        .onChange(of: selected) { [selected] newValue in
            // Troca o nome junto, se ainda for o nome do modelo anterior.
            let previous = templates.first { $0.id == selected }?.title
            if name.isEmpty || name == previous { name = templates.first { $0.id == newValue }?.title ?? name }
        }
    }

    private func templateCard(_ item: WidgetTemplate) -> some View {
        let isSelected = item.id == template?.id
        return Button {
            selected = item.id
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.manifest?.icon ?? "square.dashed")
                    .font(.title3)
                    .frame(width: 24)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).fontWeight(.medium)
                    Text(item.manifest?.description ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 8).fill(isSelected ? Color.accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isSelected ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: isSelected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Importar

struct ImportWidgetSheet: View {
    let preview: SettingsModel.ImportPreview
    let onImport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Importar widget").font(.title3.weight(.semibold))
            switch preview.result {
            case .success(let widget):
                summary(widget.manifest)
            case .failure(let error):
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("O arquivo tem um erro").fontWeight(.medium)
                        Text(error.text).font(.caption.monospaced()).textSelection(.enabled)
                        Text("Dá para importar mesmo assim e corrigir depois: ele aparece na biblioteca com o erro.").font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("Vai ser salvo como") {
                    Text(preview.target).font(.system(.body, design: .monospaced))
                }
                if preview.renamed {
                    Text("Já existe um arquivo com esse nome: o importado ganha um número no fim.").font(.caption).foregroundStyle(.secondary)
                }
                if preview.sameName {
                    Text("Já há um widget seu com o mesmo nome; os dois vão aparecer na biblioteca.").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Importar") {
                    onImport()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    @ViewBuilder
    private func summary(_ manifest: WidgetManifest) -> some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.accentColor.opacity(0.14))
                .frame(width: 40, height: 40)
                .overlay(Image(systemName: manifest.icon).font(.title3).foregroundStyle(Color.accentColor))
            VStack(alignment: .leading, spacing: 3) {
                Text(manifest.name).font(.headline)
                if !manifest.description.isEmpty { Text(manifest.description).foregroundStyle(.secondary) }
                Text("Tamanho \(manifest.size.default.w)×\(manifest.size.default.h) quadros (de \(manifest.size.min.w)×\(manifest.size.min.h) a \(manifest.size.max.w)×\(manifest.size.max.h))")
                    .font(.caption).foregroundStyle(.secondary)
                Text(manifest.options.isEmpty ? "Sem opções" : "Opções: \(manifest.options.map(\.label).joined(separator: ", "))")
                    .font(.caption).foregroundStyle(.secondary)
                Label("Compilou sem erros", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
            }
        }
        if manifest.network {
            Label {
                Text("Este widget declara que usa a internet. Ele roda na página do DeskWeb e pode buscar e enviar dados; importe só se confiar em quem o fez.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.callout)
            .padding(10)
            .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
