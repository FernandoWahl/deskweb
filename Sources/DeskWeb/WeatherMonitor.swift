import DeskWebCore
import Foundation

/// Busca o tempo na Open-Meteo a cada 15 min para a coordenada do Céu ao vivo.
/// Só roda com o clima ligado nos Ajustes e o DeskWeb ativado. Sem rede, mantém a última leitura por até 3 h,
/// mesmo que o app seja reaberto (a leitura fica em disco).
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
    /// Depois de um 429, as buscas automáticas esperam até aqui. "Atualizar agora" e troca de cidade não esperam.
    private var retryAfter: Date?
    private let cache: WeatherCache
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral // sem cookies nem cache em disco
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    init(cache: WeatherCache = WeatherCache()) {
        self.cache = cache
    }

    func serves(latitude: Double, longitude: Double) -> Bool {
        coordinate.map { abs($0.lat - latitude) <= 0.0001 && abs($0.lon - longitude) <= 0.0001 } ?? false
    }

    /// Liga, desliga ou troca a coordenada. Com a mesma coordenada e já ligado, não busca de novo.
    func apply(enabled: Bool, latitude: Double, longitude: Double) {
        guard enabled else {
            stop()
            return
        }
        let changed = !serves(latitude: latitude, longitude: longitude)
        coordinate = (latitude, longitude)
        if changed {
            let cached = cache.load(latitude: latitude, longitude: longitude)
            latest = cached?.snapshot
            lastSuccess = cached?.savedAt
            onUpdate?(latest)
        }
        if changed || timer == nil { refresh() }
        if timer == nil {
            let timer = Timer(timeInterval: OpenMeteo.refreshInterval, repeats: true) { [weak self] _ in self?.refreshIfAllowed() }
            timer.tolerance = 60
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    /// Busca do timer: respeita a espera do 429, mas continua descartando a leitura vencida.
    private func refreshIfAllowed() {
        if let retryAfter, Date() < retryAfter {
            discardIfStale()
            return
        }
        refresh()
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
            } else {
                result = Result {
                    if let http = response as? HTTPURLResponse { try OpenMeteo.validate(statusCode: http.statusCode) }
                    return try OpenMeteo.parse(data ?? Data())
                }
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
            let now = Date()
            lastSuccess = now
            retryAfter = nil
            status = .updated(now)
            latest = snapshot
            save(snapshot, at: now)
            onUpdate?(snapshot)
        case .failure(let error):
            if (error as? URLError)?.code == .cancelled { return }
            NSLog("DeskWeb: clima indisponível: \(error.localizedDescription)")
            retryAfter = (error as? WeatherError) == .rateLimited ? Date().addingTimeInterval(OpenMeteo.rateLimitDelay) : nil
            status = .failed(Self.message(for: error))
            discardIfStale()
        }
    }

    private func discardIfStale() {
        guard latest != nil, let lastSuccess, Date().timeIntervalSince(lastSuccess) > OpenMeteo.staleAfter else { return }
        latest = nil
        onUpdate?(nil)
    }

    private func save(_ snapshot: WeatherSnapshot, at date: Date) {
        guard let coordinate else { return }
        do {
            try cache.save(CachedWeather(snapshot: snapshot, latitude: coordinate.lat, longitude: coordinate.lon, savedAt: date))
        } catch {
            NSLog("DeskWeb: não foi possível guardar o clima: \(error.localizedDescription)")
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        task?.cancel()
        task = nil
        coordinate = nil
        lastSuccess = nil
        retryAfter = nil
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
        switch error as? WeatherError {
        case .rateLimited: return String(localized: "Limite de pedidos da Open-Meteo atingido", bundle: .ui)
        case .unavailable: return String(localized: "Não foi possível buscar o tempo", bundle: .ui)
        case .invalidResponse, nil: break
        }
        return String(localized: "Resposta inesperada da Open-Meteo", bundle: .ui)
    }
}
