import DeskWebCore
import SwiftUI

/// Ajustes › Tela de bloqueio: foto parada do papel de parede como papel de parede do macOS.
struct LockScreenPane: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var lockScreen: LockScreenController

    private var settings: Binding<LockScreenSettings> { $model.page.lockScreen }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("A tela de bloqueio e a de login são do macOS: o app não desenha nelas. Ligado, o DeskWeb tira de tempos em tempos uma foto do papel de parede, sem relógio, data, faixa de informações nem widgets, e a põe como papel de parede do macOS. Na mesa nada muda: o DeskWeb continua por cima.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Agora")
                Card { status }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Foto")
                Card {
                    row("Usar o DeskWeb na tela de bloqueio", "Ao desligar, volta o papel de parede que o macOS tinha antes.") {
                        Toggle("Usar o DeskWeb na tela de bloqueio", isOn: settings.enabled).toggleStyle(.switch)
                    }
                    Divider()
                    row("Atualizar a cada", "Só com o Mac em uso: com a tela bloqueada ou apagada, no Modo de Pouca Energia ou com pouca bateria, espera.") {
                        Picker("Atualizar a cada", selection: settings.interval) {
                            ForEach(LockScreenInterval.allCases) { interval in
                                Text("\(interval.rawValue) min").tag(interval)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .disabled(!model.page.lockScreen.enabled)
                    Divider()
                    row("Atualizar ao bloquear", "Refaz a foto quando a proteção de tela começa, a tela apaga ou o Mac bloqueia.") {
                        Toggle("Atualizar ao bloquear", isOn: settings.refreshOnLock).toggleStyle(.switch)
                    }
                    .disabled(!model.page.lockScreen.enabled)
                }
                Text("Só papéis de parede marcados com Tela de bloqueio na Galeria servem (os Céus). Relógio e Painel do Mac mudam a todo instante e não servem: com eles, a tela de bloqueio fica com a última foto. No login logo depois de ligar o Mac com FileVault, o macOS usa uma cópia própria do papel de parede, que ele atualiza no tempo dele.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Agora

    private var active: LibraryWallpaper? {
        guard let id = model.page.wallpaperId else { return nil }
        return model.installedWallpapers.first { $0.id == id }
    }

    private var compatible: Bool { active?.compiled?.manifest.lockScreen != nil }

    private var status: some View {
        let on = model.page.lockScreen.enabled
        return HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(!on ? Color.secondary : compatible ? Color.green : Color.orange)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: headline).fontWeight(.semibold)
                Text(verbatim: detail)
                    .font(.caption)
                    .foregroundStyle(lockScreen.lastError == nil ? Color.secondary : Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if on && compatible {
                Button("Atualizar agora") { lockScreen.refreshNow() }
                    .disabled(!lockScreen.settings.enabled) // ligado, mas ainda não salvo
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var headline: String {
        let name = active?.title ?? String(localized: "Nenhum papel de parede", bundle: .ui)
        guard model.page.lockScreen.enabled else { return String(localized: "Desligado", bundle: .ui) }
        return compatible
            ? String(localized: "\(name) serve para a tela de bloqueio", bundle: .ui)
            : String(localized: "\(name) não serve para a tela de bloqueio", bundle: .ui)
    }

    private var detail: String {
        if let error = lockScreen.lastError { return error }
        guard model.page.lockScreen.enabled else {
            return String(localized: "A tela de bloqueio mostra o papel de parede do macOS.", bundle: .ui)
        }
        guard compatible else {
            return String(localized: "A tela de bloqueio fica com a última foto (ou com o papel de parede do macOS).", bundle: .ui)
        }
        guard let date = lockScreen.lastUpdate else {
            return lockScreen.settings.enabled
                ? String(localized: "A primeira foto sai em instantes.", bundle: .ui)
                : String(localized: "Salve para tirar a primeira foto.", bundle: .ui)
        }
        let time = date.formatted(date: .omitted, time: .shortened)
        return String(localized: "Última foto às \(time).", bundle: .ui)
    }

    // MARK: - Peças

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
