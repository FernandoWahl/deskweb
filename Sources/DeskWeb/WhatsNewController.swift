import AppKit
import DeskWebCore
import SwiftUI

/// "O que há de novo": ao abrir uma versão nova, mostra as notas do release dela (do GitHub). Também abre
/// pelo menu da barra a qualquer momento.
final class WhatsNewController {
    private let defaults: UserDefaults
    private let session: URLSession
    private var window: NSWindow?

    private enum Keys {
        static let lastSeen = "whatsNew.lastSeenVersion"
    }

    init(defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.defaults = defaults
        self.session = session
    }

    /// Ao abrir o app: mostra uma vez depois de atualizar. Na primeira instalação só guarda a versão.
    func showIfUpdated() {
        let current = AppInfo.version
        let lastSeen = defaults.string(forKey: Keys.lastSeen)
        guard WhatsNewPolicy.shouldShow(lastSeen: lastSeen, current: current) else {
            if lastSeen == nil, AppVersion(current) != nil { defaults.set(current, forKey: Keys.lastSeen) }
            return
        }
        fetch(version: current) { [weak self] release in
            guard let self else { return }
            // Sem release dessa versão (ou sem rede), não insiste a cada abertura: dá para abrir pelo menu.
            self.defaults.set(current, forKey: Keys.lastSeen)
            if let release { self.present(release, version: current) }
        }
    }

    /// Menu da barra: notas da versão que está rodando (ou a página dos releases, sem elas).
    func show() {
        let current = AppInfo.version
        fetch(version: current) { [weak self] release in
            if let release {
                self?.present(release, version: current)
            } else {
                NSWorkspace.shared.open(UpdateChecker.releasesPage)
            }
        }
    }

    private func fetch(version: String, completion: @escaping (GitHubRelease?) -> Void) {
        guard AppVersion(version) != nil, let url = ReleaseNotes.url(repository: UpdateChecker.repository, version: version) else {
            completion(nil)
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DeskWeb/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { data, response, error in
            var release: GitHubRelease?
            if let error {
                NSLog("DeskWeb: notas da versão \(version) indisponíveis: \(error.localizedDescription)")
            } else if (response as? HTTPURLResponse)?.statusCode == 200, let data {
                release = try? GitHubRelease.decode(data)
            }
            DispatchQueue.main.async { completion(release) }
        }.resume()
    }

    private func present(_ release: GitHubRelease, version: String) {
        let view = WhatsNewView(version: version, blocks: ReleaseNotes.parse(release.body ?? ""), link: release.htmlURL) { [weak self] in
            self?.window?.close()
        }
        let host = NSHostingController(rootView: view)
        let window = self.window ?? NSWindow(contentViewController: host)
        window.contentViewController = host
        window.title = String(localized: "O que há de novo", bundle: .ui)
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 460, height: 420))
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

private struct WhatsNewView: View {
    let version: String
    let blocks: [ReleaseNoteBlock]
    let link: URL
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 26))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("DeskWeb \(version)").font(.title2.weight(.semibold))
                    Text("O que há de novo nesta versão").foregroundStyle(.secondary)
                }
            }
            .padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if blocks.isEmpty {
                        Text("Ajustes internos.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        row(block)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            Divider()
            HStack {
                Link(String(localized: "Ver no GitHub", bundle: .ui), destination: link)
                Spacer()
                Button(String(localized: "Fechar", bundle: .ui), action: close)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 460, height: 420)
    }

    @ViewBuilder
    private func row(_ block: ReleaseNoteBlock) -> some View {
        switch block {
        case .heading(let text):
            Text(text).font(.headline).padding(.top, 6)
        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•").foregroundStyle(.secondary)
                Text(Self.inline(text))
            }
        case .paragraph(let text):
            Text(Self.inline(text)).font(.callout).foregroundStyle(.secondary)
        }
    }

    /// Negrito e links do Markdown dentro da linha.
    private static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}
