import Foundation

/// Tempo atual no lugar configurado, como a página recebe em `window.deskweb.weather`.
/// Vem da Open-Meteo (gratuita, sem chave); o app busca e a página nunca acessa a rede.
public struct WeatherSnapshot: Codable, Equatable {
    /// °C
    public var temperature: Double
    /// Sensação térmica, °C
    public var apparent: Double?
    /// Código WMO da condição (0 limpo, 3 nublado, 61 chuva fraca, 95 tempestade...).
    public var code: Int
    /// km/h, a 10 m do chão
    public var windSpeed: Double
    /// Rajadas, km/h
    public var windGusts: Double
    public var isDay: Bool
    /// Choveu na última hora ou duas e agora parou (para o arco-íris).
    public var rainRecently: Bool
    /// Hora da leitura, ISO 8601.
    public var updatedAt: String

    public init(temperature: Double, apparent: Double? = nil, code: Int, windSpeed: Double, windGusts: Double,
                isDay: Bool, rainRecently: Bool = false, updatedAt: String) {
        self.temperature = temperature
        self.apparent = apparent
        self.code = code
        self.windSpeed = windSpeed
        self.windGusts = windGusts
        self.isDay = isDay
        self.rainRecently = rainRecently
        self.updatedAt = updatedAt
    }
}

extension WeatherSnapshot {
    /// Condição em português, pelo código WMO (mesmos textos da página).
    public var condition: String { Self.condition(code: code) }

    /// "23° · Nublado"
    public var summary: String { "\(Int(temperature.rounded()))° · \(condition)" }

    public static func condition(code: Int) -> String {
        switch code {
        case 0: return String(localized: "Céu limpo", bundle: .ui)
        case 1: return String(localized: "Poucas nuvens", bundle: .ui)
        case 2: return String(localized: "Parcialmente nublado", bundle: .ui)
        case 3: return String(localized: "Nublado", bundle: .ui)
        case 45, 48: return String(localized: "Neblina", bundle: .ui)
        case 51, 53, 55: return String(localized: "Garoa", bundle: .ui)
        case 56, 57: return String(localized: "Garoa congelante", bundle: .ui)
        case 61: return String(localized: "Chuva fraca", bundle: .ui)
        case 63: return String(localized: "Chuva", bundle: .ui)
        case 65: return String(localized: "Chuva forte", bundle: .ui)
        case 66, 67: return String(localized: "Chuva congelante", bundle: .ui)
        case 71, 73, 75, 77: return String(localized: "Neve", bundle: .ui)
        case 80, 81: return String(localized: "Pancadas de chuva", bundle: .ui)
        case 82: return String(localized: "Pancadas fortes", bundle: .ui)
        case 85, 86: return String(localized: "Pancadas de neve", bundle: .ui)
        case 95: return String(localized: "Tempestade", bundle: .ui)
        case 96, 99: return String(localized: "Tempestade com granizo", bundle: .ui)
        default: return String(localized: "Tempo indefinido", bundle: .ui)
        }
    }
}

public enum WeatherError: Error, Equatable {
    case invalidResponse
}

/// Monta o pedido e lê a resposta da Open-Meteo (https://open-meteo.com/en/docs).
public enum OpenMeteo {
    /// A cada 15 min: a Open-Meteo atualiza o "current" nesse intervalo.
    public static let refreshInterval: TimeInterval = 15 * 60
    /// Sem conseguir atualizar por mais que isso, o tempo antigo é descartado (a cena volta ao céu limpo).
    public static let staleAfter: TimeInterval = 3 * 60 * 60

    public static func url(latitude: Double, longitude: Double) -> URL {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        let posix = Locale(identifier: "en_US_POSIX")
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", locale: posix, latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", locale: posix, longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_gusts_10m,is_day,precipitation"),
            URLQueryItem(name: "hourly", value: "precipitation"),
            URLQueryItem(name: "past_hours", value: "3"),
            URLQueryItem(name: "forecast_hours", value: "1"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        return components.url!
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            let time: String
            let temperature_2m: Double
            let apparent_temperature: Double?
            let weather_code: Int
            let wind_speed_10m: Double?
            let wind_gusts_10m: Double?
            let is_day: Int?
            let precipitation: Double?
        }
        struct Hourly: Decodable {
            let time: [String]
            let precipitation: [Double?]
        }
        let current: Current
        let hourly: Hourly?
    }

    public static func parse(_ data: Data) throws -> WeatherSnapshot {
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw WeatherError.invalidResponse }
        let current = response.current
        let raining = (current.precipitation ?? 0) > 0 || isWet(code: current.weather_code)
        return WeatherSnapshot(
            temperature: current.temperature_2m,
            apparent: current.apparent_temperature,
            code: current.weather_code,
            windSpeed: current.wind_speed_10m ?? 0,
            windGusts: current.wind_gusts_10m ?? current.wind_speed_10m ?? 0,
            isDay: (current.is_day ?? 1) == 1,
            rainRecently: !raining && rainedBefore(current.time, hourly: response.hourly),
            updatedAt: current.time
        )
    }

    /// Garoa, chuva, pancadas e tempestade (neve não conta para o arco-íris).
    static func isWet(code: Int) -> Bool {
        (51...67).contains(code) || (80...82).contains(code) || (95...99).contains(code)
    }

    /// Chuva (≥ 0,1 mm) em alguma das duas horas cheias antes de `now` (horários locais "aaaa-mm-ddThh:mm").
    private static func rainedBefore(_ now: String, hourly: Response.Hourly?) -> Bool {
        guard let hourly else { return false }
        let hourPrefix = String(now.prefix(13)) // "2026-12-11T14"
        let past = zip(hourly.time, hourly.precipitation).filter { $0.0 < hourPrefix }.suffix(2)
        return past.contains { ($0.1 ?? 0) >= 0.1 }
    }
}
