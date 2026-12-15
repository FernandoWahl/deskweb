import SwiftUI

/// Busca de cidade (geocodificação do macOS): campo, lista de resultados e a cidade escolhida embaixo.
/// Usado na página padrão (Ajustes › Página) e nas opções do tipo cidade dos papéis de parede.
struct CitySearchField: View {
    let city: String
    let latitude: Double
    let longitude: Double
    var spacing: CGFloat = 10
    /// Como mostrar as coordenadas (cada tela tem o seu formato).
    let coordinates: (Double, Double) -> String
    let onPick: (CitySearch.Result) -> Void
    @StateObject private var search = CitySearch()

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            HStack(spacing: 8) {
                TextField("Cidade", text: $search.query, prompt: Text("Cidade, bairro ou endereço"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { search.search() }
                Button("Buscar") { search.search() }
                    .disabled(search.query.trimmingCharacters(in: .whitespaces).isEmpty)
                if search.searching { ProgressView().controlSize(.small) }
            }
            if !search.results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(search.results.enumerated()), id: \.element.id) { offset, result in
                        if offset > 0 { Divider() }
                        Button {
                            onPick(result)
                            search.clear()
                            search.query = ""
                        } label: {
                            HStack {
                                Text(result.label)
                                Spacer()
                                Text(coordinates(result.latitude, result.longitude))
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.separator))
            }
            if let message = search.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                Text(city).fontWeight(.medium)
                Text(coordinates(latitude, longitude))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// "Usar a localização do Mac" acima das opções: ligado, a cidade segue o Mac (clima, céu, sol e lua) e a busca
/// de cidade some; desligado, volta a cidade escolhida. Vale para todos os perfis e só grava ao Salvar.
struct FollowLocationRow: View {
    @Binding var isOn: Bool
    @ObservedObject var location: LocationMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Usar a localização do Mac", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
            Text(status)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if isOn, location.access == .denied {
                Button("Abrir Ajustes do Sistema") { WifiMonitor.openLocationSettings() }
                    .controlSize(.small)
            }
        }
    }

    private var status: String {
        guard isOn else {
            return String(localized: "Desligado, vale a cidade escolhida na busca.", bundle: .ui)
        }
        switch location.access {
        case .denied:
            return String(localized: "O macOS negou a Localização ao DeskWeb. Libere em Privacidade › Serviços de Localização.", bundle: .ui)
        case .notAsked:
            return String(localized: "Ao salvar, o macOS pede a permissão de Localização.", bundle: .ui)
        case .granted:
            if let place = location.place {
                return String(localized: "Agora em \(place.city). Muda sozinha quando o Mac muda de lugar.", bundle: .ui)
            }
            return String(localized: "Procurando onde o Mac está...", bundle: .ui)
        }
    }
}
