import AppKit
import DeskWebCore

// `DeskWeb --dump-metrics`: imprime uma leitura de todos os grupos em JSON e sai.
if CommandLine.arguments.contains("--dump-metrics") {
    _ = NSApplication.shared
    let collector = SystemCollector()
    let all = Set(MetricGroup.allCases)
    _ = collector.collect(all, main: collector.readMain(all))
    RunLoop.main.run(until: Date().addingTimeInterval(2))
    print(collector.collect(all, main: collector.readMain(all)).json())
    exit(0)
}

#if DEBUG
if let index = CommandLine.arguments.firstIndex(of: "--snapshot-accounts") {
    OptionsSnapshot.accounts(Array(CommandLine.arguments[(index + 1)...]))
}
if let index = CommandLine.arguments.firstIndex(of: "--snapshot-options") {
    OptionsSnapshot.run(Array(CommandLine.arguments[(index + 1)...]))
}
#endif

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // sem ícone no Dock, mesmo rodando fora do .app
app.run()
