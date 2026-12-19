import AppKit
import Combine
import DeskWebCore
import WebKit

/// Uma tela a fotografar: o contexto já vem no modo da tela de bloqueio (sem widgets, sem agenda,
/// movimento reduzido e com as opções de `lockScreen` do manifesto).
struct LockScreenJob {
    let screenID: String
    let screen: NSScreen
    let context: DeskContext
}

/// Ajustes › Tela de bloqueio: refaz uma foto parada do papel de parede de cada tela e a põe como papel de parede
/// do macOS, que é o que a tela de bloqueio e a de login mostram (o app não desenha nelas).
/// Refaz pelo intervalo dos ajustes (só com o Mac em uso) e quando a proteção de tela começa, a tela apaga ou bloqueia.
final class LockScreenController: ObservableObject {
    @Published private(set) var lastUpdate: Date?
    @Published private(set) var lastError: String?
    /// Telas com foto aplicada agora.
    @Published private(set) var appliedScreens: Set<String> = []

    var settings = LockScreenSettings() {
        didSet { if settings != oldValue { settingsChanged(from: oldValue) } }
    }
    /// Telas que servem agora (página padrão com papel de parede compatível).
    var jobs: () -> [LockScreenJob] = { [] }
    /// Todas as telas conectadas (id do DeskWeb → NSScreen), para voltar o papel de parede de antes.
    var screens: () -> [String: NSScreen] = { [:] }
    var system: () -> SystemSnapshot? = { nil }
    var conditions: () -> LockScreenConditions = { LockScreenConditions() }

    private let store = LockScreenImageStore()
    private var timer: Timer?
    private var renderers: [String: LockScreenRenderer] = [:]
    private var thumbnails: [String: LockScreenThumbnail] = [:]
    private var lastLocking = Date.distantPast
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init() {
        observeLocking()
        observeSpaces()
    }

    deinit {
        timer?.invalidate()
        observers.forEach { $0.0.removeObserver($0.1) }
    }

    // MARK: - Quando refazer

    /// Papel de parede, opções ou telas mudaram (ou o app abriu): refaz se a função estiver ligada.
    func contentChanged() {
        reconcileOnce()
        refresh(.changed)
    }

    /// App abrindo, depois de ligar `screens`: com a função desligada, volta o papel de parede de antes nas
    /// telas que ainda mostram uma foto nossa (desligada com o app fechado, ou o app caiu com ela ligada).
    func start() {
        reconcileOnce()
    }

    /// Uma vez, com as telas já conhecidas: sem elas, `disable` não saberia quais fotos ainda estão em uso
    /// e apagaria a que o macOS mostra.
    private var reconciled = false
    private func reconcileOnce() {
        guard !reconciled, !screens().isEmpty else { return }
        reconciled = true
        if !settings.enabled { disable() }
    }

    /// Botão "Atualizar agora" dos Ajustes.
    func refreshNow() {
        refresh(.changed)
    }

    private func settingsChanged(from old: LockScreenSettings) {
        scheduleTimer() // desligado, só para o timer
        if old.enabled && !settings.enabled {
            disable()
            return
        }
        if settings.enabled && !old.enabled {
            store.forgetOriginals() // o que o macOS mostra agora é o papel de parede de antes
            store.clean(keeping: Set(screens().keys))
            refresh(.changed)
        }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = nil
        guard settings.enabled else { return }
        let timer = Timer(timeInterval: settings.interval.seconds, repeats: true) { [weak self] _ in
            self?.refresh(.timer)
        }
        timer.tolerance = 20 // deixa o macOS juntar com outros despertares
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// A proteção de tela começa antes do bloqueio e a tela apaga junto com ele: cada um chega sozinho ou em
    /// sequência, então refaz uma vez a cada 30 s no máximo.
    private func observeLocking() {
        let locking: () -> Void = { [weak self] in
            guard let self, Date().timeIntervalSince(self.lastLocking) > 30 else { return }
            self.lastLocking = Date()
            self.refresh(.locking)
        }
        let distributed = DistributedNotificationCenter.default()
        for name in ["com.apple.screensaver.didstart", "com.apple.screenIsLocked"] {
            observers.append((distributed, distributed.addObserver(forName: NSNotification.Name(name), object: nil, queue: .main) { _ in locking() }))
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observers.append((workspace, workspace.addObserver(forName: name, object: nil, queue: .main) { _ in locking() }))
        }
    }

    /// O macOS só troca o papel de parede da mesa (Space) ativa de cada tela: as outras mesas ficam com a foto
    /// antiga, que `write` já apagou. Ao entrar numa mesa, ela recebe a foto atual (ou, com a função desligada,
    /// volta o papel de parede de antes se ainda estiver com uma foto nossa).
    private func observeSpaces() {
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append((workspace, workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.syncActiveSpace()
        }))
    }

    private func syncActiveSpace() {
        guard settings.enabled else {
            restoreOriginals()
            return
        }
        let workspace = NSWorkspace.shared
        for (id, screen) in screens() where appliedScreens.contains(id) {
            guard let current = store.current(screen: id) else { continue }
            let showing = workspace.desktopImageURL(for: screen)
            guard showing?.lastPathComponent != current.lastPathComponent else { continue }
            store.rememberOriginal(showing, screen: id)
            do {
                try workspace.setDesktopImageURL(current, for: screen, options: Self.imageOptions)
            } catch {
                NSLog("DeskWeb: tela de bloqueio: não atualizou a mesa: \(error.localizedDescription)")
            }
        }
    }

    private static let imageOptions: [NSWorkspace.DesktopImageOptionKey: Any] = [
        .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
        .allowClipping: true,
    ]

    // MARK: - Foto

    private func refresh(_ trigger: LockScreenTrigger) {
        guard LockScreenPolicy.shouldRefresh(trigger, settings: settings, conditions: conditions()) else { return }
        let snapshot = system()
        for job in jobs() where renderers[job.screenID] == nil {
            let renderer = LockScreenRenderer(size: job.screen.frame.size, context: job.context, system: snapshot)
            renderers[job.screenID] = renderer
            renderer.render { [weak self] image in
                guard let self else { return }
                self.renderers[job.screenID] = nil
                guard let image else {
                    self.lastError = String(localized: "Não deu para gerar a foto da tela \(job.context.screen.index).", bundle: .ui)
                    return
                }
                self.apply(image, to: job, force: trigger == .changed)
            }
        }
    }

    /// Grava e aplica, a não ser que a foto saia igual à anterior e o macOS ainda esteja com ela.
    private func apply(_ snapshot: CGImage, to job: LockScreenJob, force: Bool) {
        // A janela da foto fica na tela principal: numa tela sem Retina a foto sairia em 2×, o dobro do arquivo.
        let pixelWidth = Int((job.screen.frame.width * job.screen.backingScaleFactor).rounded())
        let image = LockScreenImage.fitted(snapshot, width: pixelWidth)
        let thumbnail = LockScreenImage.thumbnail(image)
        let workspace = NSWorkspace.shared
        let showing = workspace.desktopImageURL(for: job.screen)
        let stillOurs = store.isOurs(showing) && showing?.lastPathComponent == store.current(screen: job.screenID)?.lastPathComponent
        if !force, stillOurs, let thumbnail, let previous = thumbnails[job.screenID], previous.nearlyEquals(thumbnail) {
            return
        }
        guard let data = LockScreenImage.jpeg(image) else {
            lastError = String(localized: "Não deu para gerar a foto da tela \(job.context.screen.index).", bundle: .ui)
            return
        }
        do {
            store.rememberOriginal(showing, screen: job.screenID)
            let url = try store.write(data, screen: job.screenID)
            try workspace.setDesktopImageURL(url, for: job.screen, options: Self.imageOptions)
            thumbnails[job.screenID] = thumbnail
            appliedScreens.insert(job.screenID)
            lastUpdate = Date()
            lastError = nil
        } catch {
            NSLog("DeskWeb: tela de bloqueio: \(error.localizedDescription)")
            lastError = error.localizedDescription
        }
    }

    /// Desligou: volta o papel de parede de antes nas telas que ainda estão com a foto e apaga as fotos.
    private func disable() {
        renderers.values.forEach { $0.cancel() }
        renderers.removeAll()
        restoreOriginals()
        thumbnails.removeAll()
        appliedScreens.removeAll()
        lastUpdate = nil
        lastError = nil
    }

    /// Volta o papel de parede de antes nas telas cuja mesa ativa ainda mostra uma foto nossa e apaga as fotos
    /// que nenhuma tela mostra mais. Os originais ficam guardados enquanto alguma mesa ainda pode estar com a
    /// foto: só somem quando a função for ligada de novo (`rememberOriginal` não troca um original já guardado).
    private func restoreOriginals() {
        let workspace = NSWorkspace.shared
        let originals = store.originals()
        for (id, screen) in screens() where store.isOurs(workspace.desktopImageURL(for: screen)) {
            guard let original = originals[id] else { continue }
            do {
                try workspace.setDesktopImageURL(original, for: screen, options: workspace.desktopImageOptions(for: screen) ?? [:])
            } catch {
                NSLog("DeskWeb: não voltou o papel de parede de antes: \(error.localizedDescription)")
            }
        }
        // Só apaga as fotos que nenhuma tela mostra mais (uma tela sem o original guardado fica com a foto).
        let inUse = Set(screens().compactMap { id, screen in store.isOurs(workspace.desktopImageURL(for: screen)) ? id : nil })
        store.clean(keeping: inUse)
    }
}

// MARK: - Imagem

enum LockScreenImage {
    /// JPEG em qualidade alta: com os gradientes do céu fica bem menor que PNG sem diferença que se veja.
    static func jpeg(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.88])
    }

    /// Reduz para `width` pixels de largura (mantendo a proporção) quando a foto vem maior; senão devolve igual.
    static func fitted(_ image: CGImage, width: Int) -> CGImage {
        guard width > 0, image.width > width + 1 else { return image }
        let height = Int((Double(image.height) * Double(width) / Double(image.width)).rounded())
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    static func thumbnail(_ image: CGImage) -> LockScreenThumbnail? {
        let width = LockScreenThumbnail.width
        let height = LockScreenThumbnail.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? LockScreenThumbnail(pixels: pixels) : nil
    }
}

// MARK: - Página escondida

/// Abre a página padrão numa janela fora das telas (nunca aparece), espera assentar e tira a foto.
/// Uma por tela e por foto: depois fecha tudo, para não deixar um WebKit a mais rodando.
final class LockScreenRenderer: NSObject, WKNavigationDelegate {
    /// Tempo para o papel de parede montar, as fontes carregarem e a transição de entrada acabar.
    private static let settle: TimeInterval = 3
    private static let timeout: TimeInterval = 40

    private let size: NSSize
    private let context: DeskContext
    private let system: SystemSnapshot?
    private var window: NSWindow?
    private var webView: WKWebView?
    private var completion: ((CGImage?) -> Void)?
    private var deadline: DispatchWorkItem?

    init(size: NSSize, context: DeskContext, system: SystemSnapshot?) {
        self.size = size
        self.context = context
        self.system = system
    }

    func render(_ completion: @escaping (CGImage?) -> Void) {
        guard let file = TemplateFiles.url(for: .sky) else {
            completion(nil)
            return
        }
        self.completion = completion
        let config = WKWebViewConfiguration()
        config.userContentController.addUserScript(WKUserScript(
            source: Pages.bridge(contextJSON: context.json(), systemJSON: (system ?? SystemSnapshot()).json()),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        let webView = WKWebView(frame: NSRect(origin: .zero, size: size), configuration: config)
        webView.navigationDelegate = self
        // Bem longe de qualquer tela: a janela existe para o WebKit desenhar, mas ninguém a vê.
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -100_000, y: -100_000), size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.contentView = webView
        window.orderFrontRegardless()
        self.window = window
        self.webView = webView

        let work = DispatchWorkItem { [weak self] in self?.finish(nil) }
        deadline = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.timeout, execute: work)

        let target = context.applying(to: file, extra: system?.queryItems ?? [])
        webView.loadFileURL(target, allowingReadAccessTo: file.deletingLastPathComponent())
    }

    func cancel() {
        completion = nil
        finish(nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle) { [weak self] in
            guard let self, let webView = self.webView else { return }
            let config = WKSnapshotConfiguration()
            config.afterScreenUpdates = true
            webView.takeSnapshot(with: config) { [weak self] image, error in
                if let error { NSLog("DeskWeb: foto da tela de bloqueio falhou: \(error.localizedDescription)") }
                self?.finish(image?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        NSLog("DeskWeb: página da tela de bloqueio falhou: \(error.localizedDescription)")
        finish(nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        NSLog("DeskWeb: página da tela de bloqueio falhou: \(error.localizedDescription)")
        finish(nil)
    }

    private func finish(_ image: CGImage?) {
        deadline?.cancel()
        deadline = nil
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeAllUserScripts()
        window?.orderOut(nil)
        window?.close()
        webView = nil
        window = nil
        let done = completion
        completion = nil
        done?(image)
    }
}
