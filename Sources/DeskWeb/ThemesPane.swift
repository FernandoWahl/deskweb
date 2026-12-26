import DeskWebCore
import SwiftUI

/// Ajustes › Temas: os prontos, os recebidos e o arquivo para compartilhar a mesa.
struct ThemesPane: View {
    @ObservedObject var themes: ThemesController
    private let columns = [GridItem(.adaptive(minimum: 210), spacing: 14, alignment: .top)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Temas").font(.title2.weight(.semibold))
                    Text("Papel de parede, widgets e posições num clique. Cada tema vira um perfil; os seus ficam como estão.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("Abrir tema…") { themes.chooseFile() }
                Button("Compartilhar minha mesa…") { themes.isSharing = true }
            }
            if let notice = themes.notice {
                HStack {
                    Label { Text(verbatim: notice.text) } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                    Spacer()
                    if let previous = notice.previous.flatMap(themes.store.profile) {
                        Button("Voltar para “\(previous.name)”") { themes.goBack() }
                    }
                }
                .padding(12)
                .background(Color.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if let error = themes.error {
                Label { Text(verbatim: error) } icon: { Image(systemName: "exclamationmark.triangle.fill") }.foregroundStyle(.red)
            }
            if themes.isWorking { ProgressView().controlSize(.small) }
            Text("Prontos").font(.headline)
            LazyVGrid(columns: columns, spacing: 14) { ForEach(themes.builtIn, content: card) }
            Text("Recebidos").font(.headline)
            if themes.received.isEmpty {
                Text("Os temas que você abrir e guardar aparecem aqui.").foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: columns, spacing: 14) { ForEach(themes.received, content: card) }
            }
        }
        .padding(24)
        .disabled(themes.isWorking)
        .sheet(item: $themes.reviewing) { ThemeReview(themes: themes, choice: $0) }
        .sheet(isPresented: $themes.isSharing) { ThemeShare(themes: themes) }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { $0.pathExtension.lowercased() == Theme.fileExtension }) else { return false }
            themes.open(url)
            return true
        }
    }

    private func card(_ choice: ThemesController.Choice) -> some View {
        let isActive = choice.profileID == themes.activeProfile
        return VStack(alignment: .leading, spacing: 10) {
            ThemePreview(theme: choice.theme, url: themes.previewURL(choice.theme))
            HStack {
                Text(verbatim: choice.theme.name).font(.headline)
                Spacer()
                if isActive { Text("Em uso").font(.caption.weight(.semibold)).foregroundStyle(.green) }
            }
            Text(verbatim: themes.contents(choice.theme).joined(separator: ", "))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
            HStack {
                Button(choice.isBuiltIn ? String(localized: "Usar tema", bundle: .ui) : String(localized: "Ver e usar…", bundle: .ui)) {
                    themes.reviewing = choice
                }
                .disabled(isActive)
                Spacer()
                if !choice.isBuiltIn { Button("Apagar") { themes.delete(choice) } }
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(isActive ? Color.accentColor : Color(nsColor: .separatorColor)))
    }
}

/// A prévia do papel de parede com os widgets por cima, em quadros.
struct ThemePreview: View {
    let theme: Theme
    let url: URL?
    /// Grade de uma tela comum; só para desenhar.
    private static let grid = (columns: 14.0, rows: 8.0)

    var body: some View {
        WallpaperPreviewImage(url: url, icon: "photo")
            .overlay {
                GeometryReader { area in
                    let cell = CGSize(width: area.size.width / Self.grid.columns, height: area.size.height / Self.grid.rows)
                    ForEach(theme.layout.widgets) { item in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(.black.opacity(0.45))
                            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(.white.opacity(0.35)))
                            .frame(width: max(0, CGFloat(item.w) * cell.width - 3), height: max(0, CGFloat(item.h) * cell.height - 3))
                            .offset(x: CGFloat(item.x) * cell.width + 3, y: CGFloat(item.y) * cell.height + 3)
                    }
                }
                .clipped()
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Confirmação antes de usar: o que vem no tema e o que não é da Galeria.
private struct ThemeReview: View {
    @ObservedObject var themes: ThemesController
    let choice: ThemesController.Choice
    @State private var accepted: Set<String> = []
    @State private var shown: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let unknown = themes.unknownFiles(choice.theme)
        VStack(alignment: .leading, spacing: 14) {
            Text("Usar o tema “\(choice.theme.name)”?").font(.title3.weight(.semibold))
            if !choice.theme.author.isEmpty { Text("Feito por \(choice.theme.author)").foregroundStyle(.secondary) }
            ThemePreview(theme: choice.theme, url: themes.previewURL(choice.theme)).frame(maxWidth: 340)
            Text(verbatim: themes.contents(choice.theme).joined(separator: ", ")).fixedSize(horizontal: false, vertical: true)
            Text("Vira o perfil “\(choice.theme.name)” e entra em todas as telas agora. O perfil “\(themes.store.activeProfile.name)” fica como está. A cidade continua a sua.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if choice.theme.layout.widgets.contains(where: { $0.widget == "user:github-prs" }) {
                Text("Pull requests precisa de uma conta do GitHub em Ajustes › Contas.").foregroundStyle(.secondary)
            }
            if !unknown.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Este tema traz código que não é da Galeria. Inclua só se você confia em quem mandou.", systemImage: "exclamationmark.shield")
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(unknown, id: \.name) { file in
                        HStack {
                            Toggle(isOn: Binding(get: { accepted.contains(file.name) },
                                                 set: { if $0 { accepted.insert(file.name) } else { accepted.remove(file.name) } })) {
                                Text("Incluir \(file.name)")
                            }
                            Spacer()
                            Button("Ver o código") { shown = shown == file.name ? nil : file.name }.controlSize(.small)
                        }
                        if shown == file.name {
                            ScrollView {
                                Text(verbatim: file.source).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            }
                            .frame(height: 160)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .padding(12)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            HStack {
                Button("Cancelar", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if choice.key == nil {
                    Button("Só guardar") {
                        themes.keep(choice)
                        dismiss()
                    }
                }
                Button("Usar tema") {
                    dismiss()
                    themes.use(choice, accepted: accepted)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 480)
    }
}

/// O que vai e o que nunca vai no arquivo.
private struct ThemeShare: View {
    @ObservedObject var themes: ThemesController
    @State private var name = ""
    @State private var author = ""
    @State private var includesMedia = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let draft = try? themes.draft()
        let own = draft.map { ($0.widgetFiles.keys.sorted() + $0.wallpaperFiles.keys.sorted()) } ?? []
        let media = themes.sharedMedia.count
        VStack(alignment: .leading, spacing: 14) {
            Text("Compartilhar minha mesa").font(.title3.weight(.semibold))
            Form {
                TextField("Nome do tema", text: $name)
                TextField("Seu nome (opcional)", text: $author)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Vai no arquivo").font(.headline)
                Text(verbatim: draft.map { themes.contents($0).joined(separator: ", ") } ?? "").fixedSize(horizontal: false, vertical: true)
                if !own.isEmpty {
                    Text("O código do que não é da Galeria: \(own.joined(separator: ", ")). Se você escreveu alguma chave nele, tire antes.")
                        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                if media > 0 {
                    Toggle("Incluir fotos e vídeos (\(media))", isOn: $includesMedia)
                    Text("Vão como estão, até 100 MB, com o que a câmera gravou neles, como o lugar da foto.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Nunca vai").font(.headline)
                Text("Contas, chaves e senhas, calendários, sua cidade, as URLs das telas, atalhos e o texto das notas e listas.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let error = themes.error { Text(verbatim: error).foregroundStyle(.red) }
            HStack {
                Text("Abre no Mac e no Windows.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Salvar arquivo…") { themes.share(name: name, author: author, includesMedia: includesMedia) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || themes.isWorking)
            }
        }
        .padding(22)
        .frame(width: 480)
    }
}
