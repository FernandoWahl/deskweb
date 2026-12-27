import DeskWebCore
import SwiftUI

/// Ajustes › Contas: endereço e chave de GitHub, GitLab, Kanbanize e ntfy, cadastrados uma vez e escolhidos nas
/// opções de cada widget. O app faz as chamadas; os widgets nunca recebem a chave. Contas do ntfy também
/// assinam tópicos, e cada mensagem vira um card em Avisos na mesa.
struct AccountsPane: View {
    @ObservedObject var model: SettingsModel
    @State private var editing: Account?
    @State private var pendingRemoval: Account?
    @State private var results: [String: AccountsClient.TestResult] = [:]
    @State private var testing: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Endereço e chave dos serviços que os widgets usam. Cadastre uma vez e escolha a conta nas opções de cada widget: o DeskWeb faz a chamada e entrega só a resposta, então não precisa de proxy.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionTitle(text: "Contas")
                    Spacer()
                    Menu("Adicionar conta") {
                        ForEach(AccountService.allCases) { service in
                            Button(service.title) {
                                editing = Account(service: service, name: "", url: service.defaultURL, key: "")
                            }
                        }
                    }
                    .fixedSize()
                    .controlSize(.small)
                }
                Card {
                    if model.accounts.isEmpty {
                        Text("Nenhuma conta ainda. Adicione uma para os widgets do GitHub, GitLab, Kanbanize, openGym e openNutrition, ou do ntfy para receber avisos na mesa.")
                            .foregroundStyle(.secondary)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(Array(model.accounts.enumerated()), id: \.element.id) { index, account in
                        if index > 0 { Divider() }
                        row(account)
                    }
                }
            }

            Label("As chaves ficam nos ajustes do app, neste Mac. O app só chama o endereço de cada conta, e os widgets nunca recebem a chave. Widgets com acesso à internet podem usar qualquer conta: instale só os que você confia.", systemImage: "lock")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(item: $editing) { account in
            AccountEditorSheet(account: account, isNew: !model.accounts.contains { $0.id == account.id },
                               onTest: model.testAccount, onSave: model.saveAccount)
        }
        .alert(pendingRemoval.map { String(localized: "Remover “\($0.name)”?", bundle: .ui) } ?? "",
               isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
               presenting: pendingRemoval) { account in
            Button("Remover", role: .destructive) {
                model.removeAccount(account)
                results[account.id] = nil
            }
            Button("Cancelar", role: .cancel) {}
        } message: { account in
            let uses = model.accountUsage(account)
            if uses > 0 {
                Text("Usada por \(uses) widgets. Eles vão pedir outra conta em Opções….")
            } else {
                Text("Nenhum widget usa esta conta.")
            }
        }
        .onAppear { model.reloadAccounts() }
    }

    private func row(_ account: Account) -> some View {
        AccountRow(account: account, uses: model.accountUsage(account), testing: testing.contains(account.id),
                   result: results[account.id], onTest: { test(account) }, onEdit: { editing = account },
                   onRemove: { pendingRemoval = account }, ntfy: model.ntfy)
    }

    private func test(_ account: Account) {
        testing.insert(account.id)
        model.testAccount(account) { result in
            testing.remove(account.id)
            results[account.id] = result
        }
    }

    static func symbol(_ service: AccountService) -> String {
        switch service {
        case .github: return "arrow.triangle.pull"
        case .gitlab: return "arrow.triangle.merge"
        case .kanbanize: return "rectangle.split.3x1"
        case .ntfy: return "bell.badge"
        case .openGym: return "dumbbell"
        case .openNutrition: return "fork.knife"
        }
    }
}

/// Uma conta na lista: serviço, nome, endereço e chave mascarada, resultado do teste, uso e ações.
struct AccountRow: View {
    let account: Account
    let uses: Int
    let testing: Bool
    let result: AccountsClient.TestResult?
    let onTest: () -> Void
    let onEdit: () -> Void
    let onRemove: () -> Void
    var ntfy: NtfyController?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: AccountsPane.symbol(account.service))
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text(account.name).fontWeight(.semibold)
                Text(verbatim: [account.url, account.maskedKey].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if account.service == .ntfy, let ntfy {
                    NtfyFeedStatus(account: account, ntfy: ntfy)
                }
                if testing {
                    Text("Testando…").font(.caption).foregroundStyle(.secondary)
                } else if let result {
                    AccountTestLabel(result: result)
                }
            }
            Spacer(minLength: 8)
            Text(uses == 1 ? String(localized: "1 widget", bundle: .ui) : String(localized: "\(uses) widgets", bundle: .ui))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize()
            Button("Testar", action: onTest)
                .controlSize(.small)
                .disabled(testing)
            Button("Editar", action: onEdit)
                .controlSize(.small)
            Button(action: onRemove) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help(String(localized: "Remover", bundle: .ui))
        }
        .padding(14)
    }
}

/// "Conectado como fulano" em verde ou o erro em vermelho.
struct AccountTestLabel: View {
    let result: AccountsClient.TestResult

    var body: some View {
        switch result {
        case .ok(let who):
            Label(who.map { String(localized: "Conectado como \($0)", bundle: .ui) } ?? String(localized: "Conectado", bundle: .ui),
                  systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        case .failed(let message):
            Label(message, systemImage: "xmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Acompanha a conexão do ntfy de uma conta.
struct NtfyFeedStatus: View {
    let account: Account
    @ObservedObject var ntfy: NtfyController

    var body: some View { NtfyFeedLabel(account: account, status: ntfy.status[account.id]) }
}

/// Tópicos assinados de uma conta do ntfy e a situação da conexão.
struct NtfyFeedLabel: View {
    let account: Account
    let status: NtfyController.Status?

    var body: some View {
        let topics = account.ntfyTopics
        if topics.isEmpty {
            Text("Sem tópicos: só para widgets").font(.caption).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 4) {
                switch status {
                case .connected:
                    Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.green)
                case .failed:
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                default:
                    ProgressView().controlSize(.mini)
                }
                Text(verbatim: topics.joined(separator: ", "))
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if case .failed(let message) = status {
                    Text(verbatim: "· \(message)").lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

/// Nova conta ou edição: serviço, nome, endereço e chave, com o botão Testar.
struct AccountEditorSheet: View {
    @State private var account: Account
    let isNew: Bool
    let onTest: (Account, @escaping (AccountsClient.TestResult) -> Void) -> Void
    let onSave: (Account) -> Void
    @State private var revealed = false
    @State private var result: AccountsClient.TestResult?
    @State private var testing = false
    @Environment(\.dismiss) private var dismiss

    init(account: Account, isNew: Bool, onTest: @escaping (Account, @escaping (AccountsClient.TestResult) -> Void) -> Void,
         onSave: @escaping (Account) -> Void) {
        _account = State(initialValue: account)
        self.isNew = isNew
        self.onTest = onTest
        self.onSave = onSave
    }

    private var keyHelp: String {
        switch account.service {
        case .github: return String(localized: "Token pessoal: clássico com o escopo repo, ou fine-grained com leitura de Pull requests, Actions e Metadata.", bundle: .ui)
        case .gitlab: return String(localized: "Token pessoal com o escopo read_api.", bundle: .ui)
        case .kanbanize: return String(localized: "Chave de API do Kanbanize (Meu perfil › API). Vazio se o endereço for um proxy que já põe a chave.", bundle: .ui)
        case .ntfy: return String(localized: "Token de acesso (tk_…) ou usuário:senha. Vazio se o servidor não pede login.", bundle: .ui)
        case .openGym: return String(localized: "Token do openGym (Settings › Integrations › API tokens). Marque só See em Workouts, Plans e Body weight: o DeskWeb só lê.", bundle: .ui)
        case .openNutrition: return String(localized: "Token do openNutrition (Settings › Connected apps) com summary:read: só os totais do dia, sem os alimentos.", bundle: .ui)
        }
    }

    private var urlHelp: String {
        switch account.service {
        case .github: return String(localized: "github.com ou o endereço do seu GitHub Enterprise Server.", bundle: .ui)
        case .gitlab: return String(localized: "gitlab.com ou o endereço do seu GitLab.", bundle: .ui)
        case .kanbanize: return String(localized: "O endereço da sua empresa no Kanbanize, ou o de um proxy que repita os caminhos /api/v2.", bundle: .ui)
        case .ntfy: return String(localized: "ntfy.sh, o endereço do seu servidor ou um ntfy na sua rede (http://localhost:8080).", bundle: .ui)
        case .openGym, .openNutrition: return String(localized: "O endereço do seu servidor, o mesmo que você abre no navegador.", bundle: .ui)
        }
    }

    private var canSave: Bool { account.baseURL != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: AccountsPane.symbol(account.service))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9))
                Text(isNew ? String(localized: "Nova conta do \(account.service.title)", bundle: .ui)
                           : String(localized: "Editar conta", bundle: .ui))
                    .font(.title3.weight(.semibold))
                Spacer()
            }
            .padding(20)
            Divider()

            VStack(alignment: .leading, spacing: 14) {
                field(String(localized: "Nome", bundle: .ui), help: String(localized: "Como a conta aparece nas opções dos widgets.", bundle: .ui)) {
                    TextField("", text: $account.name, prompt: Text(Account.suggestedName(service: account.service, url: account.url)))
                        .textFieldStyle(.roundedBorder)
                }
                field(String(localized: "Endereço", bundle: .ui), help: urlHelp) {
                    TextField("", text: $account.url, prompt: Text(verbatim: account.service.urlPlaceholder))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                }
                field(String(localized: "Chave", bundle: .ui), help: keyHelp) {
                    HStack(spacing: 6) {
                        Group {
                            if revealed { TextField("", text: $account.key) } else { SecureField("", text: $account.key) }
                        }
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        Button { revealed.toggle() } label: {
                            Image(systemName: revealed ? "eye.slash" : "eye").frame(width: 20)
                        }
                        .buttonStyle(.borderless)
                        .help(revealed ? String(localized: "Esconder", bundle: .ui) : String(localized: "Mostrar", bundle: .ui))
                    }
                }
                if account.service == .ntfy {
                    ntfyFields
                }
                HStack(spacing: 10) {
                    Button("Testar") { test() }
                        .disabled(!canSave || testing)
                    if testing {
                        Text("Testando…").font(.caption).foregroundStyle(.secondary)
                    } else if let result {
                        AccountTestLabel(result: result)
                    }
                }
            }
            .padding(20)

            Divider()
            HStack {
                if account.baseURL == nil && !account.url.isEmpty {
                    Label("Endereço inválido. Use https://…", systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Spacer()
                Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Salvar") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 500)
    }

    /// Tópicos e tempo na mesa, só nas contas do ntfy.
    @ViewBuilder private var ntfyFields: some View {
        field(String(localized: "Tópicos", bundle: .ui),
              help: String(localized: "Separados por vírgula. Cada mensagem vira um card em Avisos na mesa, mesmo com a conexão local desligada. Vazio: a conta serve só para widgets.", bundle: .ui)) {
            TextField("", text: Binding(get: { account.topics ?? "" }, set: { account.topics = $0 }),
                      prompt: Text(verbatim: "alertas, backup"))
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
        }
        field(String(localized: "Tempo na mesa", bundle: .ui),
              help: String(localized: "Quanto tempo cada card fica antes de sumir sozinho.", bundle: .ui)) {
            Picker("", selection: Binding(get: { account.cardMinutes ?? Account.defaultCardMinutes },
                                          set: { account.cardMinutes = $0 })) {
                Text("10 minutos").tag(10)
                Text("1 hora").tag(60)
                Text("1 dia").tag(24 * 60)
                Text("Até eu tirar").tag(0)
            }
            .labelsHidden()
            .fixedSize()
        }
        if account.baseURL?.host?.lowercased() == "ntfy.sh" {
            Label("No ntfy.sh, quem souber o nome do tópico pode ler e publicar nele. Use nomes difíceis de adivinhar ou um token com acesso reservado.", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func field<Content: View>(_ title: String, help: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).fontWeight(.medium)
            content()
            Text(help)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func normalized() -> Account {
        var copy = account
        copy.url = copy.baseURL?.absoluteString ?? copy.url.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.key = copy.key.trimmingCharacters(in: .whitespacesAndNewlines)
        if copy.service == .ntfy {
            let topics = NtfyMessage.topics(from: copy.topics)
            copy.topics = topics.isEmpty ? nil : topics.joined(separator: ", ")
        }
        let name = copy.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.name = name.isEmpty ? Account.suggestedName(service: copy.service, url: copy.url) : name
        return copy
    }

    private func test() {
        testing = true
        onTest(normalized()) { outcome in
            testing = false
            result = outcome
        }
    }

    private func save() {
        onSave(normalized())
        dismiss()
    }
}
