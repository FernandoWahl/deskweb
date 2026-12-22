import Foundation

/// Última leitura do tempo guardada em disco, para o app reaberto não ficar sem clima se a Open-Meteo falhar.
public struct CachedWeather: Codable, Equatable {
    public var snapshot: WeatherSnapshot
    public var latitude: Double
    public var longitude: Double
    public var savedAt: Date

    public init(snapshot: WeatherSnapshot, latitude: Double, longitude: Double, savedAt: Date) {
        self.snapshot = snapshot
        self.latitude = latitude
        self.longitude = longitude
        self.savedAt = savedAt
    }

    /// Cerca de 1 km: a localização do Mac oscila um pouco entre uma abertura e outra.
    static let coordinateTolerance = 0.01

    /// Vale para o mesmo lugar e por até `OpenMeteo.staleAfter`. Data no futuro (relógio alterado) não vale.
    public func isUsable(latitude: Double, longitude: Double, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(savedAt)
        return age >= 0 && age <= OpenMeteo.staleAfter
            && abs(self.latitude - latitude) <= Self.coordinateTolerance
            && abs(self.longitude - longitude) <= Self.coordinateTolerance
    }
}

/// Lê e grava a última leitura em um arquivo JSON.
public struct WeatherCache {
    private let file: URL

    public init(file: URL = WeatherCache.defaultFile) {
        self.file = file
    }

    /// `~/Library/Caches/DeskWeb/weather.json`
    public static var defaultFile: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches")
        return caches.appendingPathComponent("DeskWeb/weather.json")
    }

    /// Nulo sem arquivo, com arquivo ilegível ou quando a leitura não serve mais (ver `isUsable`).
    public func load(latitude: Double, longitude: Double, now: Date = Date()) -> CachedWeather? {
        guard let data = try? Data(contentsOf: file),
              let cached = try? JSONDecoder().decode(CachedWeather.self, from: data),
              cached.isUsable(latitude: latitude, longitude: longitude, now: now) else { return nil }
        return cached
    }

    public func save(_ cached: CachedWeather) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(cached).write(to: file, options: .atomic)
    }
}
