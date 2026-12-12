import AppKit
import DeskWebCore
import WebKit

/// Uma janela + WKWebView ocupando uma tela, no nível do papel de parede.
final class ScreenWallpaper: NSObject, WKNavigationDelegate {
    /// Abaixo da camada de ícones do Finder: só visual.
    private static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
    /// Logo acima dos ícones e abaixo das janelas normais: recebe cliques.
    private static let interactiveLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    let screenID: String
    /// URL configurada, sem os parâmetros `deskweb_*`.
    private(set) var currentURL: URL?
    private(set) var context: DeskContext
    private(set) var system: SystemSnapshot?
    private let window: WallpaperWindow
    private let webView: WKWebView
    /// Última imagem da página, mostrada no lugar dela enquanto estiver pausada.
    private let frozen = NSImageView()
    /// Mensagens da página padrão (disposição dos widgets, fim da edição).
    var onMessage: ((PageMessage) -> Void)?
    /// `deskweb.fetch` dos widgets: chamada com a chave de uma conta. Responde `{ status, body, headers }` ou `{ error, message }`.
    var onAccountRequest: ((AccountsClient.Call, @escaping ([String: Any]) -> Void) -> Void)?
    /// A mesa desta tela ficou coberta (true) ou apareceu (false).
    var onCoveredChange: ((Bool) -> Void)?
    private(set) var isCovered = false
    private(set) var isPaused = false
    private var pendingPause: DispatchWorkItem?
    private var occlusionObserver: NSObjectProtocol?

    init(screen: NSScreen, screenID: String, context: DeskContext) {
        self.screenID = screenID
        self.context = context

        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = [] // vídeo com autoplay
        webView = WKWebView(frame: screen.frame, configuration: config)
        if #available(macOS 13.3, *) { webView.isInspectable = true }

        window = WallpaperWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isReleasedWhenClosed = false
        window.level = Self.desktopLevel
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false

        super.init()
        config.userContentController.add(MessageProxy(owner: self), name: "deskweb")
        config.userContentController.addScriptMessageHandler(AccountProxy(owner: self), contentWorld: .page, name: "deskwebAccount")
        webView.navigationDelegate = self
        let container = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        container.autoresizesSubviews = true
        for view in [webView, frozen] as [NSView] {
            view.frame = container.bounds
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
        }
        frozen.imageScaling = .scaleAxesIndependently
        frozen.isHidden = true
        window.contentView = container
        applyOpacity()
        window.orderFront(nil)
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
        ) { [weak self] _ in
            self?.occlusionChanged()
        }
    }

    // MARK: - Pausa (Ajustes › Energia)

    private func occlusionChanged() {
        let covered = !window.occlusionState.contains(.visible)
        guard covered != isCovered else { return }
        isCovered = covered
        onCoveredChange?(covered)
    }

    /// Pausar: depois de `delay` segundos (se ainda valer), troca a página pela última imagem dela e a esconde;
    /// o WebKit então para relógios, animações e vídeo. Retomar é na hora.
    func setPaused(_ paused: Bool, delay: TimeInterval) {
        guard paused else {
            pendingPause?.cancel()
            pendingPause = nil
            if isPaused { thaw() }
            return
        }
        guard !isPaused, pendingPause == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.pendingPause = nil
            self?.freeze()
        }
        pendingPause = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func freeze() {
        isPaused = true
        webView.takeSnapshot(with: nil) { [weak self] image, error in
            guard let self, self.isPaused else { return }
            if let error { NSLog("DeskWeb: sem imagem da página ao pausar: \(error.localizedDescription)") }
            self.frozen.image = image
            self.frozen.isHidden = image == nil
            self.webView.isHidden = true
            self.webView.setAllMediaPlaybackSuspended(true)
        }
    }

    private func thaw() {
        isPaused = false
        if webView.isHidden { webView.setAllMediaPlaybackSuspended(false) } // sempre em pares com o freeze
        webView.isHidden = false
        frozen.isHidden = true
        frozen.image = nil
    }

    func load(_ url: URL?) {
        currentURL = url
        installBridge()
        guard let url else {
            loadDefaultPage()
            return
        }
        let target = context.applying(to: url, extra: system?.queryItems ?? [])
        if url.isFileURL {
            webView.loadFileURL(target, allowingReadAccessTo: URL(fileURLWithPath: url.path).deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: target))
        }
    }

    /// Página padrão (tela sem URL própria), conforme o template escolhido nos Ajustes.
    private func loadDefaultPage() {
        switch context.settings.template {
        case .classic:
            webView.loadHTMLString(Pages.welcome, baseURL: nil)
        case .sky, .panel:
            let template = context.settings.template
            guard let file = TemplateFiles.url(for: template) else {
                webView.loadHTMLString(Pages.error(url: nil,
                                                   message: String(localized: "O template \(template.title) não está dentro do app. Gere o app com scripts/build-app.sh.", bundle: .ui)),
                                       baseURL: nil)
                return
            }
            let target = context.applying(to: file, extra: system?.queryItems ?? [])
            webView.loadFileURL(target, allowingReadAccessTo: file.deletingLastPathComponent())
        }
    }

    /// Atualiza `window.deskweb` na página aberta e dispara `deskweb:change`, sem recarregar.
    /// Se a tela usa a página padrão e o template mudou, carrega o novo template.
    func updateContext(_ newContext: DeskContext) {
        guard newContext != context else { return }
        // Céu e Painel são a mesma página, que troca de cena ao vivo; só o Clássico pede outro carregamento.
        let templateChanged = (newContext.settings.template == .classic) != (context.settings.template == .classic)
        context = newContext
        if currentURL == nil && templateChanged {
            applyOpacity()
            load(nil)
            return
        }
        applyOpacity()
        installBridge() // vale para o próximo carregamento
        webView.evaluateJavaScript("window.deskweb && window.deskweb.__update(\(context.json()));") { _, error in
            if let error { NSLog("DeskWeb: falha ao avisar a página: \(error.localizedDescription)") }
        }
    }

    /// Novas métricas: atualiza `window.deskweb.system` e dispara `deskweb:system`, sem recarregar.
    func updateSystem(_ snapshot: SystemSnapshot?) {
        system = snapshot
        installBridge() // vale para o próximo carregamento
        webView.evaluateJavaScript("window.deskweb && window.deskweb.__system(\((snapshot ?? SystemSnapshot()).json()));") { _, error in
            if let error { NSLog("DeskWeb: falha ao enviar métricas: \(error.localizedDescription)") }
        }
    }

    /// Abaixo de 1, o papel de parede do macOS aparece por trás da página.
    private func applyOpacity() {
        let opacity = context.settings.opacity
        window.isOpaque = opacity >= 1
        window.backgroundColor = opacity >= 1 ? .black : .clear
        window.alphaValue = CGFloat(opacity)
    }

    /// Injeta `window.deskweb` antes de qualquer script da página.
    private func installBridge() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.addUserScript(WKUserScript(
            source: Pages.bridge(contextJSON: context.json(), systemJSON: (system ?? SystemSnapshot()).json()),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
    }

    func reload() {
        load(currentURL)
    }

    func update(screen: NSScreen) {
        window.setFrame(screen.frame, display: true)
    }

    func setInteractive(_ interactive: Bool) {
        window.acceptsKeyFocus = interactive
        window.ignoresMouseEvents = !interactive
        window.level = interactive ? Self.interactiveLevel : Self.desktopLevel
        if !interactive, window.isKeyWindow { window.resignKey() }
        window.orderFront(nil)
    }

    func makeKey() {
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(webView)
    }

    var frame: NSRect { window.frame }

    func close() {
        pendingPause?.cancel()
        if let occlusionObserver { NotificationCenter.default.removeObserver(occlusionObserver) }
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.configuration.userContentController.removeAllUserScripts()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "deskweb")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "deskwebAccount", contentWorld: .page)
        window.orderOut(nil)
        window.close() // isReleasedWhenClosed = false: a memória sai quando este objeto for liberado
    }

    /// Só a página padrão (arquivo de dentro do app) pode mexer na disposição; sites configurados por URL, não.
    fileprivate func receive(_ message: WKScriptMessage) {
        guard currentURL == nil, message.frameInfo.isMainFrame, webView.url?.isFileURL == true,
              let parsed = PageMessage.parse(message.body) else { return }
        onMessage?(parsed)
    }

    /// Contas só na página padrão (arquivo de dentro do app), onde ficam os widgets; sites por URL nunca chegam aqui.
    fileprivate func receiveAccount(_ message: WKScriptMessage, reply: @escaping ([String: Any]) -> Void) {
        guard currentURL == nil, message.frameInfo.isMainFrame, webView.url?.isFileURL == true else {
            reply(["error": "page", "message": "deskweb.fetch só funciona na página padrão do DeskWeb"])
            return
        }
        guard let call = AccountsClient.Call(message.body), let onAccountRequest else {
            reply(["error": "request", "message": "pedido inválido"])
            return
        }
        onAccountRequest(call, reply)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showError(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showError(error)
    }

    private func showError(_ error: Error) {
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return } // nova navegação interrompeu a anterior
        NSLog("DeskWeb: falha ao carregar \(currentURL?.absoluteString ?? "-") em \(context.screen.name): \(error.localizedDescription)")
        webView.loadHTMLString(Pages.error(url: currentURL, message: error.localizedDescription), baseURL: nil)
    }
}

/// Canal com resposta (Promise no JavaScript) para `deskweb.fetch`.
private final class AccountProxy: NSObject, WKScriptMessageHandlerWithReply {
    weak var owner: ScreenWallpaper?

    init(owner: ScreenWallpaper) {
        self.owner = owner
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let owner else {
            replyHandler(["error": "page", "message": "tela fechada"], nil)
            return
        }
        owner.receiveAccount(message) { replyHandler($0, nil) }
    }
}

/// O WKUserContentController segura o handler com referência forte; o proxy evita o ciclo.
private final class MessageProxy: NSObject, WKScriptMessageHandler {
    weak var owner: ScreenWallpaper?

    init(owner: ScreenWallpaper) {
        self.owner = owner
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.receive(message)
    }
}
