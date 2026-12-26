import DeskWebCore
import WebKit

/// Entrega à página padrão as fotos e os vídeos escolhidos em Ajustes › Papéis de parede (`deskweb-media://`).
/// O vídeo pede o arquivo em trechos; cada um é lido do disco na hora, sem carregar o arquivo inteiro.
final class MediaServer: NSObject, WKURLSchemeHandler {
    /// Arquivos e pastas liberados agora; vazio numa tela com URL própria.
    var sources: () -> Set<String> = { [] }
    private let queue = DispatchQueue(label: "me.fwahl.deskweb.media", qos: .userInitiated, attributes: .concurrent)
    /// Pedidos que a página ainda espera: responder a um cancelado derruba o app.
    private var active = Set<ObjectIdentifier>()
    private static let chunk = 1 << 20

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, let path = MediaFiles.path(for: url, in: sources()) else {
            return task.didFailWithError(URLError(.noPermissionsToReadFile))
        }
        let header = task.request.value(forHTTPHeaderField: "Range")
        active.insert(ObjectIdentifier(task))
        queue.async { [weak self] in self?.send(path, url: url, range: header, to: task) }
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
        active.remove(ObjectIdentifier(task))
    }

    private func send(_ path: String, url: URL, range header: String?, to task: WKURLSchemeTask) {
        do {
            let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
            defer { try? file.close() }
            let size = Int(try file.seekToEnd())
            var headers = ["Content-Type": MediaFiles.contentType(path), "Accept-Ranges": "bytes"]
            guard size > 0 else { throw URLError(.zeroByteResource) }
            var wanted = 0...(size - 1)
            if let header {
                guard let range = MediaFiles.range(header, size: size) else { throw URLError(.badServerResponse) }
                wanted = range
                headers["Content-Range"] = "bytes \(range.lowerBound)-\(range.upperBound)/\(size)"
            }
            headers["Content-Length"] = String(wanted.count)
            guard let response = HTTPURLResponse(url: url, statusCode: header == nil ? 200 : 206, httpVersion: "HTTP/1.1", headerFields: headers),
                  reply(to: task, { $0.didReceive(response) }) else { return }
            try file.seek(toOffset: UInt64(wanted.lowerBound))
            var left = wanted.count
            while left > 0 {
                guard let data = try file.read(upToCount: min(left, Self.chunk)), !data.isEmpty else { throw URLError(.cannotDecodeRawData) }
                left -= data.count
                guard reply(to: task, { $0.didReceive(data) }) else { return }
            }
            finish(task) { $0.didFinish() }
        } catch {
            finish(task) { $0.didFailWithError(error) }
        }
    }

    /// Na main, onde o WebKit cancela; false = a página desistiu. Espera a entrega, para um vídeo grande não encher a memória.
    private func reply(to task: WKURLSchemeTask, _ action: (WKURLSchemeTask) -> Void) -> Bool {
        DispatchQueue.main.sync {
            guard active.contains(ObjectIdentifier(task)) else { return false }
            action(task)
            return true
        }
    }

    private func finish(_ task: WKURLSchemeTask, _ action: (WKURLSchemeTask) -> Void) {
        if reply(to: task, action) { DispatchQueue.main.async { self.active.remove(ObjectIdentifier(task)) } }
    }
}
