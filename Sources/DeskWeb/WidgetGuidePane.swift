import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Guia de widgets: como escrever um `.widget.vue` (formato, configuração, props, estilo, erros).
struct WidgetGuidePane: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Um widget é um componente Vue 3 num arquivo só, com a extensão .widget.vue. O arquivo traz a configuração (nome, tamanho em quadros, opções), o JavaScript, o HTML e o CSS. O DeskWeb compila o arquivo e mostra o widget na camada por cima da página padrão.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button { model.pane = .widgets } label: { Label("Ir para Widgets", systemImage: "square.grid.2x2") }
                    Button { model.openFolder() } label: { Label("Abrir pasta dos widgets", systemImage: "folder") }
                }
            }

            GuideSection(title: "Começo rápido") {
                Steps([
                    "Em Galeria de widgets, clique em Novo widget…, escolha um modelo (Em branco é o mais simples) e dê um nome.",
                    "O arquivo abre no seu editor. Ele fica na pasta dos widgets: \(abbreviated(model.widgetFolder.path)).",
                    "Edite e salve. O DeskWeb recompila sozinho: o widget nas telas muda na hora, e um erro aparece na Biblioteca com a linha.",
                    "Em Widgets, numa tela, use Adicionar widget. Depois Editar posições para arrastar e mudar o tamanho na própria tela.",
                    "Se o widget tiver opções, o botão Opções… aparece ao lado dele, em cada tela.",
                ])
            }

            GuideSection(title: "O arquivo") {
                Text("Quatro blocos. Só o <widget> é obrigatório, junto com um <template> ou um <script>.")
                    .guideText()
                CodeBlock(Self.example)
            }

            GuideSection(title: "Bloco <widget>") {
                Text("JSON com a configuração. O app lê este bloco para listar o widget, validar o arquivo e montar as Opções.")
                    .guideText()
                FieldTable(rows: [
                    ("name", "Obrigatório. Nome na Biblioteca e no menu Adicionar widget (até 40 caracteres)."),
                    ("description", "Uma linha sobre o widget."),
                    ("icon", "Nome de um SF Symbol, como \"calendar\" ou \"cloud.sun\". Padrão: \"square.dashed\"."),
                    ("size.default", "[colunas, linhas] ao adicionar. Padrão [2, 2]."),
                    ("size.min / size.max", "Menor e maior tamanho ao redimensionar, de 1 a 12. Padrão [1, 1] e [12, 12]."),
                    ("options", "Objeto { \"chave\": { \"type\": ... } }: os campos de Opções… (abaixo)."),
                    ("network", "true se o widget acessa a internet. Ao importar, o app avisa. Padrão false."),
                    ("platform", "\"mac\" ou \"windows\" se o widget só funciona em um dos sistemas. Padrão \"all\": os dois."),
                    ("author", "Quem fez o widget (opcional). Aparece na Biblioteca e em Opções…."),
                    ("github", "Usuário do GitHub de quem fez, como \"FernandoWahl\" (opcional). Vira um link para o perfil."),
                ])
            }

            GuideSection(title: "Opções") {
                Text("Cada opção vira um campo em Opções…, por tela. O valor escolhido chega em props.options.chave; sem escolha, vale o default. As chaves usam letras, números e _.")
                    .guideText()
                FieldTable(rows: [
                    ("text", "Campo de texto. Extras: placeholder, secret (mascarado), multiline (várias linhas), format \"time\" (hora HH:MM), required (obrigatório), account (\"github\", \"gitlab\", \"kanbanize\", \"ntfy\", \"opengym\" ou \"opennutrition\": escolhe uma conta de Ajustes › Contas, usada com deskweb.fetch). Padrão \"\"."),
                    ("number", "Número com setas. Extras: min, max, step, unit (unidade ao lado). Padrão: min ou 0."),
                    ("toggle", "Liga/desliga (true ou false). Padrão false."),
                    ("choice", "Menu. Extras: choices, lista de textos ou { \"value\", \"label\" }. Padrão: o primeiro."),
                    ("date", "Data, como texto \"AAAA-MM-DD\". Padrão \"\"."),
                    ("color", "Cor, como texto \"#rrggbb\". Padrão \"#ffffff\"."),
                ])
                Text("Em qualquer opção: group (seção da tela de Opções) e help (frase embaixo do campo). Choice com até 4 escolhas curtas vira botões lado a lado.")
                    .guideText()
                CodeBlock(Self.optionsExample)
            }

            GuideSection(title: "Props: o que o widget recebe") {
                Text("Declare com defineProps(['size', 'options', 'system', 'context', 'format']). Tudo é reativo: o widget se atualiza sozinho a cada coleta do Monitoramento, ao mudar de tamanho e ao salvar as Opções.")
                    .guideText()
                FieldTable(rows: [
                    ("size", "{ cols, rows, width, height }: tamanho em quadros e em px. Use para mostrar mais coisas quando o widget for maior."),
                    ("options", "As opções desta instância, já com os padrões."),
                    ("system", "Dados do Mac, os mesmos de Parâmetros (abaixo). Grupos desligados em Monitoramento não vêm: confira antes de usar."),
                    ("context", "Tela, mesa, ajustes da página e clima (abaixo). Pode ser null por um instante, ao carregar."),
                    ("format", "Idioma e formatos escolhidos em Idioma e formatos: format.time(data), format.date(data), format.temperature(°C) (já converte para °F), format.wind(km/h), format.number(n) e os campos locale, language, hourCycle, temperatureUnit, dateStyle, firstWeekday."),
                ])
            }

            GuideSection(title: "props.system (Monitoramento)") {
                Text("Os mesmos dados dos parâmetros deskweb_<grupo>_<campo>. Por exemplo, deskweb_cpu_usage é system.cpu.usage. Bytes são bytes e taxas são bytes por segundo.")
                    .guideText()
                FieldTable(rows: [
                    ("cpu", "usage, user, system (% de 0 a 100), cores (% por núcleo), load [1, 5, 15 min], count, thermal"),
                    ("memory", "total, used, app, wired, compressed, free, swapTotal, swapUsed (bytes), pressure (normal | warning | critical)"),
                    ("network", "online, type (wifi | ethernet | ...), download, upload (bytes/s), totalDownload, totalUpload, localIP, vpn, wifi { rssi, noise, txRate }"),
                    ("disk", "total, free, used (bytes), read, write (bytes/s), volumes [{ name, path, total, free }]"),
                    ("power", "hasBattery, percent, charging, pluggedIn, timeRemaining (min), lowPowerMode"),
                    ("gpu", "usage (%)"),
                    ("system", "hostname, osVersion, model, chip, uptime (s), bootTime, appearance (dark | light)"),
                    ("activity", "frontApp, frontAppId, idle (s sem teclado e mouse), volume (0–100), muted"),
                    ("docker", "available, version, engine, total, running, paused, stopped, unhealthy, images, volumes, cpus, memoryTotal, cpu (% somado; 100 = um núcleo), memory (bytes), storage { images, containers, volumes, buildCache, total, reclaimable }, containers [{ id, name, image, state, status, health, project, ports, cpu, memory, … }]"),
                ])
                CodeBlock(Self.systemExample)
            }

            GuideSection(title: "props.context") {
                FieldTable(rows: [
                    ("screen", "{ id, name, index }: a tela (index 1 = principal)."),
                    ("space", "{ index, count, fullscreen }: a mesa do Mission Control."),
                    ("interactive", "true no modo interação."),
                    ("settings", "Ajustes da página padrão: template, city, latitude, longitude, opacity..."),
                    ("weather", "{ temperature, apparent, code, windSpeed, isDay, ... } com o Clima ao vivo ligado no Céu ao vivo; senão null."),
                    ("calendar", "{ access, events: [{ id, title, start, end, allDay, calendar, color, location }] }: eventos de hoje até 7 dias, com Calendários ligado em Monitoramento. access: off, pending, denied ou granted."),
                    ("reminders", "{ access, items: [{ id, title, due, dueTime, priority, list, color }] }: lembretes por fazer, com Lembretes ligado em Monitoramento."),
                ])
            }

            GuideSection(title: "Estilo") {
                Bullets([
                    "O CSS do <style> fica dentro do widget (Shadow DOM): não vaza para a página nem para outros widgets, e o da página não entra. scoped não é necessário.",
                    "A classe .card já vem pronta: fundo de vidro escuro, borda, cantos de 18 px, padding e o tamanho todo do quadro.",
                    "O widget ocupa o quadro inteiro. Para o texto acompanhar o tamanho, use cqw e cqh (porcentagem da largura e da altura do .card), como font-size: min(40cqh, 24cqw).",
                    "A fonte padrão é Inter, com texto claro. O papel de parede fica atrás: prefira fundos translúcidos.",
                ])
            }

            GuideSection(title: "Regras") {
                Bullets([
                    "Só JavaScript: lang=\"ts\", outras linguagens (scss, pug) e src=\"...\" são recusados.",
                    "Só imports de 'vue' (ref, computed, watch, onMounted...). Não há npm nem outros arquivos: o widget é um arquivo só.",
                    "No dia a dia o widget não recebe cliques (fica no nível do papel de parede). Botões só funcionam no modo interação.",
                    "Timers (setInterval) devem ser limpos em onUnmounted, porque o widget é desmontado ao editar o arquivo ou sair da tela.",
                    "O widget roda na página do DeskWeb. Importe só arquivos de quem você confia, principalmente os que usam a internet.",
                ])
            }

            GuideSection(title: "Erros comuns") {
                FieldTable(rows: [
                    ("Falta o bloco <widget>", "Acrescente o bloco com ao menos { \"name\": \"...\" }."),
                    ("não é um JSON válido", "Vírgula sobrando ou faltando, aspas simples, ou comentário dentro do JSON."),
                    ("Só dá para importar de 'vue'", "Tire o import do pacote externo; copie a função para dentro do <script>."),
                    ("Erro no <template>", "Tag não fechada ou {{ }} incompleto, na linha indicada."),
                    ("Arquivo não encontrado", "O arquivo foi apagado ou renomeado. O id do widget é o nome do arquivo: renomear o tira das telas."),
                    ("Ligue esse grupo...", "O dado vem de um grupo desligado em Monitoramento."),
                ])
            }
        }
    }

    private func abbreviated(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    // MARK: Exemplos

    static let example = """
    <widget>
    {
      "name": "Contador de dias",
      "description": "Quantos dias faltam para uma data",
      "icon": "calendar",
      "size": { "default": [2, 1], "min": [2, 1], "max": [4, 2] },
      "options": {
        "titulo": { "type": "text", "label": "Título", "default": "Férias" },
        "data": { "type": "date", "label": "Data", "default": "2027-01-15" }
      },
      "network": false
    }
    </widget>

    <script setup>
    import { computed } from 'vue'

    const props = defineProps(['size', 'options', 'system', 'context'])
    const dias = computed(() =>
      Math.ceil((new Date(props.options.data) - Date.now()) / 864e5))
    </script>

    <template>
      <div class="card">
        <b>{{ dias }}</b> dias
        <span v-if="size.rows > 1">para {{ options.titulo }}</span>
      </div>
    </template>

    <style>
    .card { display: flex; align-items: center; gap: 8px; }
    b { font-size: min(52cqh, 30cqw); font-weight: 200; }
    </style>
    """

    static let optionsExample = """
    "options": {
      "cidade": { "type": "text", "label": "Cidade", "placeholder": "Lisboa" },
      "limite": { "type": "number", "label": "Alerta acima de (%)", "default": 85, "min": 0, "max": 100, "step": 5 },
      "segundos": { "type": "toggle", "label": "Mostrar segundos", "default": true },
      "estilo": { "type": "choice", "label": "Estilo", "choices": [
        { "value": "claro", "label": "Claro" }, { "value": "escuro", "label": "Escuro" } ] },
      "inicio": { "type": "date", "label": "Desde", "default": "2026-01-01" },
      "cor": { "type": "color", "label": "Cor", "default": "#0a84ff" }
    }
    """

    static let systemExample = """
    const cpu = computed(() => props.system?.cpu)   // undefined se a CPU estiver desligada
    const memoria = computed(() => {
      const m = props.system?.memory
      return m ? Math.round(m.used / m.total * 100) : null
    })
    const download = computed(() => (props.system?.network?.download ?? 0) / 1e6) // MB/s
    """
}

// MARK: - Peças

private struct GuideSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: title)
            VStack(alignment: .leading, spacing: 10) { content }
        }
    }
}

private extension Text {
    func guideText() -> some View {
        font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Tabela de duas colunas: chave em fonte de código, descrição ao lado.
private struct FieldTable: View {
    let rows: [(String, LocalizedStringKey)]

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider() }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.0)
                            .font(.system(.callout, design: .monospaced).weight(.medium))
                            .frame(width: 170, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(row.1)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                }
            }
        }
    }
}

private struct Steps: View {
    let items: [LocalizedStringKey]
    init(_ items: [LocalizedStringKey]) { self.items = items }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1)")
                        .font(.caption.weight(.bold))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.accentColor.opacity(0.18)))
                    Text(item).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct Bullets: View {
    let items: [LocalizedStringKey]
    init(_ items: [LocalizedStringKey]) { self.items = items }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").foregroundStyle(.secondary)
                    Text(item).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Código com fundo, selecionável e com botão Copiar.
private struct CodeBlock: View {
    let code: String
    @State private var copied = false
    init(_ code: String) { self.code = code }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScrollView(.horizontal) {
                Text(code)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize()
                    .padding(12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            Button(copied ? "Copiado" : "Copiar") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
            .controlSize(.small)
            .padding(8)
        }
    }
}
