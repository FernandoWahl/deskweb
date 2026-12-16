import DeskWebCore
import SwiftUI

// Peças comuns das galerias unificadas (Papéis de parede e Galeria de widgets): filtros, selos, voltar e "sem prévia".

extension CatalogFilter {
    var title: String {
        switch self {
        case .all: return String(localized: "Todos", bundle: .ui)
        case .installed: return String(localized: "Instalados", bundle: .ui)
        case .available: return String(localized: "Disponíveis", bundle: .ui)
        case .mine: return String(localized: "Seus", bundle: .ui)
        case .updates: return String(localized: "Com atualização", bundle: .ui)
        }
    }
}

/// Filtro por estado (com a contagem), o menu de categorias e a busca. "Seus" e "Com atualização" só aparecem quando há algum.
struct CatalogFilterBar<Categories: View>: View {
    @Binding var filter: CatalogFilter
    @Binding var query: String
    let counts: [CatalogFilter: Int]
    let searchPrompt: LocalizedStringKey
    @ViewBuilder let categories: Categories

    private var shown: [CatalogFilter] {
        CatalogFilter.allCases.filter { [.all, .installed, .available].contains($0) || (counts[$0] ?? 0) > 0 || filter == $0 }
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(shown, id: \.self) { item in
                    Button { filter = item } label: {
                        Text(verbatim: "\(item.title) \(counts[item] ?? 0)")
                            .font(.caption.weight(filter == item ? .semibold : .regular))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(filter == item ? Color(nsColor: .controlBackgroundColor) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .shadow(color: .black.opacity(filter == item ? 0.12 : 0), radius: 1, y: 0.5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == item ? .isSelected : [])
                }
            }
            .padding(2)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .fixedSize()
            categories
            Spacer(minLength: 8)
            TextField(searchPrompt, text: $query)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 200)
        }
    }
}

/// Selo de estado nos cards e no detalhe.
struct CatalogBadge: View {
    enum Kind { case active, installed, update, mine, available, error }
    let kind: Kind

    private var text: String {
        switch kind {
        case .active: return String(localized: "Em uso", bundle: .ui)
        case .installed: return String(localized: "Instalado", bundle: .ui)
        case .update: return String(localized: "Atualização", bundle: .ui)
        case .mine: return String(localized: "Seu", bundle: .ui)
        case .available: return String(localized: "Não instalado", bundle: .ui)
        case .error: return String(localized: "Erro", bundle: .ui)
        }
    }

    private var color: Color {
        switch kind {
        case .active, .installed: return .green
        case .update: return .orange
        case .mine: return .purple
        case .available: return .secondary
        case .error: return .red
        }
    }

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, kind == .available ? 0 : 7)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(kind == .available ? Color.clear : color.opacity(0.16), in: Capsule())
            .fixedSize()
    }
}

/// "‹ Papéis de parede": volta do detalhe para a grade.
struct CatalogBackButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label { Text(verbatim: title) } icon: { Image(systemName: "chevron.left") }
                .font(.callout.weight(.semibold))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .keyboardShortcut(.cancelAction)
    }
}

/// Área de prévia de um widget sem imagem (os seus, que não vêm da Galeria).
struct NoPreview: View {
    var iconSize: CGFloat = 26
    var showsText = true

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: iconSize, weight: .light))
            if showsText {
                Text("Sem prévia").font(.caption)
            }
        }
        .foregroundStyle(.white.opacity(0.75))
        .accessibilityElement(children: .combine)
    }
}
