import DeskWebCore
import SwiftUI

/// Ajustes › Energia: quando pausar as páginas e quanto movimento elas têm.
struct EnergyPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var energy: EnergyController

    private var settings: Binding<EnergySettings> { $model.page.energy }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Pausar a página poupa bateria e deixa o Mac mais fresco. Pausada, a tela continua mostrando a última imagem da página e volta a animar sozinha quando a condição passa. Cada regra pode ser desligada.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Agora")
                Card { status }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Pausar quando")
                Card {
                    row("A mesa estiver coberta", "App em tela cheia ou janelas escondendo toda a tela. Vale por tela: a outra segue animando.") {
                        Toggle("A mesa estiver coberta", isOn: settings.pauseWhenCovered).toggleStyle(.switch)
                    }
                    Divider()
                    row("O Mac estiver na bateria", "Só em Macs com bateria. Na tomada, nunca pausa por isso.") {
                        Picker("O Mac estiver na bateria", selection: settings.battery) {
                            Text("Nunca").tag(BatteryPause.never)
                            Text("Abaixo de \(EnergySettings.lowBattery)%").tag(BatteryPause.low)
                            Text("Sempre").tag(BatteryPause.always)
                        }
                        .pickerStyle(.segmented)
                    }
                    Divider()
                    row("O Modo de Pouca Energia estiver ligado", "Quando o macOS está economizando energia.") {
                        Toggle("O Modo de Pouca Energia estiver ligado", isOn: settings.pauseOnLowPower).toggleStyle(.switch)
                    }
                    Divider()
                    row("O Mac esquentar", "Quando o macOS reduz o desempenho por temperatura.") {
                        Toggle("O Mac esquentar", isOn: settings.pauseWhenHot).toggleStyle(.switch)
                    }
                }
                Text("Sempre pausa, sem ajuste: tela bloqueada, protetor de tela e monitor desligado. No modo interação, nunca pausa.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Movimento")
                Card {
                    row("Movimento das páginas", "Reduzido tira chuva, neve, estrelas piscando, ondas e bichos; o céu, o relógio e os widgets continuam.") {
                        motionPicker("Movimento das páginas", selection: settings.motion, full: "Completo")
                    }
                    Divider()
                    row("Na bateria", "Vale só fora da tomada.") {
                        motionPicker("Na bateria", selection: settings.batteryMotion, full: "Igual")
                    }
                    .disabled(model.page.energy.motion == .reduced)
                }
                Text("O \"Reduzir movimento\" de Acessibilidade do macOS também vale, sem depender deste ajuste. Páginas por URL recebem deskweb.reducedMotion para seguir o mesmo pedido.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Agora

    private var status: some View {
        let reason = energy.reason
        let coveredOnly = reason == nil && model.page.energy.pauseWhenCovered && !energy.covered.isEmpty
        return HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(reason == nil ? Color.green : Color.orange)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: reason?.title ?? String(localized: "Animando", bundle: .ui)).fontWeight(.semibold)
                Text(verbatim: reason?.detail ?? (coveredOnly ? coveredText : String(localized: "Nenhuma regra ativa agora", bundle: .ui)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(chips, id: \.self) { chip in
                    Text(verbatim: chip)
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }
            }
            if reason == nil {
                Button("Pausar agora") { energy.pauseNow() }
            } else if reason != .away {
                Button("Retomar agora") { energy.resumeNow() }.buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var coveredText: String {
        String(localized: "Mesa coberta em \(energy.covered.count) tela(s): só ela está pausada", bundle: .ui)
    }

    private var chips: [String] {
        let now = energy.conditions
        var list: [String] = []
        if now.hasBattery {
            let percent = now.percent.map { " · \($0)%" } ?? ""
            list.append((now.onBattery ? String(localized: "Bateria", bundle: .ui) : String(localized: "Tomada", bundle: .ui)) + percent)
        }
        if now.lowPowerMode { list.append(String(localized: "Pouca Energia", bundle: .ui)) }
        list.append(now.thermal.isHot ? String(localized: "Mac quente", bundle: .ui) : String(localized: "Temperatura normal", bundle: .ui))
        return list
    }

    // MARK: - Peças

    private func motionPicker(_ title: LocalizedStringKey, selection: Binding<MotionMode>, full: LocalizedStringKey) -> some View {
        Picker(title, selection: selection) {
            Text(full).tag(MotionMode.full)
            Text("Reduzido").tag(MotionMode.reduced)
        }
        .pickerStyle(.segmented)
    }

    private func row<Control: View>(_ title: LocalizedStringKey, _ subtitle: LocalizedStringKey?, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            control().labelsHidden().fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
