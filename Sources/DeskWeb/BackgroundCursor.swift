import Foundation
import os

/// O macOS só deixa o app da frente trocar o cursor. No modo interação sempre ligado o DeskWeb fica atrás do app
/// em uso e a mãozinha dos widgets e links nunca aparecia. A propriedade `SetsCursorInBackground` da conexão com
/// o WindowServer libera isso. É privada: as funções são procuradas em tempo de execução e, se sumirem numa
/// versão do macOS, nada quebra (o cursor só volta a não mudar com o DeskWeb em segundo plano).
enum BackgroundCursor {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    private static let log = Logger(subsystem: "me.fwahl.deskweb", category: "cursor")

    static func enable() {
        let all = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let main = dlsym(all, "CGSMainConnectionID"), let set = dlsym(all, "CGSSetConnectionProperty") else {
            log.error("DeskWeb: cursor em segundo plano indisponível nesta versão do macOS")
            return
        }
        let connection = unsafeBitCast(main, to: MainConnection.self)()
        let error = unsafeBitCast(set, to: SetProperty.self)(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        if error != 0 { log.error("DeskWeb: cursor em segundo plano recusado (\(error))") }
    }
}
