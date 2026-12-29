import AppKit
import DeskWebCore
import SwiftUI

/// Faixa da conexão local, igual em Agentes e em MCP: as duas telas dependem dela.
struct AgentsConnection: View {
    @ObservedObject var agents: AgentsController
    @State private var portText = ""
    @State private var showToken = false
    @State private var showDetails = false

    var body: some View {
        Card {
            HStack(spacing: 12) {
                Image(systemName: icon.name).foregroundStyle(icon.color).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Conexão local")
                    Text(verbatim: status).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if agents.settings.enabled {
                    Button(showDetails ? "Ocultar detalhes" : "Detalhes") { showDetails.toggle() }.buttonStyle(.link)
                }
                Toggle("Conexão local", isOn: agents.binding(\.enabled)).toggleStyle(.switch).labelsHidden()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            if agents.settings.enabled && showDetails { details }
        }
        .onAppear {
            portText = String(agents.settings.port)
            agents.message = nil // o da outra tela
        }
    }

    private var status: String {
        switch agents.status {
        case .running(let port):
            return String(localized: "Ouvindo na porta \(String(port))", bundle: .ui) + ". "
                + String(localized: "Só programas deste computador conseguem usar.", bundle: .ui)
        case .starting: return String(localized: "Ligando…", bundle: .ui)
        case .failed(let reason): return reason
        case .stopped: return String(localized: "Desligada, nada escuta na rede. Ligue para ver seus agentes e usar o MCP.", bundle: .ui)
        }
    }

    private var icon: (name: String, color: Color) {
        switch agents.status {
        case .running: return ("checkmark.circle.fill", .green)
        case .starting: return ("hourglass", .secondary)
        case .failed: return ("exclamationmark.triangle.fill", .orange)
        case .stopped: return ("pause.circle", .secondary)
        }
    }

    @ViewBuilder private var details: some View {
        Divider()
        SettingsRow("Endereço") {
            HStack(spacing: 8) {
                Text(verbatim: agents.address).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                CopyButton(text: agents.address)
            }
        }
        Divider()
        SettingsRow("Porta", "De 1024 a 65535. Mudar reinicia a conexão e quem usa a porta antiga perde o acesso.") {
            HStack(spacing: 8) {
                TextField("Porta", text: $portText)
                    .frame(width: 70)
                    .onSubmit(applyPort)
                Button("Aplicar", action: applyPort)
                    .disabled(Int(portText) == agents.settings.port)
            }
        }
        Divider()
        SettingsRow("Token", "Vai no cabeçalho Authorization: Bearer. Gerar outro desconecta quem usa o antigo (os hooks se atualizam sozinhos).") {
            HStack(spacing: 8) {
                Text(verbatim: showToken ? agents.settings.token : agents.maskedToken)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                Button(showToken ? "Ocultar" : "Mostrar") { showToken.toggle() }
                CopyButton(text: agents.settings.token)
                Button("Gerar outro") { agents.regenerateToken() }
            }
        }
    }

    private func applyPort() {
        guard let port = Int(portText), (1024...65535).contains(port) else {
            agents.message = String(localized: "Porta inválida: use um número de 1024 a 65535.", bundle: .ui)
            portText = String(agents.settings.port)
            return
        }
        agents.update { $0.port = port }
    }
}

struct AgentsMessage: View {
    @ObservedObject var agents: AgentsController

    var body: some View {
        if let message = agents.message {
            Label(message, systemImage: "info.circle").font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PaneIntro: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

struct CopyButton: View {
    let text: String
    var title: LocalizedStringKey = "Copiar"

    var body: some View {
        Button(title) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }
}

/// Uma linha de ajuste: título, explicação e o controle à direita.
struct SettingsRow<Control: View>: View {
    private let title: Text
    private let help: LocalizedStringKey?
    private let control: Control

    init(_ title: LocalizedStringKey, _ help: LocalizedStringKey? = nil, @ViewBuilder control: () -> Control) {
        (self.title, self.help, self.control) = (Text(title), help, control())
    }

    init(verbatim title: String, _ help: LocalizedStringKey? = nil, @ViewBuilder control: () -> Control) {
        (self.title, self.help, self.control) = (Text(verbatim: title), help, control())
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                title
                if let help {
                    Text(help).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            control.labelsHidden().fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

extension AgentsController {
    func binding<T>(_ key: WritableKeyPath<AgentSettings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: key] }, set: { value in self.update { $0[keyPath: key] = value } })
    }

    var maskedToken: String {
        let token = settings.token
        return token.count > 8 ? String(token.prefix(3)) + String(repeating: "•", count: 12) + String(token.suffix(4)) : token
    }
}
