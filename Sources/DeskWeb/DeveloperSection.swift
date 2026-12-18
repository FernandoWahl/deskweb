import AppKit
import DeskWebCore
import SwiftUI

/// Seção Desenvolvedor em Ajustes › Geral e Sobre, liberada com 4 cliques no ícone do app.
struct DeveloperSection: View {
    @ObservedObject var lab: LabServer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: "Desenvolvedor")
                Spacer()
                Button("Esconder") { lab.developerMode = false }
                    .buttonStyle(.link).font(.caption)
            }
            Card {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Manter o Lab ativo")
                        Text("O app roda o Lab do projeto (npm run dev em web/) enquanto estiver aberto e o reinicia se cair. Se o Lab já estiver rodando no terminal, usa esse.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Toggle("Manter o Lab ativo", isOn: $lab.keepAlive).labelsHidden().toggleStyle(.switch)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                Divider()
                HStack(spacing: 10) {
                    statusView
                    Spacer()
                    Button("Abrir o Lab") { lab.open() }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                Divider()
                folderRow
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
        }
        .frame(maxWidth: 520)
    }

    @ViewBuilder private var statusView: some View {
        switch lab.status {
        case .off:
            Image(systemName: "circle").foregroundStyle(.secondary)
            Text("Parado").foregroundStyle(.secondary)
        case .starting:
            ProgressView().controlSize(.small)
            Text("Iniciando…").foregroundStyle(.secondary)
        case .running(let external):
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text(external ? "Rodando (aberto no terminal) em localhost:\(String(Lab.port))" : "Rodando em localhost:\(String(Lab.port))")
                .foregroundStyle(.secondary)
        case .failed(let message):
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(.caption).foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var folderRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pasta do projeto")
                Text(lab.sourceRoot?.path ?? String(localized: "Nenhuma: escolha a pasta do DeskWeb.", bundle: .ui))
                    .font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                if let problem = lab.problem {
                    Text(LabServer.message(for: problem)).font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if !lab.sourceOverride.isEmpty, lab.bundledRoot != nil {
                Button("Usar a do build") { lab.sourceOverride = "" }.buttonStyle(.link)
            }
            Button("Escolher…") { chooseFolder() }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = lab.sourceRoot
        panel.prompt = String(localized: "Usar esta pasta", bundle: .ui)
        if panel.runModal() == .OK, let url = panel.url { lab.sourceOverride = url.path }
    }
}
