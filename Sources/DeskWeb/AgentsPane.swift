import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Agentes: o que os agentes de IA estão fazendo, quais mandam eventos e os avisos na mesa.
struct AgentsPane: View {
    @ObservedObject var agents: AgentsController
    @Environment(\.locale) private var locale
    /// Sessão com o apelido do projeto sendo editado.
    @State private var renaming: String?
    @State private var alias = ""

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
                if shown.isEmpty {
                    VStack(spacing: 4) {
                        Text("Nenhum agente trabalhando").fontWeight(.medium)
                        Text("Abra um agente conectado e a sessão aparece aqui e no widget Agentes.").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)
                }
                ForEach(shown.prefix(8)) { session in
                    if renaming == session.id { aliasEditor(session) } else {
                    HStack(spacing: 12) {
                        HStack(spacing: 7) {
                            Circle().fill(color(session.state)).frame(width: 8, height: 8)
                            Text(name(session.state))
                        }
                        .frame(width: 130, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                if session.pinned == true { Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary).accessibilityLabel(Text("Fixado")) }
                                Text(verbatim: session.project).fontWeight(.medium)
                                if let folder = session.folder { Text(verbatim: "(\(folder))").foregroundStyle(.secondary) }
                                Text(verbatim: Self.names[session.source] ?? session.source).foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                            if let detail = progress(session) {
                                Text(verbatim: detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        ago(session.since, now)
                        menu(session)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .contain)
                    }
                    Divider()
                }
                more(shown.count)
                mutedList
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

    private var shown: [AgentSession] { agents.sessions.filter { $0.muted != true } }

    private func progress(_ session: AgentSession) -> String? {
        var parts: [String] = []
        if let count = session.subagents {
            parts.append(count == 1 ? String(localized: "1 subagente", bundle: .ui) : String(localized: "\(count) subagentes", bundle: .ui))
        }
        if let tasks = session.tasks { parts.append(String(localized: "\(tasks.done) de \(tasks.total) tarefas", bundle: .ui)) }
        // Por último: é ele que corta quando não cabe.
        if let detail = session.detail, !detail.isEmpty { parts.append(detail) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func menu(_ session: AgentSession) -> some View {
        Menu {
            Button("Dar apelido ao projeto") {
                alias = session.folder == nil ? "" : session.project
                renaming = session.id
            }
            Button(session.pinned == true ? "Desafixar projeto" : "Fixar projeto") {
                agents.editProject(of: session) { $0.pinned = session.pinned != true }
            }
            Divider()
            Button("Silenciar esta sessão") { agents.setMuted(true, session: session.id) }
            Button("Silenciar projeto") { agents.editProject(of: session) { $0.muted = true } }
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Text("Opções de \(session.project)"))
    }

    private func aliasEditor(_ session: AgentSession) -> some View {
        let folder = session.folder ?? session.project
        let save = {
            agents.editProject(of: session) { $0.alias = String(alias.prefix(40)) }
            renaming = nil
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Apelido de \(folder)")
                TextField(folder, text: $alias).onSubmit(save).frame(maxWidth: 220).accessibilityLabel(Text("Apelido de \(folder)"))
                Button("Salvar", action: save).buttonStyle(.borderedProminent)
                Button("Cancelar") { renaming = nil }
            }
            Text("Aparece aqui e nos widgets. O nome da pasta não muda.").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var mutedList: some View {
        let projects = agents.settings.projects.filter(\.muted)
        // As de um projeto silenciado voltam com ele.
        let sessions = agents.sessions.filter { session in
            session.muted == true && !projects.contains { session.cwd == $0.path || session.cwd?.hasPrefix($0.path + "/") == true || session.project == $0.path }
        }
        if !projects.isEmpty || !sessions.isEmpty {
            DisclosureGroup("Silenciados (\(projects.count + sessions.count))") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(projects) { project in
                        let folder = (project.path as NSString).lastPathComponent
                        muted(project.alias.isEmpty ? folder : "\(project.alias) (\(folder))", "Projeto") { agents.unmute(project: project.path) }
                    }
                    ForEach(sessions) { session in
                        muted(session.project, "Sessão, até ela terminar") { agents.setMuted(false, session: session.id) }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            Divider()
        }
    }

    private func muted(_ name: String, _ what: LocalizedStringKey, show: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: name).lineLimit(1)
            Text(what).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Voltar a mostrar", action: show).accessibilityLabel(Text("Voltar a mostrar \(name)"))
        }
    }

    // MARK: - Agentes de código

    private static let names = ["claude": "Claude Code", "codex": "Codex", "cursor": "Cursor", "agy": "Antigravity",
                                "gemini": "Gemini CLI", "copilot": "Copilot CLI", "opencode": "OpenCode"]

    private var codingAgents: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "De onde vêm as sessões")
            Card {
                source("claude", "Avisa quando começa, espera você e termina, com os subagentes e as tarefas.")
                source("codex", "Avisa só quando termina.")
                source("cursor", "Avisa quando começa, usa ferramentas e termina, no editor e no cursor-agent.")
                source("agy", "Avisa quando começa, usa ferramentas e termina.")
                source("gemini", "Avisa quando começa, usa ferramentas, espera você e termina.")
                source("copilot", "Avisa quando começa, usa ferramentas, espera você e termina.")
                source("opencode", "Avisa quando começa, usa ferramentas, espera você e termina.")
                DisclosureGroup("Arquivos que o DeskWeb altera") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Conectar acrescenta os avisos do DeskWeb ao arquivo do agente e guarda uma cópia ao lado. No Copilot e no OpenCode o arquivo é só do DeskWeb.")
                        Text(verbatim: ["claude", "codex", "cursor", "agy", "gemini", "copilot", "opencode"]
                            .map { "\(Self.names[$0]!): ~/\(AgentsController.files[$0]!)" }.joined(separator: "\n"))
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

    @ViewBuilder private func source(_ id: String, _ help: LocalizedStringKey) -> some View {
        let name = Self.names[id]!, state = agents.hooks[id] ?? .off
        SettingsRow(verbatim: name, state == .outdated ? "Conecte de novo para ver subagentes e tarefas." : help) {
            HStack(spacing: 8) {
                switch state {
                case .off:
                    Button("Conectar") { agents.connect(id, name: name) }.buttonStyle(.borderedProminent).accessibilityLabel(Text("Conectar \(name)"))
                case .outdated:
                    Button("Atualizar") { agents.connect(id, name: name) }.buttonStyle(.borderedProminent).accessibilityLabel(Text("Atualizar \(name)"))
                case .connected:
                    Label("Conectado", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
                if state != .off, id != "codex" { // o notify do Codex sai à mão, do config.toml
                    Button("Remover") { agents.disconnect(id, name: name) }.accessibilityLabel(Text("Remover \(name)"))
                }
            }
        }
        Divider()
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
