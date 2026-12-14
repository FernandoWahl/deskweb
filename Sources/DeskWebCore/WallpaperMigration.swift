import Foundation

/// Converte uma configuração da v0.21 (`template` + campos fixos em `PageSettings`)
/// para o par `(wallpaperId, wallpaperOptions)` da Galeria de Papéis de Parede V1.
public enum WallpaperMigration {
    public struct Result: Equatable {
        public var id: String
        public var options: [String: WallpaperOptionValue]
    }

    public static func galleryId(for landscape: SkyLandscape) -> String {
        switch landscape {
        case .mountains: return "ceu-montanhas"
        case .hills: return "ceu-colinas"
        case .dunes: return "ceu-dunas"
        case .sea: return "ceu-mar"
        case .city: return "ceu-cidade"
        case .forest: return "ceu-floresta"
        case .lake: return "ceu-lago"
        case .field: return "ceu-campo"
        case .station: return "ceu-estacao"
        }
    }

    public static func migrate(from settings: PageSettings) -> Result {
        if let existingId = settings.wallpaperId, !existingId.isEmpty {
            return Result(id: existingId, options: settings.wallpaperOptions ?? [:])
        }

        switch settings.template {
        case .classic:
            return Result(
                id: "relogio-classico",
                options: [
                    "clock": .bool(settings.clock),
                    "seconds": .bool(settings.seconds),
                    "date": .bool(settings.date),
                    "context": .bool(settings.context),
                ]
            )
        case .panel:
            return Result(
                id: "painel-mac",
                options: [
                    "groups": .list(settings.panelGroups.map(\.rawValue)),
                    "layout": .string(settings.panelLayout.rawValue),
                    "clock": .bool(settings.panelClock),
                    "charts": .bool(settings.panelCharts),
                    "alerts": .bool(settings.panelAlerts),
                ]
            )
        case .sky:
            return Result(
                id: galleryId(for: settings.landscape),
                options: [
                    "city": .city(WallpaperCityValue(city: settings.city, lat: settings.latitude, lon: settings.longitude)),
                    "clock": .bool(settings.skyClock),
                    "date": .bool(settings.skyDate),
                    "place": .bool(settings.skyPlace),
                    "info": .bool(settings.info),
                    "infoBottom": .number(Double(settings.infoBottom)),
                    "sunPath": .bool(settings.sunPath),
                    "weather": .bool(settings.weather),
                    "weatherEffects": .bool(settings.weatherEffects),
                    "weatherInfo": .bool(settings.weatherInfo),
                    "context": .bool(settings.skyContext),
                ]
            )
        }
    }
}
