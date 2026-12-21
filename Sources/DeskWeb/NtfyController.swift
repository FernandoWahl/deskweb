import DeskWebCore
import Foundation
import os

/// Assina os tópicos das contas do ntfy (Ajustes › Contas) e põe cada mensagem em Avisos na mesa.
/// Uma conexão por conta, com todos os tópicos dela. Quando cai (rede, Mac dormindo, servidor reiniciado),
/// volta sozinha com espera crescente e pede o que perdeu (`since` = última mensagem recebida).
/// O estado só é lido e mudado na fila principal; a tarefa de cada conta só fala com ele por `DispatchQueue.main`.
final class NtfyController: ObservableObject, @unchecked Sendable {
    enum Status: Equatable {
        case connecting
        case connected
        case failed(String)
    }

    /// Situação de cada conta assinada, por id (para os Ajustes).
    @Published private(set) var status: [String: Status] = [:]

    private static let log = Logger(subsystem: "me.fwahl.deskweb", category: "ntfy")
    private let store: ScreenStore
    private let deliver: (InboxCardInput) -> Void
    private let session: URLSession
    private var tasks: [String: Task<Void, Never>] = [:]
    /// O que cada conexão aberta usa; se mudar (endereço, chave, tópicos), ela reabre.
    private var signatures: [String: String] = [:]
    /// Ponto de onde cada conta continua: id da última mensagem ou o horário Unix da primeira conexão.
    private var since: [String: String] = [:]

    /// Há alguma assinatura: os cards aparecem nas páginas mesmo com a conexão local desligada.
    var isActive: Bool { !tasks.isEmpty }

    init(store: ScreenStore, deliver: @escaping (InboxCardInput) -> Void) {
        self.store = store
        self.deliver = deliver
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 120 // o ntfy manda keepalive a cada 45 s
        session = URLSession(configuration: config)
    }

    /// Abre, fecha ou reabre as conexões conforme as contas salvas. Chamado ao abrir o app e ao salvar ou remover uma conta.
    func reload() {
        let wanted = store.accounts.filter { $0.service == .ntfy && !$0.ntfyTopics.isEmpty && $0.baseURL != nil }
        let byID = Dictionary(wanted.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for id in Array(tasks.keys) where byID[id].map(Self.signature) != signatures[id] {
            tasks.removeValue(forKey: id)?.cancel()
            signatures[id] = nil
            status[id] = nil
            if byID[id] == nil { since[id] = nil }
        }
        for account in wanted where tasks[account.id] == nil {
            start(account)
        }
    }

    func stop() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        signatures.removeAll()
        status.removeAll()
    }

    private static func signature(_ account: Account) -> String {
        [account.url, account.key, account.ntfyTopics.joined(separator: ","), String(account.cardMinutes ?? -1)].joined(separator: "\n")
    }

    private func start(_ account: Account) {
        let id = account.id
        signatures[id] = Self.signature(account)
        status[id] = .connecting
        let from = since[id] ?? String(Int(Date().timeIntervalSince1970))
        since[id] = from
        tasks[id] = Task.detached { [weak self, session] in
            await Self.run(account: account, from: from, session: session) { event in
                DispatchQueue.main.async { self?.handle(event, account: id) }
            }
        }
    }

    private enum Event {
        case status(Status)
        case message(InboxCardInput, id: String?)
    }

    private func handle(_ event: Event, account id: String) {
        guard tasks[id] != nil else { return } // chegou depois de fechada
        switch event {
        case .status(let next):
            status[id] = next
        case .message(let input, let messageID):
            if let messageID { since[id] = messageID }
            deliver(input)
        }
    }

    /// O laço de uma conta: conecta, lê linha a linha e, quando cai, espera (2 s, dobrando até 5 min) e reconecta.
    private static func run(account: Account, from: String, session: URLSession, emit: @escaping (Event) -> Void) async {
        var resumeFrom = from
        var delay: UInt64 = 2
        while !Task.isCancelled {
            do {
                let request = try NtfyMessage.subscribeRequest(account: account, since: resumeFrom)
                let (bytes, response) = try await session.bytes(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard code == 200 else { throw FeedError.status(code) }
                emit(.status(.connected))
                delay = 2
                for try await line in bytes.lines {
                    guard let message = NtfyMessage.streamLine(line) else { continue }
                    if let id = message.id { resumeFrom = id }
                    emit(.message(message.cardInput(ttl: account.cardTTL), id: message.id))
                }
                emit(.status(.connecting)) // o servidor fechou: reconecta
            } catch {
                if Task.isCancelled { return }
                log.info("ntfy \(account.name, privacy: .public): \(error.localizedDescription, privacy: .public)")
                emit(.status(.failed(Self.describe(error))))
            }
            try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            delay = min(delay * 2, 300)
        }
    }

    private enum FeedError: Error {
        case status(Int)
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case FeedError.status(401), FeedError.status(403):
            return String(localized: "O servidor recusou a chave para estes tópicos", bundle: .ui)
        case FeedError.status(let code):
            return String(localized: "O servidor respondeu \(code)", bundle: .ui)
        case AccountError.invalidAddress, AccountError.invalidPath:
            return String(localized: "Endereço ou tópicos inválidos", bundle: .ui)
        default:
            return error.localizedDescription
        }
    }
}
