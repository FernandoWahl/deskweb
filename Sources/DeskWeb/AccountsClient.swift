import DeskWebCore
import Foundation
import os

/// Faz as chamadas dos widgets com a chave de uma conta (Ajustes › Contas) e o botão Testar.
/// O app chama o serviço direto (URLSession), então não há CORS nem proxy; o widget nunca vê a chave.
final class AccountsClient {
    /// Pedido vindo de `deskweb.fetch(conta, caminho, init)`.
    struct Call {
        var account: String
        var path: String
        var method: String
        var headers: [String: String]
        var body: String?

        init?(_ body: Any) {
            guard let dict = body as? [String: Any], let account = dict["account"] as? String,
                  let path = dict["path"] as? String else { return nil }
            self.account = account
            self.path = path
            self.method = (dict["method"] as? String) ?? "GET"
            self.headers = (dict["headers"] as? [String: String]) ?? [:]
            self.body = dict["body"] as? String
        }
    }

    private static let log = Logger(subsystem: "me.fwahl.deskweb", category: "accounts")
    private let store: ScreenStore
    private let session: URLSession

    init(store: ScreenStore) {
        self.store = store
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    /// Resposta para a página: `{ status, body, headers }` ou `{ error, message }` (a ponte transforma em erro).
    func perform(_ call: Call, reply: @escaping ([String: Any]) -> Void) {
        guard let account = store.account(id: call.account) else {
            reply(Self.failure(.accountMissing))
            return
        }
        let request: URLRequest
        do {
            request = try AccountRequest.make(account: account, path: call.path, method: call.method, headers: call.headers, body: call.body)
        } catch let error as AccountError {
            reply(Self.failure(error))
            return
        } catch {
            reply(["error": "network", "message": error.localizedDescription])
            return
        }
        session.dataTask(with: request) { data, response, error in
            let result: [String: Any]
            if let error {
                result = ["error": "network", "message": error.localizedDescription]
            } else if let http = response as? HTTPURLResponse {
                let data = data ?? Data()
                if data.count > AccountRequest.maxResponse {
                    result = ["error": "too-large", "message": "resposta maior que 5 MB"]
                } else {
                    result = ["status": http.statusCode,
                              "body": String(decoding: data, as: UTF8.self),
                              "headers": AccountRequest.exposed(http.allHeaderFields)]
                }
            } else {
                result = ["error": "network", "message": "sem resposta"]
            }
            DispatchQueue.main.async { reply(result) }
        }.resume()
    }

    enum TestResult: Equatable {
        case ok(String?)          // quem é o dono da chave, se o serviço disser
        case failed(String)
    }

    /// Botão Testar: chama o caminho de teste do serviço com a conta (ainda não salva, se for o caso).
    func test(_ account: Account, completion: @escaping (TestResult) -> Void) {
        let request: URLRequest
        do {
            request = try AccountRequest.make(account: account, path: account.service.testPath)
        } catch {
            completion(.failed(String(localized: "Endereço inválido. Use https://…", bundle: .ui)))
            return
        }
        session.dataTask(with: request) { data, response, error in
            let result: TestResult
            if let error {
                result = .failed(error.localizedDescription)
            } else if let http = response as? HTTPURLResponse {
                let noAccess = data.map(AccountRequest.lacksApiAccess) == true
                switch http.statusCode {
                case 200..<300: result = .ok(data.flatMap(AccountRequest.identity(from:)))
                case 401 where noAccess, 403 where noAccess:
                    result = .failed(String(localized: "Sua chave é válida, mas seu usuário não tem acesso à API. Peça a quem administra o serviço.", bundle: .ui))
                case 401, 403: result = .failed(String(localized: "O serviço recusou a chave (HTTP \(http.statusCode)).", bundle: .ui))
                case 404: result = .failed(String(localized: "Endereço não encontrado (HTTP 404). Confira o endereço.", bundle: .ui))
                default: result = .failed(String(localized: "O serviço respondeu HTTP \(http.statusCode).", bundle: .ui))
                }
            } else {
                result = .failed(String(localized: "Sem resposta do serviço.", bundle: .ui))
            }
            if case .failed(let message) = result { Self.log.info("teste de conta falhou: \(message, privacy: .public)") }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }

    private static func failure(_ error: AccountError) -> [String: Any] {
        let message: String
        switch error {
        case .accountMissing: message = "a conta escolhida não existe mais"
        case .invalidAddress: message = "o endereço da conta é inválido"
        case .invalidPath: message = "caminho fora da API do serviço"
        case .invalidMethod: message = "só GET e POST"
        case .bodyTooLarge: message = "corpo maior que 256 KB"
        }
        return ["error": error.code, "message": message]
    }
}
