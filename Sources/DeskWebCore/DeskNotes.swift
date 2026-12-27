import Foundation

/// O que o agente precisa saber das telas e mesas: qual ele quis dizer e onde o pedido não aparece.
/// A mesma regra e os mesmos textos de `core/src/desk_notes.rs`.
public enum DeskNotes {
    public struct Screen: Equatable {
        public var id: String
        public var index: Int
        /// O apelido ou, sem ele, o nome do monitor.
        public var title: String

        public init(id: String, index: Int, title: String) {
            (self.id, self.index, self.title) = (id, index, title)
        }
    }

    /// Tela por id, número (1 = principal) ou nome; sem nada, a principal.
    public static func find(_ wanted: String?, in screens: [Screen]) throws -> Screen {
        guard let first = screens.first else { throw DeskActionError("No screens connected") }
        let name = (wanted ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        guard let wanted, !name.isEmpty else { return screens.first { $0.index == 1 } ?? first }
        if let exact = screens.first(where: { $0.id == wanted }) ?? screens.first(where: { String($0.index) == wanted }) { return exact }
        let named = screens.filter { $0.title.lowercased() == name }
        if named.count == 1 { return named[0] }
        let list = screens.map { "\($0.index) (\($0.title))" }.joined(separator: ", ")
        throw DeskActionError("\(named.isEmpty ? "No screen" : "More than one screen is called") \(wanted). Screens: \(list)")
    }

    /// Por que os widgets da tela não aparecem agora. `deskProfile`: perfil da mesa à vista, se não é o da tela.
    public static func hidden(_ shows: ScreenContent.Kind, deskProfile: String? = nil) -> String? {
        switch shows {
        case .site: return "This screen shows a custom URL, so the widget is not visible until it goes back to the built-in page."
        case .nothing: return "DeskWeb is set to show nothing on this screen, so the widget is not visible until that changes in Settings."
        case .wallpaper, .media:
            return deskProfile.map { "The desk in view on this screen has its own profile (\($0)), so the widget only shows on the other desks." }
        }
    }

    /// Telas e mesas com perfil fixo, que não trocam junto com o ativo.
    public static func unchanged(_ places: [(screen: Int, desk: Int?, profile: String)]) -> String? {
        guard !places.isEmpty else { return nil }
        let list = places.map { place in
            (place.desk.map { "desk \($0) of screen \(place.screen)" } ?? "screen \(place.screen)") + " (\(place.profile))"
        }
        return "These have their own profile and did not change: \(list.joined(separator: ", "))."
    }
}
