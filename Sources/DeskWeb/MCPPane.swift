import DeskWebCore
import SwiftUI

/// Ajustes › MCP: como ligar um agente à mesa e o que ele pode fazer nela.
struct MCPPane: View {
    @ObservedObject var agents: AgentsController
    @State private var client = Client.claude

    private enum Client { case claude, others }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PaneIntro(text: "Deixe um agente de IA mexer na sua mesa: criar widgets, pôr avisos, trocar o perfil e fazer backup.")
            AgentsConnection(agents: agents)
            if agents.settings.enabled {
                connect
                permissions
            }
            AgentsMessage(agents: agents)
        }
    }

    private var connect: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: "Conectar um agente")
                Spacer()
                Picker("Conectar um agente", selection: $client) {
                    Text(verbatim: "Claude Code").tag(Client.claude)
                    Text("Cursor e outros").tag(Client.others)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    switch client {
                    case .claude:
                        Text("Cole no Terminal e abra uma sessão nova do Claude Code.")
                        snippet(agents.claudeMCPCommand, copy: "Copiar comando")
                    case .others:
                        Text("No Cursor, cole em ~/.cursor/mcp.json. Se o arquivo já tiver servidores, junte só a parte deskweb. Outros clientes usam o mesmo endereço e cabeçalho, com transporte HTTP.")
                            .fixedSize(horizontal: false, vertical: true)
                        snippet(agents.mcpConfiguration, copy: "Copiar configuração")
                    }
                    Text("A cópia já leva o token. Trate como senha.").font(.caption).foregroundStyle(.secondary)
                }
                .padding(14)
            }
        }
    }

    /// Na tela o token fica escondido; a cópia leva o de verdade.
    private func snippet(_ text: String, copy: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: text.replacingOccurrences(of: agents.settings.token, with: agents.maskedToken))
                .font(.system(.caption, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            CopyButton(text: text, title: copy).buttonStyle(.borderedProminent).fixedSize()
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "O que o agente pode fazer")
            Card {
                permission("eye", "Ver a mesa", "Telas, perfis, widgets, sessões e avisos.", "get_desk") { always }
                Divider()
                permission("archivebox", "Fazer backup", "Na pasta que você disser ou na de Backup › Automático. As contas ficam de fora.", "create_backup") { always }
                Divider()
                permission("bell", "Pôr avisos na mesa", "Criar, atualizar e tirar avisos, e esperar sua resposta nos que têm botões.", "post_card, remove_card, wait_for_answer") {
                    Toggle("Pôr avisos na mesa", isOn: agents.binding(\.allowCards)).toggleStyle(.switch)
                }
                Divider()
                permission("square.grid.2x2", "Mexer nos widgets", "Criar, editar, apagar, pôr nas telas, mudar de lugar e ver uma foto de como ficou.",
                           "get_widget_guide, read_widget, save_widget, add_widget_to_screen, remove_widget_from_screen, update_widget_on_screen, delete_widget, take_screenshot") {
                    Toggle("Mexer nos widgets", isOn: agents.binding(\.allowWidgets)).toggleStyle(.switch)
                }
                Divider()
                permission("display.2", "Trocar telas e perfil", "Mudar a página de uma tela e o perfil ativo.", "set_screen_url, activate_profile") {
                    Toggle("Trocar telas e perfil", isOn: agents.binding(\.allowScreens)).toggleStyle(.switch)
                }
            }
            Text("Cada mudança feita por um agente vira um aviso na mesa por 10 minutos.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var always: some View { Text("Sempre").foregroundStyle(.secondary) }

    private func permission<Control: View>(_ icon: String, _ title: LocalizedStringKey, _ help: LocalizedStringKey, _ tools: String,
                                           @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(help).font(.caption).foregroundStyle(.secondary)
                Text(verbatim: tools).font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            control().labelsHidden().fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}
