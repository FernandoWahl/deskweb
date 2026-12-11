import DeskWebCore
import Foundation

/// Busca o tempo na Open-Meteo a cada 15 min para a coordenada do Céu ao vivo.
/// Só roda com o clima ligado nos Ajustes e o DeskWeb ativado. Sem rede, mantém a última leitura por até 3 h.
final class WeatherMonitor: ObservableObject {
    enum Status: Equatable {
        case off
        case loading
        case updated(Date)
        case failed(String)
    }

    @Published private(set) var latest: WeatherSnapshot?
    @Published private(set) var status: Status = .off
    var onUpdate: ((WeatherSnapshot?) -> Void)?

    private var timer: Timer?
    private var task: URLSessionDataTask?
    private var coordinate: (lat: Double, lon: Double)?
    private var lastSuccess: Date?
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral // sem cookies nem cache em disco
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    /// Liga, desliga ou troca a coordenada. Com a mesma coordenada e já ligado, não busca de novo.
    func apply(enabled: Bool, latitude: Double, longitude: Double) {
        guard enabled else {
            stop()
            return
        }
        let changed = coordinate.map { abs($0.lat - latitude) > 0.0001 || abs($0.lon - longitude) > 0.0001 } ?? true
        coordinate = (latitude, longitude)
        if changed {
            latest = nil
            lastSuccess = nil
            onUpdate?(nil)
        }
        if changed || timer == nil { refresh() }
        if timer == nil {
            let timer = Timer(timeInterval: OpenMeteo.refreshInterval, repeats: true) { [weak self] _ in self?.refresh() }
            timer.tolerance = 60
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    func refresh() {
        guard let coordinate else { return }
        task?.cancel()
        status = .loading
        let url = OpenMeteo.url(latitude: coordinate.lat, longitude: coordinate.lon)
        let task = session.dataTask(with: url) { [weak self] data, response, error in
            let result: Result<WeatherSnapshot, Error>
            if let error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result = .failure(URLError(.badServerResponse))
            } else {
                result = Result { try OpenMeteo.parse(data ?? Data()) }
            }
            DispatchQueue.main.async { self?.finish(result) }
        }
        self.task = task
        task.resume()
    }

    private func finish(_ result: Result<WeatherSnapshot, Error>) {
        guard timer != nil || coordinate != nil else { return } // desligado no meio do caminho
        switch result {
        case .success(let snapshot):
            lastSuccess = Date()
            status = .updated(Date())
            latest = snapshot
            onUpdate?(snapshot)
        case .failure(let error):
            if (error as? URLError)?.code == .cancelled { return }
            NSLog("DeskWeb: clima indisponível: \(error.localizedDescription)")
            status = .failed(Self.message(for: error))
            if let lastSuccess, Date().timeIntervalSince(lastSuccess) > OpenMeteo.staleAfter, latest != nil {
                latest = nil
                onUpdate?(nil)
            }
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        task?.cancel()
        task = nil
        coordinate = nil
        lastSuccess = nil
        status = .off
        if latest != nil {
            latest = nil
            onUpdate?(nil)
        }
    }

    private static func message(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost: return String(localized: "Sem internet", bundle: .ui)
            case .timedOut: return String(localized: "A Open-Meteo não respondeu", bundle: .ui)
            default: return String(localized: "Não foi possível buscar o tempo", bundle: .ui)
            }
        }
        return String(localized: "Resposta inesperada da Open-Meteo", bundle: .ui)
    }
}
