import Foundation

/// Nome de um lugar achado na busca de localização (cidade, bairro ou endereço).
public struct PlaceName: Equatable, Sendable {
    /// "Vila Mariana, São Paulo, SP, Brasil": o que aparece na lista de resultados.
    public let label: String
    /// "Vila Mariana": o nome curto gravado nos Ajustes e mostrado no céu.
    public let name: String

    /// Monta o nome a partir das partes do endereço; nil quando não há cidade nem bairro.
    /// O bairro entra no rótulo, para que bairros da mesma cidade não virem um resultado só.
    public static func make(street: String? = nil, neighborhood: String? = nil, city: String?,
                            state: String? = nil, country: String? = nil) -> PlaceName? {
        let street = clean(street), neighborhood = clean(neighborhood), city = clean(city)
        guard let name = neighborhood ?? city else { return nil }
        let label = [street, neighborhood, city, clean(state), clean(country)]
            .compactMap { $0 }
            .reduce(into: [String]()) { parts, part in if !parts.contains(part) { parts.append(part) } }
            .joined(separator: ", ")
        return PlaceName(label: label, name: name)
    }

    private static func clean(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}
