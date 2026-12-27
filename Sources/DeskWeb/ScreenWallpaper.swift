import AppKit
import DeskWebCore
import WebKit

/// Uma janela + WKWebView ocupando uma tela, no nível do papel de parede.
final class ScreenWallpaper: NSObject, WKNavigationDelegate, WKUIDelegate {
    /// Abaixo da camada de ícones do Finder: só visual.
    private static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
    /// Logo acima dos ícones e abaixo das janelas normais: recebe cliques.
    private static let interactiveLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    /// A tela, ou a mesa com perfil próprio (`DeskID`).
    let screenID: String
    /// Mesa a que a janela fica presa; nil = aparece em todas.
    private let space: Int?
    /// Já está nas mesas certas. Até lá, uma janela presa fica transparente: ela nasce na mesa à vista.
    private var isPlaced: Bool
    /// Mesas em que esta janela não aparece (o perfil delas não mostra nada nesta tela).
    private var hiddenSpaces: Set<Int> = []
    /// URL configurada, sem os parâmetros `deskweb_*`.
    private(set) var currentURL: URL?
    private(set) var context: DeskContext
    private(set) var system: SystemSnapshot?
    private let window: WallpaperWindow
    private let webView: DesktopWebView
    /// Última imagem da página, mostrada no lugar dela enquanto estiver pausada.
    private let frozen = FrozenView()
    /// Mensagens da página padrão (disposição dos widgets, fim da edição).
    var onMessage: ((PageMessage) -> Void)?
    /// `deskweb.fetch` dos widgets: chamada com a chave de uma conta. Responde `{ status, body, headers }` ou `{ error, message }`.
    var onAccountRequest: ((AccountsClient.Call, @escaping ([String: Any]) -> Void) -> Void)?
    /// A mesa desta tela ficou coberta (true) ou apareceu (false).
    var onCoveredChange: ((Bool) -> Void)?
    /// Clique na imagem da página pausada (só chega no modo interação): retomar.
    var onPausedClick: (() -> Void)? {
        get { frozen.onClick }
        set { frozen.onClick = newValue }
    }
    /// Arquivos soltos na página (do Finder ou do Dock) num ponto dela; true = tratados (vira atalho na mesa).
    var onFileDrop: (([URL], CGPoint) -> Bool)? {
        get { webView.fileDrop }
        set { webView.fileDrop = newValue }
    }
    /// Itens do botão direito no ponto da página (em pontos, do canto superior esquerdo); nil = menu do WebKit.
    var contextMenu: ((CGPoint) -> [NSMenuItem]?)? {
        get { webView.contextMenu }
        set { webView.contextMenu = newValue; frozen.contextMenu = newValue }
    }
    private let media = MediaServer()
    /// Fotos e vídeos (arquivos e pastas) que a página padrão pode ler.
    var mediaSources: () -> Set<String> = { [] }
    private(set) var isCovered = false
    private(set) var isPaused = false
    private var pendingPause: DispatchWorkItem?
    private var occlusionObserver: NSObjectProtocol?

    init(screen: NSScreen, screenID: String, space: Int? = nil, context: DeskContext) {
        self.screenID = screenID
        self.space = space
        isPlaced = space == nil
        self.context = context

        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = [] // vídeo com autoplay
        config.setURLSchemeHandler(media, forURLScheme: MediaFiles.scheme)
        webView = DesktopWebView(frame: screen.frame, configuration: config)
        if #available(macOS 13.3, *) { webView.isInspectable = true }

        window = WallpaperWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isReleasedWhenClosed = false
        window.level = Self.level(interactive: false, pinned: space != nil)
        window.collectionBehavior = space == nil ? [.canJoinAllSpaces, .stationary, .ignoresCycle] : [.stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false

        super.init()
        media.sources = { [weak self] in
            guard let self, self.currentURL == nil else { return [] } // um site nunca lê arquivos do Mac
            return self.mediaSources()
        }
        config.userContentController.add(MessageProxy(owner: self), name: "deskweb")
        config.userContentController.addScriptMessageHandler(AccountProxy(owner: self), contentWorld: .page, name: "deskwebAccount")
        webView.navigationDelegate = self
        webView.uiDelegate = self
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
        if space != nil { place() }
    }

    // MARK: - Mesas (Spaces)

    /// A janela de uma mesa fica por cima da que aparece em todas.
    private static func level(interactive: Bool, pinned: Bool) -> NSWindow.Level {
        NSWindow.Level(rawValue: (interactive ? interactiveLevel : desktopLevel).rawValue + (pinned ? 1 : 0))
    }

    var isPinned: Bool { space != nil }
    var isOnActiveSpace: Bool { window.isOnActiveSpace }

    /// Não aparece nestas mesas: lá fica o papel de parede do macOS.
    func hide(on spaces: Set<Int>) {
        guard space == nil, spaces != hiddenSpaces else { return }
        let back = hiddenSpaces.subtracting(spaces)
        hiddenSpaces = spaces
        if !back.isEmpty { Spaces.add(window: window.windowNumber, to: back) }
        if !spaces.isEmpty { place() }
    }

    /// O macOS leva um instante para conhecer uma janela nova: tenta de novo até ela estar no lugar.
    private func place(attempt: Int = 1) {
        let done = space.map { Spaces.move(window: window.windowNumber, to: $0) }
            ?? (hiddenSpaces.isEmpty || Spaces.remove(window: window.windowNumber, from: hiddenSpaces))
        if done {
            isPlaced = true
            applyOpacity()
            occlusionChanged()
        } else if attempt < 20 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.place(attempt: attempt + 1) }
        } else {
            NSLog("DeskWeb: o macOS não aceitou a janela na mesa pedida") // presa, continua transparente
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

    /// Página padrão (tela sem URL própria): sempre carrega o host Vue que monta papéis de parede da Galeria
    /// ou a tela de boas-vindas quando nenhum papel de parede está instalado.
    private func loadDefaultPage() {
        guard let file = TemplateFiles.url(for: .sky) else {
            webView.loadHTMLString(Pages.error(url: nil,
                                               message: String(localized: "O host da página padrão não está dentro do app. Gere o app com scripts/build-app.sh.", bundle: .ui)),
                                   baseURL: nil)
            return
        }
        let target = context.applying(to: file, extra: system?.queryItems ?? [])
        webView.loadFileURL(target, allowingReadAccessTo: file.deletingLastPathComponent())
    }

    /// Atualiza `window.deskweb` na página aberta e dispara `deskweb:change`, sem recarregar.
    func updateContext(_ newContext: DeskContext) {
        guard newContext != context else { return }
        context = newContext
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
        window.alphaValue = isPlaced ? CGFloat(opacity) : 0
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

    /// Imagem da página como está agora (pausada: a última imagem dela).
    func snapshot(_ completion: @escaping (NSImage?) -> Void) {
        if isPaused, let image = frozen.image { return completion(image) }
        webView.takeSnapshot(with: nil) { image, error in
            if let error { NSLog("DeskWeb: sem imagem da página: \(error.localizedDescription)") }
            completion(image)
        }
    }

    func update(screen: NSScreen) {
        window.setFrame(screen.frame, display: true)
    }

    func setInteractive(_ interactive: Bool) {
        window.acceptsKeyFocus = interactive
        window.ignoresMouseEvents = !interactive
        window.level = Self.level(interactive: interactive, pinned: isPinned)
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
        webView.uiDelegate = nil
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

    // MARK: - Links

    /// Na página padrão, um link clicado abre no navegador em vez de trocar o papel de parede.
    /// Sites configurados por URL navegam como sempre (só `target="_blank"` vai para o navegador).
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let isDefaultPage = currentURL == nil
        if isDefaultPage, navigationAction.navigationType == .linkActivated,
           navigationAction.targetFrame?.isMainFrame ?? true,
           let url = navigationAction.request.url {
            openExternally(url)
            return decisionHandler(.cancel)
        }
        decisionHandler(.allow)
    }

    /// `target="_blank"`, `window.open` e "Abrir link no navegador": nunca uma janela nova do WebKit.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { openExternally(url) }
        return nil
    }

    private func openExternally(_ url: URL) {
        guard let allowed = ExternalLink.url(url.absoluteString) else {
            NSLog("DeskWeb: link não aberto (esquema não permitido): \(url.scheme ?? "-")")
            return
        }
        NSWorkspace.shared.open(allowed)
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

/// WKWebView cujo botão direito mostra o menu da mesa no lugar do menu do WebKit (Recarregar).
/// Se a página tratar o clique direito (`preventDefault` no `contextmenu`), o WebKit não abre menu nenhum.
final class DesktopWebView: WKWebView {
    var contextMenu: ((CGPoint) -> [NSMenuItem]?)?
    var fileDrop: (([URL], CGPoint) -> Bool)?

    /// O WebKit só acompanha o mouse na janela ativa. No modo interação sempre ligado o DeskWeb fica atrás do
    /// app em uso: sem esta área, a página não via o mouse passar (sem :hover e sem a mãozinha nos widgets).
    private lazy var backgroundTracking = NSTrackingArea(
        rect: .zero, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self, userInfo: nil)

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        installBackgroundTracking()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        installBackgroundTracking()
    }

    private func installBackgroundTracking() {
        guard window != nil, !trackingAreas.contains(backgroundTracking) else { return }
        addTrackingArea(backgroundTracking)
    }


    /// Itens do WebKit que ficam no topo do menu: link (abrir no navegador, copiar), texto e imagem (copiar, colar).
    private static let kept: [String: String?] = [
        "WKMenuItemIdentifierOpenLinkInNewWindow": String(localized: "Abrir link no navegador", bundle: .ui),
        "WKMenuItemIdentifierCopyLink": nil,
        "WKMenuItemIdentifierCopy": nil,
        "WKMenuItemIdentifierCopyImage": nil,
        "WKMenuItemIdentifierPaste": nil,
        "WKMenuItemIdentifierLookUp": nil,
    ]

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        let point = pagePoint(event.locationInWindow)
        guard let items = contextMenu?(point), !items.isEmpty else {
            super.willOpenMenu(menu, with: event)
            return
        }
        let webKit = menu.items.filter { item in
            guard let id = item.identifier?.rawValue, let title = Self.kept[id] else { return false }
            if let title { item.title = title }
            return true
        }
        menu.removeAllItems()
        menu.autoenablesItems = false // respeita isEnabled dos itens (títulos cinza)
        webKit.forEach(menu.addItem)
        if !webKit.isEmpty { menu.addItem(.separator()) }
        items.forEach(menu.addItem)
    }

    private func pagePoint(_ inWindow: NSPoint) -> CGPoint {
        let local = convert(inWindow, from: nil)
        return CGPoint(x: local.x, y: isFlipped ? local.y : bounds.height - local.y)
    }

    // MARK: Arrastar do Finder

    private func fileURLs(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDrop != nil && !fileURLs(sender).isEmpty ? .link : super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileDrop != nil && !fileURLs(sender).isEmpty ? .link : super.draggingUpdated(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = fileURLs(sender)
        if !urls.isEmpty, let fileDrop, fileDrop(urls, pagePoint(sender.draggingLocation)) { return true }
        return super.performDragOperation(sender)
    }
}

/// Imagem da página pausada; no modo interação, um clique nela retoma a animação.
final class FrozenView: NSImageView {
    var onClick: (() -> Void)?
    /// O mesmo menu da mesa, também com a página pausada.
    var contextMenu: ((CGPoint) -> [NSMenuItem]?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let local = convert(event.locationInWindow, from: nil)
        let point = CGPoint(x: local.x, y: isFlipped ? local.y : bounds.height - local.y)
        guard let items = contextMenu?(point), !items.isEmpty else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        items.forEach(menu.addItem)
        return menu
    }

    override func mouseDown(with event: NSEvent) {
        guard let onClick else { return super.mouseDown(with: event) }
        onClick()
    }
}
