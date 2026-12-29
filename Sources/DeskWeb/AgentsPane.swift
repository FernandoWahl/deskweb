import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Agentes: o que os agentes de IA estão fazendo, quais mandam eventos e os avisos na mesa.
struct AgentsPane: View {
    @ObservedObject var agents: AgentsController
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PaneIntro(text: "Veja na mesa o que seus agentes de IA estão fazendo e quem espera você. Os widgets Agentes, Resumo dos agentes e Avisos na mesa estão na Galeria.")
            AgentsConnection(agents: agents)
            if agents.settings.enabled {
                TimelineView(.periodic(from: .now, by: 30)) { timeline in
                    VStack(alignment: .leading, spacing: 18) {
                        sessions(now: timeline.date)
                        codingAgents
                        cards(now: timeline.date)
                    }
                }
            }
            AgentsMessage(agents: agents)
        }
        .onAppear { agents.refreshInstalled() }
    }

    // MARK: - Sessões

    private func sessions(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Agora", button: "Esquecer todas", disabled: agents.sessions.isEmpty) { agents.forgetSessions() }
            Card {
                if agents.sessions.isEmpty {
                    VStack(spacing: 4) {
                        Text("Nenhum agente trabalhando").fontWeight(.medium)
                        Text("Abra um agente conectado e a sessão aparece aqui e no widget Agentes.").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)
                }
                ForEach(agents.sessions.prefix(8)) { session in
                    HStack(spacing: 12) {
                        HStack(spacing: 7) {
                            Circle().fill(color(session.state)).frame(width: 8, height: 8)
                            Text(name(session.state))
                        }
                        .frame(width: 130, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(verbatim: session.project).fontWeight(.medium)
                                Text(verbatim: Self.names[session.source] ?? session.source).foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                            if let detail = session.detail, !detail.isEmpty {
                                Text(verbatim: detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        ago(session.since, now)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                    Divider()
                }
                more(agents.sessions.count)
                SettingsRow("Esquecer sessões terminadas depois de") {
                    Picker("Esquecer sessões terminadas depois de", selection: agents.binding(\.forgetAfterMinutes)) {
                        Text("10 min").tag(10)
                        Text("30 min").tag(30)
                        Text("1 hora").tag(60)
                        Text("4 horas").tag(240)
                    }
                }
            }
        }
    }

    // MARK: - Agentes de código

    private static let names = ["claude": "Claude Code", "codex": "Codex", "cursor": "Cursor", "agy": "Antigravity"]

    private var codingAgents: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "De onde vêm as sessões")
            Card {
                source("Claude Code", "Avisa quando começa, espera você e termina.", agents.claudeInstalled,
                       connect: agents.installClaudeHooks, remove: agents.removeClaudeHooks)
                Divider()
                source("Codex", "Avisa só quando termina.", agents.codexInstalled, connect: agents.installCodexNotify)
                Divider()
                source("Cursor", "Avisa quando começa, usa ferramentas e termina, no editor e no cursor-agent.", agents.cursorInstalled,
                       connect: agents.installCursorHooks, remove: agents.removeCursorHooks)
                Divider()
                source("Antigravity (agy)", "Avisa quando começa, usa ferramentas e termina.", agents.antigravityInstalled,
                       connect: agents.installAntigravityHooks, remove: agents.removeAntigravityHooks)
                Divider()
                DisclosureGroup("Arquivos que o DeskWeb altera") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Conectar acrescenta os avisos do DeskWeb ao arquivo do agente e guarda uma cópia ao lado.")
                        Text(verbatim: "Claude Code: ~/.claude/settings.json\nCodex: ~/.codex/config.toml\nCursor: ~/.cursor/hooks.json\nAntigravity: ~/.gemini/config/hooks.json")
                            .textSelection(.enabled)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            Text("Outro agente ou script pode mandar o próprio formato para /v1/agents/events. Veja a API em docs/API.md.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func source(_ name: String, _ help: LocalizedStringKey, _ connected: Bool,
                        connect: @escaping () -> Void, remove: (() -> Void)? = nil) -> some View {
        SettingsRow(verbatim: name, help) {
            HStack(spacing: 8) {
                if connected {
                    Label("Conectado", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    if let remove {
                        Button("Remover", action: remove).accessibilityLabel(Text("Remover \(name)"))
                    }
                } else {
                    Button("Conectar", action: connect).buttonStyle(.borderedProminent).accessibilityLabel(Text("Conectar \(name)"))
                }
            }
        }
    }

    // MARK: - Avisos

    private func cards(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Avisos na mesa", button: "Limpar", disabled: agents.cards.isEmpty) { agents.clearCards() }
            Card {
                ForEach(agents.cards.prefix(8)) { card in
                    HStack(spacing: 8) {
                        Text(verbatim: card.title).fontWeight(.medium).lineLimit(1)
                        Text(verbatim: card.source ?? "").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        ago(card.updated, now)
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
                    Divider()
                }
                more(agents.cards.count)
                SettingsRow("Receber de scripts, da CI e do n8n", "O exemplo põe um aviso de teste na mesa. A cópia leva o token: trate como senha.") {
                    CopyButton(text: agents.cardExample, title: "Copiar exemplo")
                }
            }
        }
    }

    // MARK: - Auxiliares

    private func header(_ title: LocalizedStringKey, button: LocalizedStringKey, disabled: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            SectionTitle(text: title)
            Spacer()
            Button(button, action: action).buttonStyle(.link).disabled(disabled)
        }
    }

    /// A lista mostra 8; o resto só é contado.
    @ViewBuilder private func more(_ count: Int) -> some View {
        if count > 8 {
            Text("Mais \(count - 8)").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 14).padding(.vertical, 6)
            Divider()
        }
    }

    private func ago(_ time: EpochMillis, _ now: Date) -> some View {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .named
        // Em minutos, como no Windows; o relógio do outro lado pode estar um pouco adiantado.
        let minutes = min(0, ((Double(time) / 1000 - now.timeIntervalSince1970) / 60).rounded()) * 60
        return Text(verbatim: formatter.localizedString(fromTimeInterval: minutes))
            .font(.caption).foregroundStyle(.secondary).fixedSize()
    }

    private func name(_ state: AgentState) -> LocalizedStringKey {
        switch state {
        case .working: return "Trabalhando"
        case .waiting: return "Esperando você"
        case .done: return "Terminou"
        case .error: return "Erro"
        case .idle: return "Parada"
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
}
