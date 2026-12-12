import Foundation

/// Widgets que vinham dentro do app e viraram arquivos (0.16): o Relógio e a CPU foram para a galeria e o
/// exemplo "Contador de dias" saiu da biblioteca. Quem já usava continua com eles: o arquivo vai para a pasta
/// de widgets e as telas passam a apontar para ele, com a mesma posição, tamanho e opções.
public enum RetiredWidgets {
    public struct Move: Equatable {
        /// Id antigo nas telas.
        public let old: String
        /// Arquivo que passa a ser usado, na pasta de widgets.
        public let file: String
        /// Id na galeria, para a instalação aparecer lá (e receber versões novas); nil para o exemplo.
        public let galleryID: String?

        public var newID: String { "user:" + WidgetLibrary.baseName(of: URL(fileURLWithPath: file)) }
    }

    public static let moves: [Move] = [
        Move(old: "clock", file: "relogio.widget.vue", galleryID: "relogio"),
        Move(old: "cpu", file: "cpu.widget.vue", galleryID: "cpu"),
        Move(old: "example:contador-de-dias", file: "contador-de-dias.widget.vue", galleryID: nil),
    ]

    /// Para cada widget antigo ainda em uso: grava o arquivo na pasta (se ainda não existir) e troca nas telas.
    /// `source` dá o conteúdo do arquivo (copiado do app); sem conteúdo, aquele widget fica como está.
    /// Devolve os ids antigos que foram trocados.
    @discardableResult
    public static func migrate(store: ScreenStore, folder: URL, installs: GalleryInstalls,
                               fileManager: FileManager = .default, source: (Move) -> Data?) -> [String] {
        var moved: [String] = []
        for move in moves where store.usesWidget(move.old) {
            let target = folder.appendingPathComponent(move.file)
            if !fileManager.fileExists(atPath: target.path) {
                guard let data = source(move) else { continue }
                do {
                    try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
                    try data.write(to: target, options: .atomic)
                } catch {
                    NSLog("DeskWeb: não foi possível gravar \(move.file): \(error.localizedDescription)")
                    continue
                }
                if let id = move.galleryID {
                    installs.save(GalleryInstall(id: id, version: "1.0", file: move.file, sha256: GalleryPolicy.sha256(data)))
                }
            }
            store.replaceWidget(move.old, with: move.newID)
            moved.append(move.old)
        }
        return moved
    }
}
