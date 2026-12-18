import DeskWebCore
import Foundation

/// Busca a órbita da ISS no Celestrak duas vezes por dia, enquanto um Céu estiver ativo (para mostrar as
/// passagens). A requisição é a mesma para todos (nada do usuário vai junto). Sem rede, mantém a última
/// leitura por alguns dias.
final class SatelliteMonitor {
    private(set) var latest: OrbitElements?
    var onUpdate: ((OrbitElements?) -> Void)?

    private var timer: Timer?
    private var task: URLSessionDataTask?
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    func apply(enabled: Bool) {
        guard enabled else {
            stop()
            return
        }
        guard timer == nil else { return }
        refresh()
        let timer = Timer(timeInterval: Celestrak.refreshInterval, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refresh() {
        task?.cancel()
        let task = session.dataTask(with: Celestrak.issURL) { [weak self] data, response, error in
            let result: Result<OrbitElements, Error>
            if let error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result = .failure(URLError(.badServerResponse))
            } else {
                result = Result { try Celestrak.parse(data ?? Data()) }
            }
            DispatchQueue.main.async { self?.finish(result) }
        }
        self.task = task
        task.resume()
    }

    private func finish(_ result: Result<OrbitElements, Error>) {
        guard timer != nil else { return } // desligado no meio do caminho
        switch result {
        case .success(let elements):
            latest = elements
            onUpdate?(elements)
        case .failure(let error):
            if (error as? URLError)?.code == .cancelled { return }
            NSLog("DeskWeb: órbita da ISS indisponível: \(error.localizedDescription)")
            if let latest, Date().timeIntervalSince(latest.fetched) > Celestrak.staleAfter {
                self.latest = nil
                onUpdate?(nil)
            }
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        task?.cancel()
        task = nil
    }
}
