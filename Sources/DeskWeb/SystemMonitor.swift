import DeskWebCore
import Foundation

/// Coleta os grupos ligados a cada `interval` segundos e avisa quem estiver ouvindo.
/// Parado quando o DeskWeb está desativado ou nenhum grupo está ligado.
final class SystemMonitor: ObservableObject {
    @Published private(set) var latest: SystemSnapshot?
    var onUpdate: ((SystemSnapshot?) -> Void)?

    private let collector = SystemCollector()
    private var timer: Timer?
    private var settings = SystemSettings()

    var isRunning: Bool { timer != nil }

    func apply(_ settings: SystemSettings, running: Bool) {
        self.settings = settings
        timer?.invalidate()
        timer = nil
        guard running, !settings.groups.isEmpty else {
            latest = nil
            onUpdate?(nil)
            return
        }
        // Duas leituras curtas para que CPU e taxas já tenham valor quando as páginas carregarem.
        _ = collector.collect(settings.groups)
        Thread.sleep(forTimeInterval: 0.2)
        latest = collector.collect(settings.groups)
        onUpdate?(latest)
        let timer = Timer(timeInterval: settings.interval, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = settings.interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let snapshot = collector.collect(settings.groups)
        latest = snapshot
        onUpdate?(snapshot)
    }
}
