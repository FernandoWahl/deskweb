import DeskWebCore
import SwiftUI

struct ParamsPane: View {
    let enabledGroups: Set<MetricGroup>

    private let code = """
    window.deskweb
    // { version, interactive,
    //   screen:   { id, name, index },
    //   space:    { index, id, count, fullscreen },
    //   settings: { opacity, clock, seconds, date, context },
    //   system:   { cpu, memory, network, disk, power, gpu, system, activity } }

    addEventListener('deskweb:change', (e) => {
      // troca de mesa, modo interação ou ajuste salvo
    })

    addEventListener('deskweb:system', (e) => {
      // novas métricas a cada intervalo (só os grupos ligados)
      cpu.textContent = e.detail.cpu?.usage + '%'
    })
    """

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Toda página aberta pelo DeskWeb recebe estes dados de duas formas: na URL, com o valor do momento do carregamento, e no JavaScript, ao vivo. Os widgets recebem os mesmos dados nas props system (métricas) e context (tela, mesa, ajustes e clima), atualizados ao vivo. Grupos de monitoramento desligados não são enviados.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "JavaScript, ao vivo")
                Text(code)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
            }

            ForEach(ParamCatalog.sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: section.symbol).foregroundStyle(.secondary)
                        SectionTitle(verbatim: section.title)
                        if let group = section.group, !enabledGroups.contains(group) {
                            Text("desligado")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                    Card {
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 0) {
                            ForEach(Array(section.params.enumerated()), id: \.offset) { offset, param in
                                if offset > 0 { Divider().gridCellUnsizedAxes(.horizontal) }
                                GridRow {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(param.urlName ?? String(localized: "só no JavaScript", bundle: .ui))
                                            .font(.system(.callout, design: .monospaced))
                                            .foregroundStyle(param.urlName == nil ? Color.secondary : Color.accentColor)
                                        Text(param.jsPath)
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .textSelection(.enabled)
                                    Text(param.example)
                                        .font(.system(.callout, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(param.detail).fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, 7)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                    }
                }
            }

            Text("Na URL: objetos aninhados viram _ (deskweb_network_wifi_rssi), listas viram valores separados por vírgula, verdadeiro/falso viram 1/0. Listas de objetos (volumes) só no JavaScript. A query e o #fragmento originais são mantidos.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Sobre
