import DeskWebCore
import EventKit
import SwiftUI

struct MetricsPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var agenda: AgendaMonitor
    @ObservedObject var nowPlaying: NowPlayingMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Dados do Mac por grupo, usados pelo Painel do Mac, pelos widgets e pelas páginas por URL: na URL (valor do momento do carregamento) e ao vivo em window.deskweb.system, com o evento deskweb:system.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Atualização")
                Card {
                    HStack {
                        Text("Coletar a cada").fontWeight(.medium)
                        Spacer()
                        Picker("Intervalo", selection: $model.metrics.interval) {
                            ForEach(SystemSettings.intervals, id: \.self) { Text("\(Int($0)) s").tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 260)
                    }
                    .padding(14)
                }
                if !model.isEnabled {
                    Label("O DeskWeb está desativado: nada é coletado até ativar.", systemImage: "pause.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionTitle(text: "Grupos")
                    Spacer()
                    Button("Ligar todos") { model.setAllGroups(true) }.controlSize(.small)
                    Button("Desligar todos") { model.setAllGroups(false) }.controlSize(.small)
                }
                Card {
                    ForEach(Array(MetricGroup.allCases.enumerated()), id: \.element) { offset, group in
                        if offset > 0 { Divider() }
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: group.symbol)
                                .font(.system(size: 18))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.title).fontWeight(.semibold)
                                Text(group.summary)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let live = MetricSummary.text(for: group, in: monitor.latest) {
                                    Text(live)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            Spacer()
                            Toggle(group.title, isOn: Binding(
                                get: { model.binding(for: group) },
                                set: { model.setGroup(group, on: $0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }
                        .padding(14)
                    }
                }
            }

            AgendaSection(model: model, agenda: agenda)
            NowPlayingSection(model: model, monitor: nowPlaying)
        }
    }
}

/// Música ou vídeo tocando em qualquer app, com capa, minutagem e controles. Desligado por padrão: é pessoal.
private struct NowPlayingSection: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var monitor: NowPlayingMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Tocando agora")
            Card {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "play.circle")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Tocando agora").fontWeight(.semibold)
                        Text("Música ou vídeo de qualquer app (Música, Spotify, YouTube no navegador…), com capa, minutagem e os controles de tocar, pausar, avançar e ir para um ponto.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        status
                    }
                    Spacer()
                    Toggle(isOn: $model.metrics.nowPlaying) { Text("Tocando agora") }
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                .padding(14)
            }
            Label("Vai para a página padrão em window.deskweb.nowPlaying, com a mesma regra da agenda. O macOS não oferece isso a outros apps: o DeskWeb lê pelo perl do sistema, e uma atualização do macOS pode impedir.", systemImage: "lock")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch monitor.status {
        case .off:
            if model.metrics.nowPlaying {
                Text("Clique em Salvar para começar.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        case .starting:
            Text("Iniciando…")
                .font(.caption)
                .foregroundStyle(.tertiary)
        case .running:
            Text(verbatim: summary)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.tertiary)
        case .unavailable(let message):
            Text(verbatim: message)
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var summary: String {
        guard let playing = monitor.latest, let title = playing.title else {
            return String(localized: "agora: nada tocando", bundle: .ui)
        }
        let who = [playing.artist, playing.app?.name].compactMap { $0 }.joined(separator: " · ")
        let state = playing.playing ? String(localized: "tocando", bundle: .ui) : String(localized: "em pausa", bundle: .ui)
        return String(localized: "agora: \(title) — \(who) (\(state))", bundle: .ui)
    }
}

/// Calendários e Lembretes do Mac para os widgets Agenda e Lembretes. Desligados por padrão: pedem permissão.
private struct AgendaSection: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var agenda: AgendaMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Agenda e lembretes")
            Card {
                row(title: Text("Calendários"), symbol: "calendar",
                    summary: Text("Eventos de hoje até 7 dias à frente, de todas as contas do app Calendário (iCloud, Google, Exchange…)."),
                    isOn: $model.metrics.calendar, access: agenda.calendar.access, type: .event,
                    live: agenda.calendar.access == .granted
                        ? String(localized: "agora: \(agenda.calendar.events.count) eventos nos próximos 7 dias", bundle: .ui) : nil)
                Divider()
                row(title: Text("Lembretes"), symbol: "checklist",
                    summary: Text("Lembretes por fazer de todas as listas do app Lembretes."),
                    isOn: $model.metrics.reminders, access: agenda.reminders.access, type: .reminder,
                    live: agenda.reminders.access == .granted
                        ? String(localized: "agora: \(agenda.reminders.items.count) lembretes por fazer", bundle: .ui) : nil)
            }
            Label("Só a página padrão, onde ficam os widgets, recebe estes dados; páginas por URL, não. Widgets com acesso à internet também os veem: instale só os que você confia.", systemImage: "lock")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(title: Text, symbol: String, summary: Text, isOn: Binding<Bool>,
                     access: AgendaAccess, type: EKEntityType, live: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(Color.accentColor)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                title.fontWeight(.semibold)
                summary
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                status(isOn: isOn.wrappedValue, access: access, type: type, live: live)
            }
            Spacer()
            Toggle(isOn: isOn) { title }
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(14)
    }

    @ViewBuilder
    private func status(isOn: Bool, access: AgendaAccess, type: EKEntityType, live: String?) -> some View {
        if isOn && access == .off {
            Text("Clique em Salvar para pedir a permissão ao macOS.")
                .font(.caption)
                .foregroundStyle(.orange)
        } else if isOn && access == .pending {
            Text("Responda ao pedido de permissão do macOS.")
                .font(.caption)
                .foregroundStyle(.orange)
        } else if access == .denied {
            HStack(spacing: 8) {
                Text("O macOS negou o acesso.")
                    .font(.caption)
                    .foregroundStyle(.red)
                Button("Abrir Ajustes do Sistema") { AgendaMonitor.openPrivacySettings(for: type) }
                    .controlSize(.small)
            }
        } else if let live {
            Text(verbatim: live)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
    }
}

/// Uma linha com os valores atuais de cada grupo, para conferir nos ajustes.
enum MetricSummary {
    private static func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .memory)
    }

    private static func rate(_ value: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .binary) + "/s"
    }

    static func text(for group: MetricGroup, in snapshot: SystemSnapshot?) -> String? {
        guard let snapshot else { return nil }
        switch group {
        case .cpu:
            return snapshot.cpu.map { String(localized: "agora: \(Int($0.usage))% · \($0.count) núcleos · \($0.thermal)", bundle: .ui) }
        case .memory:
            return snapshot.memory.map { String(localized: "agora: \(bytes($0.used)) de \(bytes($0.total)) · pressão \($0.pressure)", bundle: .ui) }
        case .network:
            return snapshot.network.map { String(localized: "agora: ↓ \(rate($0.download)) ↑ \(rate($0.upload)) · \($0.type)", bundle: .ui) + ($0.vpn ? " · VPN" : "") }
        case .disk:
            return snapshot.disk.map { String(localized: "agora: \(bytes($0.free)) livres · leitura \(rate($0.read)) · escrita \(rate($0.write))", bundle: .ui) }
        case .power:
            return snapshot.power.map { p in
                guard p.hasBattery else { return String(localized: "agora: sem bateria", bundle: .ui) }
                return String(localized: "agora: \(p.percent ?? 0)%", bundle: .ui) + (p.charging ? String(localized: " · carregando", bundle: .ui) : "") + (p.pluggedIn ? String(localized: " · na tomada", bundle: .ui) : "")
            }
        case .gpu:
            return snapshot.gpu.map { String(localized: "agora: \($0.usage.map { "\(Int($0))%" } ?? String(localized: "indisponível"))", bundle: .ui) }
        case .system:
            return snapshot.system.map { String(localized: "agora: \($0.chip) · macOS \($0.osVersion) · \($0.appearance)", bundle: .ui) }
        case .activity:
            return snapshot.activity.map { String(localized: "agora: \($0.frontApp ?? "—") · \($0.idle) s sem uso", bundle: .ui) + ($0.volume.map { String(localized: " · volume \($0)%", bundle: .ui) } ?? "") }
        case .docker:
            return snapshot.docker.map { d in
                guard d.available else { return String(localized: "agora: Docker parado ou não encontrado", bundle: .ui) }
                return String(localized: "agora: \(d.running) de \(d.total) containers rodando · \(d.images) imagens · \(bytes(d.memory))", bundle: .ui)
                    + (d.storage.map { String(localized: " · \(bytes($0.total)) em disco", bundle: .ui) } ?? "")
            }
        }
    }
}

// MARK: - Parâmetros
