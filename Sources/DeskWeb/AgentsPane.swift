import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Agentes: conexão local, hooks do Claude Code, do Codex, do Cursor e do Antigravity, MCP, e o que chegou.
struct AgentsPane: View {
    @ObservedObject var agents: AgentsController
    @State private var portText = ""
    @State private var showToken = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Mostre na mesa o que os seus agentes de IA estão fazendo, receba cards de scripts, do n8n e da CI, e deixe um agente mexer na mesa pelo MCP. Os widgets Agentes, Resumo dos agentes e Avisos na mesa estão na galeria.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            connection
            if agents.settings.enabled {
                codingAgents
                mcp
                received
            }
            if let message = agents.message {
                Label(message, systemImage: "info.circle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear {
            portText = String(agents.settings.port)
            agents.refreshInstalled()
        }
    }

    // MARK: - Conexão local

    private var connection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Conexão local")
            Card {
                row("Receber agentes e cards", "Só neste Mac (127.0.0.1). Desligado, nada escuta na rede.") {
                    Toggle("Receber agentes e cards", isOn: binding(\.enabled)).toggleStyle(.switch)
                }
                if agents.settings.enabled {
                    Divider()
                    row("Situação", nil) { statusLabel }
                    Divider()
                    row("Endereço", nil) {
                        HStack(spacing: 8) {
                            Text(verbatim: agents.address).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            copyButton(agents.address)
                        }
                    }
                    Divider()
                    row("Porta", "De 1024 a 65535. Mudar reinicia a conexão e quem usa a porta antiga perde o acesso.") {
                        HStack(spacing: 8) {
                            TextField("Porta", text: $portText)
                                .frame(width: 70)
                                .onSubmit(applyPort)
                            Button("Aplicar", action: applyPort)
                                .disabled(Int(portText) == agents.settings.port)
                        }
                    }
                    Divider()
                    row("Token", "Vai no cabeçalho Authorization: Bearer. Gerar outro desconecta quem usa o antigo (os hooks se atualizam sozinhos).") {
                        HStack(spacing: 8) {
                            Text(verbatim: showToken ? agents.settings.token : masked(agents.settings.token))
                                .font(.system(.body, design: .monospaced))
                                .textSelection(.enabled)
                            Button(showToken ? "Ocultar" : "Mostrar") { showToken.toggle() }
                            copyButton(agents.settings.token)
                            Button("Gerar outro") { agents.regenerateToken() }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var statusLabel: some View {
        switch agents.status {
        case .running(let port):
            Label(String(localized: "Ouvindo na porta \(port)", bundle: .ui), systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .starting:
            Label("Ligando…", systemImage: "hourglass")
        case .failed(let reason):
            Label(reason, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .stopped:
            Label("Desligado", systemImage: "pause.circle")
        }
    }

    // MARK: - Agentes de código

    private var codingAgents: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Agentes de código")
            Card {
                row("Claude Code", "Acrescenta hooks ao ~/.claude/settings.json (com backup ao lado) para avisar início, espera e fim de cada sessão.") {
                    HStack(spacing: 8) {
                        if agents.claudeInstalled {
                            Label("Instalado", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            Button("Remover") { agents.removeClaudeHooks() }
                        } else {
                            Button("Instalar hooks") { agents.installClaudeHooks() }.buttonStyle(.borderedProminent)
                        }
                    }
                }
                Divider()
                row("Codex", "Acrescenta notify ao ~/.codex/config.toml (com backup ao lado) para avisar quando termina a vez.") {
                    if agents.codexInstalled {
                        Label("Instalado", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Configurar notify") { agents.installCodexNotify() }
                    }
                }
                Divider()
                row("Cursor", "Acrescenta hooks ao ~/.cursor/hooks.json (com backup ao lado) para avisar início, ferramentas e fim de cada conversa, no editor e no cursor-agent.") {
                    HStack(spacing: 8) {
                        if agents.cursorInstalled {
                            Label("Instalado", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            Button("Remover") { agents.removeCursorHooks() }
                        } else {
                            Button("Instalar hooks") { agents.installCursorHooks() }
                        }
                    }
                }
                Divider()
                row("Antigravity (agy)", "Acrescenta o grupo deskweb ao ~/.gemini/config/hooks.json (com backup ao lado) para avisar quando o agy começa, usa ferramentas e termina a vez.") {
                    HStack(spacing: 8) {
                        if agents.antigravityInstalled {
                            Label("Instalado", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            Button("Remover") { agents.removeAntigravityHooks() }
                        } else {
                            Button("Instalar hooks") { agents.installAntigravityHooks() }
                        }
                    }
                }
                Divider()
                row("Esquecer sessões terminadas depois de", nil) {
                    Picker("Esquecer sessões terminadas depois de", selection: binding(\.forgetAfterMinutes)) {
                        Text("10 min").tag(10)
                        Text("30 min").tag(30)
                        Text("1 hora").tag(60)
                        Text("4 horas").tag(240)
                    }
                    .frame(width: 110)
                }
            }
            Text("Outro agente ou script pode mandar o próprio formato para /v1/agents/events. Veja a API em docs/API.md.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - MCP

    private var mcp: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "MCP: agentes mexem na mesa")
            Card {
                row("Adicionar ao Claude Code", "Rode no Terminal. O comando já leva o token.") {
                    HStack(spacing: 8) {
                        Text(verbatim: "claude mcp add … deskweb \(agents.address)/mcp")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                        copyButton(agents.claudeMCPCommand, title: "Copiar comando")
                    }
                }
                Divider()
                row("Outros clientes", "Cursor, Claude Desktop e outros: transporte HTTP no endereço abaixo, com o cabeçalho Authorization: Bearer <token>.") {
                    HStack(spacing: 8) {
                        Text(verbatim: "\(agents.address)/mcp").font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        copyButton("\(agents.address)/mcp")
                    }
                }
                Divider()
                row("Pôr cards na mesa", nil) {
                    Toggle("Pôr cards na mesa", isOn: binding(\.allowCards)).toggleStyle(.switch)
                }
                Divider()
                row("Criar, editar e pôr widgets nas telas", "Cada mudança gera um aviso no widget Avisos na mesa.") {
                    Toggle("Criar, editar e pôr widgets nas telas", isOn: binding(\.allowWidgets)).toggleStyle(.switch)
                }
                Divider()
                row("Trocar a URL das telas e o perfil", nil) {
                    Toggle("Trocar a URL das telas e o perfil", isOn: binding(\.allowScreens)).toggleStyle(.switch)
                }
            }
        }
    }

    // MARK: - O que chegou

    private var received: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Agora na mesa")
            Card {
                row("Sessões de agentes", nil) {
                    HStack(spacing: 8) {
                        Text(verbatim: String(agents.sessions.count)).monospacedDigit()
                        Button("Esquecer todas") { agents.forgetSessions() }.disabled(agents.sessions.isEmpty)
                    }
                }
                ForEach(agents.sessions.prefix(8)) { session in
                    Divider()
                    HStack(spacing: 8) {
                        Circle().fill(color(session.state)).frame(width: 8, height: 8)
                        Text(verbatim: session.project).fontWeight(.medium)
                        Text(verbatim: session.source).font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: session.detail ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                }
                Divider()
                row("Avisos na mesa", nil) {
                    HStack(spacing: 8) {
                        Text(verbatim: String(agents.cards.count)).monospacedDigit()
                        Button("Limpar") { agents.clearCards() }.disabled(agents.cards.isEmpty)
                    }
                }
                ForEach(agents.cards.prefix(8)) { card in
                    Divider()
                    HStack(spacing: 8) {
                        Text(verbatim: card.title).fontWeight(.medium).lineLimit(1)
                        Text(verbatim: card.source ?? "").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            agents.removeCardFromSettings(card.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .help(String(localized: "Tirar da mesa", bundle: .ui))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                }
            }
        }
    }

    // MARK: - Auxiliares

    private func binding<T>(_ key: WritableKeyPath<AgentSettings, T>) -> Binding<T> {
        Binding(get: { agents.settings[keyPath: key] }, set: { value in agents.update { $0[keyPath: key] = value } })
    }

    private func applyPort() {
        guard let port = Int(portText), (1024...65535).contains(port) else {
            agents.message = String(localized: "Porta inválida: use um número de 1024 a 65535.", bundle: .ui)
            portText = String(agents.settings.port)
            return
        }
        agents.update { $0.port = port }
    }

    private func masked(_ token: String) -> String {
        token.count > 8 ? String(token.prefix(3)) + String(repeating: "•", count: 12) + String(token.suffix(4)) : token
    }

    private func copyButton(_ text: String, title: LocalizedStringKey = "Copiar") -> some View {
        Button(title) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    private func color(_ state: AgentState) -> Color {
        switch state {
        case .working: return .blue
        case .waiting: return .orange
        case .done: return .green
        case .error: return .red
        case .idle: return .gray
        }
    }

    private func row<Control: View>(_ title: LocalizedStringKey, _ subtitle: LocalizedStringKey?, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            control().labelsHidden().fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
