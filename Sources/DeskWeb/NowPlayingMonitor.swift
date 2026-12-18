import DeskWebCore
import Foundation

/// "Tocando agora": mantém o ajudante NowPlayingBridge rodando e publica a música ou o vídeo que está tocando.
///
/// O MediaRemote só responde a processos da Apple desde o macOS 15.4, então o ajudante roda dentro do
/// `/usr/bin/perl` do sistema (técnica do projeto mediaremote-adapter). Ele manda uma linha de JSON por mudança
/// e recebe comandos (tocar, pausar, próxima, ir para) pelo stdin. Se cair, volta sozinho, com espera crescente.
final class NowPlayingMonitor: ObservableObject {
    enum Status: Equatable {
        case off
        case starting
        case running
        case unavailable(String)
    }

    @Published private(set) var latest: NowPlaying?
    @Published private(set) var status: Status = .off
    var onUpdate: ((NowPlaying?) -> Void)?

    /// Junta as leituras de uma troca de faixa ou de app (vêm várias em sequência, algumas pela metade).
    private static let settle: TimeInterval = 0.3
    private static let perl = URL(fileURLWithPath: "/usr/bin/perl")
    private static let script = """
    use DynaLoader;
    my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
    my $boot = DynaLoader::dl_find_symbol($lib, "boot_NowPlayingBridge") or die "sem boot_NowPlayingBridge";
    DynaLoader::dl_install_xsub("main::run", $boot);
    run();
    """

    private var wanted = false
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var reader = NowPlayingReader()
    private var failures = 0
    private var restart: DispatchWorkItem?
    private var publish: DispatchWorkItem?

    /// A biblioteca do ajudante, dentro do app (o scripts/build-app.sh gera).
    static var bridgeURL: URL? { Bundle.main.url(forResource: "NowPlayingBridge", withExtension: "dylib") }

    func apply(enabled: Bool) {
        guard enabled != wanted else { return }
        wanted = enabled
        if enabled {
            failures = 0
            start()
        } else {
            stop()
        }
    }

    /// Manda um comando ao app que está tocando; sem o ajudante rodando, não faz nada.
    func send(_ command: NowPlayingCommand) {
        guard let input else { return }
        do {
            try input.write(contentsOf: Data((command.line + "\n").utf8))
        } catch {
            NSLog("DeskWeb: comando de mídia não chegou ao ajudante: \(error.localizedDescription)")
        }
    }

    private func start() {
        guard wanted, process == nil else { return }
        guard let bridge = Self.bridgeURL else {
            status = .unavailable(String(localized: "O ajudante não está dentro do app. Gere o app com scripts/build-app.sh.", bundle: .ui))
            return
        }
        let output = Pipe()
        let commands = Pipe()
        let child = Process()
        child.executableURL = Self.perl
        child.arguments = ["-e", Self.script, bridge.path]
        child.standardOutput = output
        child.standardInput = commands
        child.standardError = FileHandle.nullDevice
        // Ajudante morto: escrever no cano não pode derrubar o app com SIGPIPE.
        _ = fcntl(commands.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil }
            DispatchQueue.main.async { self?.consume(data) }
        }
        child.terminationHandler = { [weak self] ended in
            DispatchQueue.main.async { self?.ended(ended) }
        }
        do {
            try child.run()
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            NSLog("DeskWeb: não deu para abrir o ajudante do Tocando agora: \(error.localizedDescription)")
            status = .unavailable(error.localizedDescription)
            scheduleRestart()
            return
        }
        process = child
        input = commands.fileHandleForWriting
        reader = NowPlayingReader()
        buffer = Data()
        status = .starting
    }

    private func stop() {
        restart?.cancel()
        restart = nil
        publish?.cancel()
        publish = nil
        let child = process
        process = nil
        try? input?.close() // o ajudante sai sozinho quando o stdin fecha
        input = nil
        child?.terminate()
        status = .off
        set(nil)
    }

    private func consume(_ data: Data) {
        guard !data.isEmpty else { return }
        buffer.append(data)
        while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            let line = String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self)
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(line)
        }
    }

    private func handle(_ line: String) {
        switch reader.read(line) {
        case .ready:
            status = .running
        case .state(let state):
            failures = 0
            if status != .running { status = .running }
            schedulePublish(state)
        case .error(let message):
            NSLog("DeskWeb: Tocando agora indisponível: \(message)")
            status = .unavailable(message)
        case .command(let name, let ok):
            if !ok { NSLog("DeskWeb: o app que está tocando não aceitou o comando \(name)") }
        case nil:
            break
        }
    }

    private func schedulePublish(_ state: NowPlaying?) {
        publish?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.set(state) }
        publish = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle, execute: work)
    }

    private func set(_ state: NowPlaying?) {
        guard state != latest else { return }
        latest = state
        onUpdate?(state)
    }

    private func ended(_ child: Process) {
        guard child === process else { return } // um processo antigo, já trocado
        process = nil
        try? input?.close()
        input = nil
        set(nil)
        guard wanted else { return }
        failures += 1
        NSLog("DeskWeb: o ajudante do Tocando agora parou (código \(child.terminationStatus)); tentativa \(failures)")
        status = failures >= 5
            ? .unavailable(String(localized: "O macOS não deixou ler o que está tocando. Tentando de novo a cada minuto.", bundle: .ui))
            : .starting
        scheduleRestart()
    }

    /// 2, 4, 8, 16, 32 s e depois a cada minuto.
    private func scheduleRestart() {
        restart?.cancel()
        let delay = min(60, pow(2, Double(max(failures, 1))))
        let work = DispatchWorkItem { [weak self] in self?.start() }
        restart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}
