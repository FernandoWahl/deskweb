import Foundation
import MapKit
import DeskWebCore

/// Busca de cidade, bairro ou endereço pelo nome, com a busca de endereços do próprio macOS (MapKit).
/// Grátis, sem chave e sem permissão de Localização: procura pelo nome, não pela posição do Mac.
@MainActor
final class CitySearch: ObservableObject {
    struct Result: Identifiable, Equatable {
        let id: String
        /// "Vila Mariana, São Paulo, SP, Brasil"
        let label: String
        /// "Vila Mariana, São Paulo" (ou "Curitiba"), gravado como nome do lugar
        let city: String
        let latitude: Double
        let longitude: Double
    }

    @Published var query = ""
    @Published private(set) var results: [Result] = []
    @Published private(set) var searching = false
    @Published private(set) var message: String?

    private var task: Task<Void, Never>?

    func search() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        task?.cancel()
        searching = true
        message = nil
        task = Task { [weak self] in
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            request.resultTypes = .address
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard !Task.isCancelled else { return }
                self?.finish(Self.results(from: response.mapItems))
            } catch {
                guard !Task.isCancelled else { return }
                NSLog("DeskWeb: busca de cidade falhou: \(error.localizedDescription)")
                self?.finish([], message: String(localized: "Nenhuma cidade encontrada. Confira o nome ou a conexão.", bundle: .ui))
            }
        }
    }

    func clear() {
        task?.cancel()
        results = []
        message = nil
        searching = false
    }

    private func finish(_ found: [Result], message: String? = nil) {
        results = found
        searching = false
        self.message = message ?? (found.isEmpty ? "Nenhuma cidade encontrada." : nil)
    }

    private static func results(from items: [MKMapItem]) -> [Result] {
        var seen = Set<String>()
        return items.compactMap { item in
            let placemark = item.placemark
            let street = [placemark.thoroughfare, placemark.subThoroughfare].compactMap { $0 }.joined(separator: ", ")
            guard let place = PlaceName.make(street: street, neighborhood: placemark.subLocality,
                                             city: placemark.locality ?? item.name,
                                             state: placemark.administrativeArea, country: placemark.country),
                  seen.insert(place.label).inserted else { return nil }
            let coordinate = placemark.coordinate
            return Result(id: place.label, label: place.label, city: place.name,
                          latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
    }
}
