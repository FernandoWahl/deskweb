import DeskWebCore
import Foundation
import Network

/// Servidor HTTP só em 127.0.0.1. Cada conexão leva um pedido e fecha. As rotas ficam no `LocalAPI` (DeskWebCore).
/// `@unchecked`: as conexões ficam em `queue`; ligar e desligar vêm da fila principal.
final class LocalServer: @unchecked Sendable {
    enum Status: Equatable {
        case stopped
        case starting
        case running(port: Int)
        case failed(String)
    }

    private let api: LocalAPI
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "deskweb.local-server")
    /// Chamado na fila principal.
    var onStatus: ((Status) -> Void)?
    private(set) var status: Status = .stopped {
        didSet { let s = status; DispatchQueue.main.async { self.onStatus?(s) } }
    }

    init(api: LocalAPI) {
        self.api = api
    }

    func start(port: Int) {
        stop()
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else {
            status = .failed(String(localized: "Porta inválida", bundle: .ui))
            return
        }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters)
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready: self.status = .running(port: port)
                case .failed(let error): self.status = .failed(Self.describe(error, port: port)); listener.cancel()
                case .cancelled: if case .running = self.status { self.status = .stopped }
                default: break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            status = .starting
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            status = .failed(Self.describe(error, port: port))
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        status = .stopped
    }

    private static func describe(_ error: Error, port: Int) -> String {
        if case NWError.posix(let code) = error, code == .EADDRINUSE {
            return String(localized: "A porta \(String(port)) já está em uso por outro programa. Escolha outra.", bundle: .ui)
        }
        return error.localizedDescription
    }

    // MARK: - Conexões

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        // Pedido parado no meio não segura a conexão para sempre.
        let tooLate = DispatchWorkItem { [weak connection] in connection?.cancel() }
        queue.asyncAfter(deadline: .now() + 10, execute: tooLate)
        receive(on: connection, buffer: Data(), tooLate)
    }

    private func receive(on connection: NWConnection, buffer: Data, _ tooLate: DispatchWorkItem) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            switch HTTPRequest.parse(buffer) {
            case .incomplete:
                if isComplete || error != nil { connection.cancel() } else { self.receive(on: connection, buffer: buffer, tooLate) }
            case .invalid(let status, let reason):
                self.send(.error(status, reason), on: connection)
            case .complete(let request):
                tooLate.cancel() // a resposta pode demorar: esperar um clique, fazer backup
                // As rotas mexem no estado do app: roda na fila principal e responde daqui.
                Task { @MainActor in
                    let response = await self.api.handle(request)
                    self.queue.async { self.send(response, on: connection) }
                }
            }
        }
    }

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        connection.send(content: response.serialized(), completion: .contentProcessed { _ in connection.cancel() })
    }
}
