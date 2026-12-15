import Foundation

/// Lugar atual do Mac (Localização do macOS) por cima da cidade escolhida nos Ajustes, com
/// "Usar a localização do Mac" ligado. Nada é regravado: desligar volta à cidade escolhida.
public enum CurrentLocation {
    /// Distância (em metros) a partir da qual o lugar conta como outro e o nome é buscado de novo.
    public static let minimumMove: Double = 500

    /// Página com a cidade da página e as opções do tipo cidade do papel de parede (`cityKeys`) trocadas por `place`.
    /// `cityKeys` vêm do manifesto, para valer também quando a opção ainda está no padrão.
    public static func apply(_ place: WallpaperCityValue, to page: PageSettings, cityKeys: [String]) -> PageSettings {
        var page = page
        page.city = place.city
        page.latitude = place.lat
        page.longitude = place.lon
        guard !cityKeys.isEmpty else { return page }
        var options = page.wallpaperOptions ?? [:]
        for key in cityKeys { options[key] = .city(place) }
        page.wallpaperOptions = options
        return page
    }

    /// Nome do lugar pela busca reversa, como na busca de cidade: "Bairro, Cidade"; sem bairro, a cidade;
    /// sem os dois, a região; sem nada, `fallback`.
    public static func name(neighborhood: String?, city: String?, region: String?, fallback: String) -> String {
        PlaceName.make(neighborhood: neighborhood, city: city)?.name ?? PlaceName.make(city: region)?.name ?? fallback
    }
}

extension WallpaperManifest {
    /// Opções do tipo cidade (seguem o Mac com "Usar a localização do Mac" ligado).
    public var cityKeys: [String] {
        options.filter { $0.type == .city }.map(\.key)
    }
}
