import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Telas › Identificar: número, nome e perfil no meio de cada monitor, por instantes.
final class IdentifyScreens {
    private var panels: [NSPanel] = []
    private var closing: DispatchWorkItem?

    func show(_ screens: [(frame: CGRect, number: Int, title: String, profile: String)]) {
        close()
        for screen in screens {
            let view = NSHostingView(rootView: IdentifyLabel(number: screen.number, title: screen.title, profile: screen.profile))
            let size = view.fittingSize
            let origin = CGPoint(x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2)
            let panel = NSPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.level = .statusBar
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
            panel.contentView = view
            panel.orderFrontRegardless()
            panels.append(panel)
        }
        let work = DispatchWorkItem { [weak self] in self?.close() }
        closing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func close() {
        closing?.cancel()
        panels.forEach { $0.close() }
        panels = []
    }
}

private struct IdentifyLabel: View {
    let number: Int
    let title: String
    let profile: String

    var body: some View {
        VStack(spacing: 6) {
            Text(verbatim: "\(number)").font(.system(size: 96, weight: .bold, design: .rounded))
            Text(verbatim: title).font(.title.weight(.semibold))
            Text(verbatim: profile).font(.title3).foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 48)
        .padding(.vertical, 28)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 28))
    }
}
