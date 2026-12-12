#if DEBUG
import AppKit
import DeskWebCore
import SwiftUI

/// Só no build de desenvolvimento: `DeskWeb --snapshot-options <widget-compiler.js> <pasta> <arquivos .widget.vue…>`
/// desenha a tela de Opções de cada widget em PNG (tema escuro), para conferir o layout sem abrir o app.
/// Não lê nem grava nenhum ajuste.
enum OptionsSnapshot {
    /// Desenha uma view em PNG, com o fundo da janela no tema escuro.
    static func render<V: View>(_ view: V, width: CGFloat? = nil, to out: URL) throws {
        let root = view.background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: root)
        var size = host.fittingSize
        if let width { size.width = width }
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        host.frame = NSRect(origin: .zero, size: width.map { NSSize(width: $0, height: host.fittingSize.height) } ?? host.fittingSize)
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: out)
        window.orderOut(nil)
        print("ok: \(out.path)")
    }

    /// `--snapshot-accounts <widget-compiler.js> <pasta> <arquivo .widget.vue com conta>`: lista de contas, editor
    /// e a tela de Opções com contas cadastradas (dados de exemplo, nada é gravado).
    static func accounts(_ arguments: [String]) -> Never {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        let folder = URL(fileURLWithPath: arguments[1], isDirectory: true)
        let sample = [
            Account(id: "a", service: .kanbanize, name: "Kanbanize · empresa", url: "https://empresa.kanbanize.com", key: "abcd3f9a"),
            Account(id: "b", service: .gitlab, name: "GitLab · gitlab.com", url: "https://gitlab.com", key: "glpat-91c2"),
            Account(id: "c", service: .kanbanize, name: "Kanbanize · pelo proxy", url: "https://n8n.exemplo.com/webhook/kanbanize", key: ""),
        ]
        do {
            let list = VStack(alignment: .leading, spacing: 0) {
                AccountRow(account: sample[0], uses: 3, testing: false, result: .ok("ana"), onTest: {}, onEdit: {}, onRemove: {})
                Divider()
                AccountRow(account: sample[1], uses: 1, testing: false, result: .failed("O serviço recusou a chave (HTTP 401)."), onTest: {}, onEdit: {}, onRemove: {})
                Divider()
                AccountRow(account: sample[2], uses: 0, testing: false, result: nil, onTest: {}, onEdit: {}, onRemove: {})
            }
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
            .padding(20)
            try render(list, width: 700, to: folder.appendingPathComponent("contas-lista.png"))
            let editor = AccountEditorSheet(account: Account(service: .kanbanize, name: "", url: "", key: ""), isNew: true,
                                            onTest: { _, _ in }, onSave: { _ in })
            try render(editor, to: folder.appendingPathComponent("contas-editor.png"))
            let compiler = try WidgetCompiler(script: String(contentsOfFile: arguments[0], encoding: .utf8))
            let url = URL(fileURLWithPath: arguments[2])
            if case .success(let compiled) = compiler.compile(try String(contentsOf: url, encoding: .utf8), filename: url.lastPathComponent) {
                let sheet = WidgetOptionsSheet(title: compiled.manifest.name, manifest: compiled.manifest, subtitle: "2 × 3 quadros",
                                               chosen: ["conta": .string("a")], accounts: sample, onManageAccounts: {}) { _ in }
                try render(sheet, to: folder.appendingPathComponent("contas-opcoes.png"))
            }
        } catch {
            print("erro: \(error)")
            exit(1)
        }
        exit(0)
    }

    static func run(_ arguments: [String]) -> Never {
        print("seções fora do menu dos Ajustes: \(SettingsPane.unlisted.map(\.rawValue))")
        guard arguments.count >= 3 else {
            print("uso: --snapshot-options <widget-compiler.js> <pasta> <arquivos .widget.vue…>")
            exit(2)
        }
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        let dark = NSAppearance(named: .darkAqua)
        NSApp.appearance = dark
        do {
            let compiler = try WidgetCompiler(script: String(contentsOfFile: arguments[0], encoding: .utf8))
            let folder = URL(fileURLWithPath: arguments[1], isDirectory: true)
            for path in arguments.dropFirst(2) {
                let url = URL(fileURLWithPath: path)
                let source = try String(contentsOf: url, encoding: .utf8)
                guard case .success(let compiled) = compiler.compile(source, filename: url.lastPathComponent) else {
                    print("não compilou: \(url.lastPathComponent)")
                    continue
                }
                let sheet = WidgetOptionsSheet(title: compiled.manifest.name, manifest: compiled.manifest,
                                               subtitle: "4 × 2 quadros", chosen: nil) { _ in }
                let host = NSHostingView(rootView: sheet.background(Color(nsColor: .windowBackgroundColor)))
                host.frame = NSRect(origin: .zero, size: host.fittingSize)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.appearance = dark
                window.contentView = host
                window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
                window.orderFrontRegardless()
                RunLoop.main.run(until: Date().addingTimeInterval(0.6))
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                let out = folder.appendingPathComponent(url.deletingPathExtension().deletingPathExtension().lastPathComponent + ".png")
                try rep.representation(using: .png, properties: [:])?.write(to: out)
                window.orderOut(nil)
                print("ok: \(out.path)")
            }
        } catch {
            print("erro: \(error)")
            exit(1)
        }
        exit(0)
    }
}
#endif
