import AppKit
import DeskWebCore
import Foundation

/// Seção Desenvolvedor (4 cliques no ícone em Ajustes › Geral e Sobre): mantém o Lab do projeto rodando
/// (o Vite em web/) e o abre no navegador. Se outro terminal já serve o Lab na porta, usa esse.
final class LabServer: ObservableObject {
    enum Status: Equatable {
        case off
        case starting
        /// `external`: o Lab já estava rodando fora do app (um `npm run dev` no terminal).
        case running(external: Bool)
        case failed(String)
    }

    private enum Key {
        static let developer = "developerMode"
        static let keepAlive = "labKeepAlive"
        static let sourceRoot = "labSourceRoot"
    }

    @Published private(set) var status: Status = .off
    @Published var developerMode: Bool {
        didSet {
            defaults.set(developerMode, forKey: Key.developer)
            if !developerMode { keepAlive = false }
        }
    }
    @Published var keepAlive: Bool {
        didSet {
            defaults.set(keepAlive, forKey: Key.keepAlive)
            if keepAlive { ensureRunning() } else { stop() }
        }
    }
    /// Pasta do projeto escolhida nos Ajustes; vazia usa a do build.
    @Published var sourceOverride: String {
        didSet {
            defaults.set(sourceOverride.isEmpty ? nil : sourceOverride, forKey: Key.sourceRoot)
            failures = 0
            if case .failed = status { status = .off }
            if keepAlive, process == nil { ensureRunning() }
        }
    }

    private let defaults: UserDefaults
    private var wanted = false
    private var openWhenReady = false
    private var process: Process?
    private var output = ""
    private var failures = 0
    private var nextAttempt = Date.distantPast
    private var timer: Timer?
    private var probing = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        developerMode = defaults.bool(forKey: Key.developer)
        keepAlive = defaults.bool(forKey: Key.keepAlive)
        sourceOverride = defaults.string(forKey: Key.sourceRoot) ?? ""
    }

    var bundledRoot: String? { Bundle.main.object(forInfoDictionaryKey: Lab.sourceRootKey) as? String }
    var sourceRoot: URL? { Lab.sourceRoot(override: sourceOverride, bundled: bundledRoot) }
    var problem: Lab.Problem? { Lab.problem(root: sourceRoot) }
    var isRunning: Bool { if case .running = status { return true } else { return false } }

    /// Na abertura do app: volta a rodar se ficou ligado.
    func startIfWanted() {
        if developerMode, keepAlive { ensureRunning() }
    }

    /// Abre o Lab no navegador; se não estiver rodando, sobe o servidor e abre quando responder.
    func open() {
        if isRunning {
            NSWorkspace.shared.open(Lab.url)
        } else {
            openWhenReady = true
            ensureRunning()
        }
    }

    /// Ao sair do app: o Vite não fica para trás.
    func shutdown() {
        wanted = false
        timer?.invalidate()
        process?.terminate()
    }

    private func ensureRunning() {
        wanted = true
        failures = 0
        nextAttempt = .distantPast
        if timer == nil {
            let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.tick() }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        tick()
    }

    private func stop() {
        wanted = false
        openWhenReady = false
        timer?.invalidate()
        timer = nil
        process?.terminate()
        process = nil
        status = .off
    }

    /// A cada 3 s: o Lab responde? Se não e não há servidor nosso, sobe um (com espera depois de falhas).
    private func tick() {
        guard wanted, !probing else { return }
        probing = true
        probe { [weak self] ok in
            guard let self else { return }
            probing = false
            guard wanted else { return }
            if ok {
                failures = 0
                status = .running(external: process == nil)
                if openWhenReady {
                    openWhenReady = false
                    NSWorkspace.shared.open(Lab.url)
                }
            } else if process == nil {
                if Date() >= nextAttempt { spawn() }
            } else if status != .starting {
                status = .starting
            }
        }
    }

    private func probe(_ done: @escaping (Bool) -> Void) {
        var request = URLRequest(url: Lab.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1.5)
        request.httpMethod = "HEAD"
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async { done(ok) }
        }.resume()
    }

    private func spawn() {
        if let problem {
            status = .failed(Self.message(for: problem))
            openWhenReady = false
            return
        }
        guard let root = sourceRoot else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", Lab.command]
        process.currentDirectoryURL = root.appendingPathComponent("web")
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        output = ""
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.output = String((self.output + text).suffix(8000))
            }
        }
        process.terminationHandler = { [weak self] ended in
            pipe.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async {
                guard let self, self.process === ended else { return }
                self.process = nil
                guard self.wanted else { return }
                self.failures += 1
                self.nextAttempt = Date().addingTimeInterval(Lab.retryDelay(failures: self.failures))
                let detail = Lab.tail(self.output)
                self.status = .failed(detail.isEmpty ? String(localized: "O Lab parou sem mensagem.", bundle: .ui) : detail)
            }
        }
        do {
            try process.run()
            self.process = process
            status = .starting
        } catch {
            failures += 1
            nextAttempt = Date().addingTimeInterval(Lab.retryDelay(failures: failures))
            status = .failed(error.localizedDescription)
        }
    }

    static func message(for problem: Lab.Problem) -> String {
        switch problem {
        case .noFolder:
            return String(localized: "Escolha a pasta do projeto do DeskWeb.", bundle: .ui)
        case .notProject:
            return String(localized: "Essa pasta não tem web/lab.html: não é o projeto do DeskWeb.", bundle: .ui)
        case .noDependencies:
            return String(localized: "Faltam as dependências: rode npm --prefix web ci na pasta do projeto.", bundle: .ui)
        }
    }
}
