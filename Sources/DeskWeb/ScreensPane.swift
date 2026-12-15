import DeskWebCore
import SwiftUI

struct ScreensPane: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "URL padrão")
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Usada por toda tela sem URL própria, inclusive telas novas").fontWeight(.medium)
                        URLField(text: $model.defaultURL, prompt: "Vazio = página padrão do DeskWeb", error: model.defaultError)
                    }
                    .padding(14)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Telas conectadas")
                Card {
                    ForEach(Array($model.connected.enumerated()), id: \.element.id) { offset, $row in
                        if offset > 0 { Divider() }
                        ScreenRow(row: $row, meta: model.meta(for: row.id), actionTitle: "Recarregar", actionSymbol: "arrow.clockwise") {
                            model.reloadScreen(id: row.id)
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
                            ScreenRow(row: $row, meta: "Desconectada", actionTitle: "Esquecer", actionSymbol: "trash") {
                                model.forget(id: row.id)
                            }
                        }
                    }
                }
            }

            Text("Aceita https://site.com, site.com, localhost:5173 ou ~/pasta/pagina.html. Campo vazio na tela = usa a URL padrão. Telas desconectadas ficam salvas e voltam com a mesma URL.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ScreenRow: View {
    @Binding var row: SettingsModel.ScreenRow
    let meta: String
    let actionTitle: String
    let actionSymbol: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "display")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(row.name).fontWeight(.semibold)
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                    Spacer()
                    Button(action: action) { Label(actionTitle, systemImage: actionSymbol) }
                        .controlSize(.small)
                }
                URLField(text: $row.url, prompt: "Usa a URL padrão", error: row.error)
                Text(row.id)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }
        }
        .padding(14)
    }
}

// MARK: - Página padrão
