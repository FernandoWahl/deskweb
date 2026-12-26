import DeskWebCore
import SwiftUI

struct AboutPane: View {
    @ObservedObject var updates: UpdateChecker
    @ObservedObject var model: SettingsModel
    @ObservedObject var lab: LabServer
    @State private var taps = SecretTaps()
    @State private var developerUnlocked = false
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    private let shortcuts: [(String, String)] = [
        (String(localized: "Modo interação", bundle: .ui), Shortcut.interactive.display),
        (String(localized: "Abrir ajustes", bundle: .ui), Shortcut.settings.display),
        (String(localized: "Recarregar páginas (com o menu aberto)", bundle: .ui), "⌘R"),
    ]

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                AppIcon(size: 72)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // Easter egg: 4 cliques seguidos liberam a seção Desenvolvedor (Lab local).
                        if taps.tap(), !lab.developerMode {
                            withAnimation { lab.developerMode = true }
                            NSSound(named: "Glass")?.play()
                            developerUnlocked = true
                        }
                    }
                Text("DeskWeb").font(.title2.bold())
                Text("Versão \(AppInfo.version) · \(AppInfo.bundleID)").foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text("Feito por")
                    Link("Fernando Wahl", destination: URL(string: "https://github.com/FernandoWahl")!)
                        .fontWeight(.medium)
                }
                Text("Uma mesa viva: papéis de parede que seguem o céu do seu lugar, widgets, agentes de IA à vista e perfis que trocam sozinhos. Ou qualquer página web de fundo, uma por monitor.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 440)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Geral")
                Card {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Abrir ao iniciar sessão")
                            if LoginItem.needsApproval {
                                Button("Aprovar em Itens de Início…") { LoginItem.openSystemSettings() }
                                    .buttonStyle(.link).font(.caption)
                            } else if let loginError {
                                Text(loginError).font(.caption).foregroundStyle(.red)
                            }
                        }
                        Spacer()
                        Toggle("Abrir ao iniciar sessão", isOn: Binding(get: { opensAtLogin }, set: { setLogin($0) }))
                            .labelsHidden().toggleStyle(.switch)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    Divider()
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Manter o modo interação sempre ligado")
                            Text(model.interactionPinned
                                 ? "A página fica por cima da mesa e recebe cliques o tempo todo, também depois de reabrir o app. O botão direito abre o menu da mesa; com a página pausada, um clique a retoma."
                                 : "Para ligar, os ícones do Finder saem da mesa: a página fica por cima deles. Os arquivos continuam na pasta Mesa.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Toggle("Manter o modo interação sempre ligado", isOn: Binding(get: { model.interactionPinned }, set: { model.setInteractionPinned($0) }))
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    Divider()
                    updatesRow
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
            }
            .frame(maxWidth: 520)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Atalhos")
                Card {
                    ForEach(Array(shortcuts.enumerated()), id: \.offset) { offset, item in
                        if offset > 0 { Divider() }
                        HStack {
                            Text(item.0)
                            Spacer()
                            Text(item.1)
                                .font(.system(.callout, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }
            }
            .frame(maxWidth: 520)

            if lab.developerMode {
                DeveloperSection(lab: lab)
                    .transition(.opacity)
            }

            Link(destination: URL(string: "https://github.com/\(UpdateChecker.repository)")!) {
                Label("github.com/\(UpdateChecker.repository)", systemImage: "arrow.up.right.square")
            }
        }
        .frame(maxWidth: .infinity)
        .alert("Modo desenvolvedor ligado", isPresented: $developerUnlocked) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("A seção Desenvolvedor apareceu no fim desta página, com o Lab local. Para tirá-la, use Esconder.")
        }
    }

    private var updatesRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Procurar atualizações automaticamente")
                    Text("Uma vez por dia, nos releases do GitHub. Avisa, e só instala quando você pede.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Procurar atualizações automaticamente", isOn: $updates.automatic)
                    .labelsHidden().toggleStyle(.switch)
            }
            HStack(spacing: 10) {
                switch updates.state {
                case .idle:
                    EmptyView()
                case .checking:
                    ProgressView().controlSize(.small)
                    Text("Procurando…").foregroundStyle(.secondary)
                case .upToDate(let date):
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Você tem a versão mais recente (consultado \(date.formatted(date: .omitted, time: .shortened))).")
                        .foregroundStyle(.secondary)
                case .available(let release):
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.accentColor)
                    Text("Versão \(release.version?.description ?? release.tagName) disponível.")
                    if !UpdateChecker.isFromHomebrew {
                        Button("Atualizar agora") { updates.install() }.buttonStyle(.borderedProminent).disabled(updates.isInstalling)
                    }
                    Button("Abrir página do release") { updates.openRelease() }
                case .failed(let message):
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Não consegui consultar: \(message)").foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Button("Procurar agora") { updates.check() }
                    .disabled(updates.state == .checking || updates.isInstalling)
            }
            .font(.callout)
            Group {
                if updates.isInstalling {
                    Text("Baixando e conferindo. O DeskWeb reabre sozinho.")
                } else if let error = updates.installError {
                    Text("Não foi possível atualizar: \(error)")
                } else if updates.available != nil, UpdateChecker.isFromHomebrew {
                    Text("Instalado pelo Homebrew. Para atualizar: brew upgrade --cask deskweb").textSelection(.enabled)
                }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            loginError = nil
        } catch {
            loginError = String(localized: "Não deu certo: \(error.localizedDescription)", bundle: .ui)
        }
        opensAtLogin = LoginItem.isEnabled
    }
}
