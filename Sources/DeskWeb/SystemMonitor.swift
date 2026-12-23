import DeskWebCore
import Foundation

/// Coleta os grupos ligados a cada `interval` segundos e avisa quem estiver ouvindo (na thread principal).
/// A leitura roda numa fila própria: um volume lento atrasa os números, mas não trava a interface.
/// Parado quando o DeskWeb está desativado ou nenhum grupo está ligado.
final class SystemMonitor: ObservableObject {
    @Published private(set) var latest: SystemSnapshot?
    var onUpdate: ((SystemSnapshot?) -> Void)?

    /// Entre as duas primeiras leituras, para CPU e taxas já saírem com valor.
    private static let warmUp: TimeInterval = 0.2

    private let collector = SystemCollector()
    private let queue = DispatchQueue(label: "deskweb.system", qos: .utility)
    private var timer: Timer?
    private var settings = SystemSettings()
    // Só na thread principal:
    /// Muda a cada `apply`: o resultado de uma leitura pedida com os ajustes antigos é descartado.
    private var generation = 0
    private var isReading = false
    private var needsWarmUp = false

    var isRunning: Bool { timer != nil }

    init() {
        // O Docker é lido em segundo plano: a 1ª leitura (e quando ele liga ou desliga) sai na hora, sem esperar o intervalo.
        collector.docker.onChange = { [weak self] in
            guard let self, isRunning, settings.groups.contains(.docker) else { return }
            read()
        }
    }

    func apply(_ settings: SystemSettings, running: Bool) {
        self.settings = settings
        generation += 1
        timer?.invalidate()
        timer = nil
        guard running, !settings.groups.isEmpty else {
            needsWarmUp = false
            latest = nil
            onUpdate?(nil)
            return
        }
        needsWarmUp = true
        read()
        let timer = Timer(timeInterval: settings.interval, repeats: true) { [weak self] _ in self?.read() }
        timer.tolerance = settings.interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Uma leitura por vez: se a anterior ainda não terminou, esta é pulada.
    private func read() {
        guard !isReading else { return }
        isReading = true
        let warmUp = needsWarmUp, current = generation, groups = settings.groups
        needsWarmUp = false
        let main = collector.readMain(groups)
        queue.async { [weak self, collector] in
            if warmUp {
                _ = collector.collect(groups, main: main)
                Thread.sleep(forTimeInterval: Self.warmUp)
            }
            let snapshot = collector.collect(groups, main: main)
            DispatchQueue.main.async { self?.finish(snapshot, generation: current) }
        }
    }

    private func finish(_ snapshot: SystemSnapshot, generation: Int) {
        isReading = false
        guard isRunning else { return }
        if generation == self.generation {
            latest = snapshot
            onUpdate?(snapshot)
        } else {
            read() // os ajustes mudaram durante a leitura
        }
    }
}
