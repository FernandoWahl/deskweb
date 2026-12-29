import DeskWebCore
import WebKit

/// Lê e troca o que os widgets registram no armazenamento das páginas do app (`WidgetRecords`). Ele é um só para todas as
/// páginas locais: uma página vazia e invisível alcança os registros mesmo quando nenhuma tela mostra a página padrão.
@MainActor
final class WidgetRecordsPage: NSObject, WKNavigationDelegate {
    private let webView = WKWebView(frame: .zero)
    private var loading: CheckedContinuation<Void, Error>?

    static func read() async throws -> [String: String] {
        let result = try await WidgetRecordsPage().run(WidgetRecords.readScript)
        guard let records = result as? [String: String] else { throw BackupError.invalidFile }
        return records
    }

    static func replace(with records: [String: String]) async throws {
        _ = try await WidgetRecordsPage().run(WidgetRecords.replaceScript, records: records)
    }

    private func run(_ script: String, records: [String: String] = [:]) async throws -> Any? {
        webView.navigationDelegate = self
        try await withCheckedThrowingContinuation { continuation in
            loading = continuation
            webView.loadHTMLString("<!doctype html>", baseURL: Bundle.main.bundleURL)
        }
        return try await webView.callAsyncJavaScript(script, arguments: ["prefix": WidgetRecords.prefix, "records": records], contentWorld: .page)
    }

    private func finish(_ result: Result<Void, Error>) {
        loading?.resume(with: result)
        loading = nil
    }

    /// Só a página vazia daqui: nada leva esta WebView, que alcança os registros, para outro endereço.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        navigationAction.request.url?.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(.success(())) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(.failure(error)) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(.failure(error)) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish(.failure(URLError(.cannotLoadFromNetwork))) }
}
