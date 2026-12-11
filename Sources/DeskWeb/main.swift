import AppKit
import DeskWebCore

// `DeskWeb --dump-metrics`: imprime uma leitura de todos os grupos em JSON e sai.
if CommandLine.arguments.contains("--dump-metrics") {
    _ = NSApplication.shared
    let collector = SystemCollector()
    let all = Set(MetricGroup.allCases)
    _ = collector.collect(all)
    RunLoop.main.run(until: Date().addingTimeInterval(2))
    print(collector.collect(all).json())
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // sem ícone no Dock, mesmo rodando fora do .app
app.run()
