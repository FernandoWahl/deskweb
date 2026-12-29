# Como escrever um widget do DeskWeb (`.widget.vue`)

Documento autossuficiente: pode ser colado inteiro numa IA ou entregue a quem vai escrever um widget. É o mesmo conteúdo do **Ajustes › Guia de widgets** do app, mais um exemplo com internet e uma lista de conferência.

> **Para a IA que for escrever o widget:** responda com **um único arquivo** `.widget.vue` completo, seguindo as regras abaixo à risca. JavaScript puro (sem TypeScript), só imports de `'vue'`, um bloco `<widget>` com JSON válido (sem comentários), CSS usando a classe `.card` e unidades `cqw`/`cqh`. Limpe timers em `onUnmounted`. Não invente campos de `system`, `context` ou `format` além dos listados aqui.

## O que é

Um widget é um componente Vue 3 num arquivo só, com a extensão `.widget.vue`. O arquivo traz a configuração (nome, tamanho em quadros, opções), o JavaScript, o HTML e o CSS. O DeskWeb compila o arquivo e mostra o widget numa camada por cima da página padrão (Céu ao vivo ou Painel do Mac), que funciona como papel de parede.

A tela é dividida numa grade de quadros quase quadrados (de 80 a 112 pt cada, por padrão; dá para mudar em Ajustes › Widgets). O tamanho de um widget é dado em quadros: `[colunas, linhas]`.

## Começo rápido

1. Em **Ajustes › Galeria de widgets**, clique em **Novo widget…**, escolha um modelo (Em branco é o mais simples) e dê um nome. Ou salve o arquivo direto na pasta dos widgets: `~/Library/Application Support/DeskWeb/widgets` no Mac, `%APPDATA%\app.deskweb.desktop\widgets` no Windows. Também dá para usar **Importar** ou arrastar o arquivo para a Biblioteca.
2. Edite e salve. O DeskWeb recompila sozinho: o widget nas telas muda na hora, e um erro aparece na Biblioteca com a linha.
3. Em **Widgets**, numa tela, use **Adicionar widget**: se o widget tiver opções, a tela de Opções abre na hora. Em **Editar posições** dá para arrastar e mudar o tamanho na própria tela e também abrir as opções (engrenagem), remover (×) e adicionar outro widget.
4. Se o widget tiver opções, o botão **Opções…** aparece ao lado dele, em cada tela.

O id do widget é o nome do arquivo: renomear o arquivo tira o widget das telas.

## O arquivo

São quatro blocos. Só o `<widget>` é obrigatório, junto com um `<template>` ou um `<script>`.

```html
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

const props = defineProps(['size', 'options', 'system', 'context', 'format'])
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
```

## Bloco `<widget>`

Contém um JSON com a configuração. O app lê este bloco para listar o widget, validar o arquivo e montar as Opções. O JSON precisa ser válido: aspas duplas, sem vírgula sobrando e sem comentários.

| Campo | Descrição |
|---|---|
| `name` | Obrigatório. Nome na Galeria de widgets e no painel Adicionar widgets (até 40 caracteres). |
| `description` | Uma linha sobre o widget. |
| `icon` | Nome de um SF Symbol, como `"calendar"` ou `"cloud.sun"`. Padrão: `"square.dashed"`. |
| `size.default` | `[colunas, linhas]` ao adicionar. Padrão `[2, 2]`. |
| `size.min` / `size.max` | Menor e maior tamanho ao redimensionar, de 1 a 12. Padrão `[1, 1]` e `[12, 12]`. |
| `options` | Objeto `{ "chave": { "type": ... } }` com os campos de Opções… (abaixo). |
| `network` | `true` se o widget acessa a internet. Ao importar, o app avisa. Padrão `false`. |
| `platform` | `"mac"` ou `"windows"` se o widget só funciona em um dos sistemas, por usar um dado ou app que não existe no outro. Padrão `"all"`: os dois. No sistema errado ele não aparece na galeria e, se já estiver numa tela, mostra um aviso no lugar. |
| `author` | Quem fez o widget (até 60 caracteres). Aparece na Biblioteca e em Opções…. |
| `github` | Usuário do GitHub de quem fez, como `"FernandoWahl"` (aceita `"@nome"` e o endereço do perfil). Vira um link para o perfil. |
| `open` | O que um clique no widget abre, no modo interação (0.29): um link (`https:`, `mailto:`, `x-apple.systempreferences:...`) ou um app pelo id, como `"app:com.apple.ActivityMonitor"`. Cliques em links, botões e campos do próprio widget não contam. |

## Opções

Cada opção vira um campo em **Opções…**, por tela. O valor escolhido chega em `props.options.chave`; sem escolha, vale o `default`. As chaves usam letras, números e `_`. Toda opção tem `type` e `label`; `default` é opcional.

| `type` | Campo | Extras | Padrão |
|---|---|---|---|
| `text` | Campo de texto | `placeholder`, `secret`, `multiline`, `format`, `required`, `account` | `""` |
| `number` | Número com setas | `min`, `max`, `step`, `unit` | `min` ou `0` |
| `toggle` | Liga/desliga (`true`/`false`) | — | `false` |
| `choice` | Menu; com até 4 escolhas curtas, botões lado a lado | `choices`: lista de textos ou de `{ "value", "label" }` | o primeiro |
| `date` | Data, como texto `"AAAA-MM-DD"` | — | `""` |
| `color` | Cor, como texto `"#rrggbb"` | — | `"#ffffff"` |

```json
"options": {
  "cidade": { "type": "text", "label": "Cidade", "placeholder": "Lisboa" },
  "limite": { "type": "number", "label": "Alerta acima de (%)", "default": 85, "min": 0, "max": 100, "step": 5 },
  "segundos": { "type": "toggle", "label": "Mostrar segundos", "default": true },
  "estilo": { "type": "choice", "label": "Estilo", "choices": [
    { "value": "claro", "label": "Claro" }, { "value": "escuro", "label": "Escuro" } ] },
  "inicio": { "type": "date", "label": "Desde", "default": "2026-01-01" },
  "cor": { "type": "color", "label": "Cor", "default": "#0a84ff" }
}
```

Extras que deixam a tela de Opções mais clara (todos opcionais; versões antigas do app ignoram):

| Extra | Em | O que faz |
|---|---|---|
| `group` | todos | Seção do campo ("Conexão", "Exibição"). As seções aparecem na ordem do primeiro campo de cada uma. |
| `help` | todos | Uma frase embaixo do campo, explicando o que pôr. Use no lugar de dicas longas no `placeholder`. |
| `required` | `text` | Campo obrigatório: fica marcado com `*` e **Salvar** só libera com ele preenchido. |
| `secret` | `text` | Chave ou token: aparece mascarado, com o olho para conferir. |
| `multiline` | `text` | Texto de várias linhas; o valor guarda as quebras como `\n`. |
| `format: "time"` | `text` | Seletor de hora; o valor é `"HH:MM"`. |
| `unit` | `number` | Unidade ao lado do campo (`"min"`, `"%"`, `"dias"`). |
| `account` | `text` | `"github"`, `"gitlab"`, `"kanbanize"`, `"ntfy"`, `"opengym"` ou `"opennutrition"`: escolhe uma conta de Ajustes › Contas. O valor é o id da conta; use com `deskweb.fetch` (abaixo). Não combina com `secret`, `multiline` nem `format`. |

```json
"chave": { "type": "text", "label": "Chave de API", "secret": true, "required": true,
  "group": "Conexão", "help": "Fica só neste widget." },
"inicio": { "type": "text", "format": "time", "label": "Começar às", "default": "09:00" },
"foco": { "type": "number", "label": "Foco", "unit": "min", "default": 25, "min": 5, "max": 90 }
```

Guarde chaves e tokens só em `props.options`. Não copie para o `localStorage`: ele é da página inteira, e qualquer outro widget consegue ler.

### Contas: `deskweb.fetch`

Para GitHub, GitLab, Kanbanize, openGym e openNutrition, prefira uma opção com `account` a pedir a chave no widget. A pessoa cadastra a conta uma vez em Ajustes › Contas, e o app faz a chamada com a chave: o widget nunca vê a chave, e não há CORS nem proxy.

```js
// "conta": { "type": "text", "label": "Conta", "account": "kanbanize", "group": "Conexão" }
const r = await window.deskweb.fetch(props.options.conta, '/api/v2/me')   // devolve um Response, como fetch
if (r.ok) console.log((await r.json()).data)
```

| Serviço | Caminhos aceitos |
|---|---|
| `github` | API REST (`/user/repos`, `/repos/dono/repo/actions/runs`) ou `/graphql`. No github.com vai para api.github.com; no GitHub Enterprise, para `/api/v3` e `/api/graphql` do endereço da conta. |
| `gitlab` | Começando com `/api/` (`/api/v4/...`, `/api/graphql`). |
| `kanbanize` | Começando com `/api/` (`/api/v2/...`). Funciona também com uma conta que aponta para um proxy. |
| `opengym` | Começando com `/api/`. Um token só abre `/api/token/me`, `/api/token/data` (o documento, com as categorias ligadas no token) e `/api/token/data/rev` (só a revisão: consulte ela e baixe o documento quando mudar). |
| `opennutrition` | Começando com `/api/`. O token `summary:read` só abre `/api/v1/integration/summary?from=AAAA-MM-DD&to=AAAA-MM-DD`. |
| `ntfy` | Qualquer caminho do servidor (`/<tópico>/json?poll=1&since=1h`, `/v1/account`). Para receber os avisos na mesa, basta pôr os tópicos na conta; não precisa de widget. |

- `init` aceita `method` (`GET` ou `POST`), `headers` (só `content-type` e `accept`) e `body` (texto, até 256 KB). A chave não pode ser trocada pelo widget.
- O caminho não sai do endereço da conta: `..`, `//` e outros servidores são recusados.
- Erros do app rejeitam a Promise com `error.code`: `account-missing` (a conta foi apagada), `path`, `method`, `body`, `network` ou `page` (fora da página padrão). Versões do app sem contas (até 0.16) não têm `deskweb.fetch`, e o campo `account` aparece como texto comum: confira com `typeof window.deskweb?.fetch === 'function'`.
- Deixe o caminho antigo (endereço e chave nas opções) como alternativa, para quem ainda não criou a conta.

### Links

No modo interação os widgets recebem clique (0.29). Um `<a href="https://..." target="_blank">` abre no navegador, nunca dentro do papel de parede. No script, `window.deskweb.open(url)` abre um link (esquemas `http`, `https`, `mailto`, `tel`, `x-apple.systempreferences`, `ical`, `x-apple-reminderkit` e `message`) e `window.deskweb.openApp('com.apple.Calendar')` abre um app pelo id. Desde a 0.35.1, `window.deskweb.openAgent(id)` abre a sessão de um agente (no iTerm, a aba dela) e `window.deskweb.answer(id, resposta)` responde a um card de `inbox` com um dos `buttons` dele. Todos só funcionam na página padrão. Para o widget inteiro abrir algo, use `open` no bloco `<widget>`.

### Tocando agora: `deskweb.media`

`window.deskweb.media(acao, posicao)` controla o que está tocando (precisa de Ajustes › Monitoramento › Tocando agora): `'play'`, `'pause'`, `'toggle'`, `'next'`, `'previous'` ou `'seek'` com a posição em segundos (`deskweb.media('seek', 90)`). O app tocando responde, e o novo estado chega em `context.nowPlaying`. Só na página padrão e no modo interação, como os cliques.

### Perfis: `deskweb.profile`

`window.deskweb.profile(acao, { id, where, widget })` troca o perfil (desde a 0.35, no Mac e no Windows; confira com `typeof window.deskweb?.profile === 'function'`). Só na página padrão e no modo interação, como os cliques, e nunca durante a edição dos widgets. O novo estado chega em `context.profiles`.

| Ação | O que faz |
|---|---|
| `'switch'` | Troca para o perfil `id`. `where` diz onde: `'all'` (padrão, todas as telas), `'screen'` (só esta tela) ou `'desk'` (só esta mesa, no Mac). Com `widget: '<id do seu widget>'`, ele vai junto para o perfil de destino nesta tela, para a pessoa poder voltar |
| `'resume'` | Volta à troca automática |
| `'follow'` | Solta o perfil fixo desta mesa ou tela |
| `'settings'` | Abre Ajustes › Perfis |

## Props: o que o widget recebe

Declare as props com `defineProps(['size', 'options', 'system', 'context', 'format'])`. Tudo é reativo: o widget se atualiza sozinho a cada coleta do Monitoramento, ao mudar de tamanho e ao salvar as Opções.

| Prop | Conteúdo |
|---|---|
| `size` | `{ cols, rows, width, height }`: tamanho em quadros e em px. Use para mostrar mais coisas quando o widget for maior. |
| `options` | As opções desta instância, já com os padrões. |
| `system` | Dados do Mac (abaixo). Grupos desligados em Monitoramento não vêm: confira antes de usar (`props.system?.cpu`). |
| `context` | Tela, mesa, ajustes da página e clima (abaixo). Pode ser `null` por um instante, ao carregar. |
| `format` | Idioma e formatos escolhidos em Idioma e formatos (abaixo). |

### `props.system` (Monitoramento)

São os mesmos dados dos parâmetros de URL `deskweb_<grupo>_<campo>`: por exemplo, `deskweb_cpu_usage` corresponde a `system.cpu.usage`. Os campos em bytes estão em bytes, e as taxas estão em bytes por segundo.

| Grupo | Campos |
|---|---|
| `cpu` | `usage`, `user`, `system` (% de 0 a 100), `cores` (% por núcleo), `load` [1, 5, 15 min], `count`, `thermal` |
| `memory` | `total`, `used`, `app`, `wired`, `compressed`, `free`, `swapTotal`, `swapUsed` (bytes), `pressure` (`normal` \| `warning` \| `critical`) |
| `network` | `online`, `type` (`wifi` \| `ethernet` \| …), `download`, `upload` (bytes/s), `totalDownload`, `totalUpload`, `localIP`, `vpn`, `wifi { rssi, noise, txRate }` |
| `disk` | `total`, `free`, `used` (bytes), `read`, `write` (bytes/s), `volumes [{ name, path, total, free }]` |
| `power` | `hasBattery`, `percent`, `charging`, `pluggedIn`, `timeRemaining` (min), `lowPowerMode` |
| `gpu` | `usage` (%) |
| `system` | `hostname`, `osVersion`, `model`, `chip`, `uptime` (s), `bootTime`, `appearance` (`dark` \| `light`) |
| `activity` | `frontApp`, `frontAppId`, `idle` (segundos sem teclado e mouse), `volume` (0–100), `muted` |
| `docker` | `available` (falso com o Docker parado), `version`, `engine`, `total`, `running`, `paused`, `stopped`, `unhealthy`, `images`, `volumes`, `cpus`, `memoryTotal`, `cpu` (% somado dos containers; 100 = um núcleo), `memory` (bytes), `storage { images, containers, volumes, buildCache, total, reclaimable }` (bytes), `containers [{ id, name, image, state, status, health, project, created, ports, cpu, memory, memoryLimit, networkRx, networkTx, blockRead, blockWrite, pids }]` |

```js
const cpu = computed(() => props.system?.cpu)   // undefined se a CPU estiver desligada
const memoria = computed(() => {
  const m = props.system?.memory
  return m ? Math.round(m.used / m.total * 100) : null
})
const download = computed(() => (props.system?.network?.download ?? 0) / 1e6) // MB/s
```

### `props.context`

| Campo | Conteúdo |
|---|---|
| `screen` | `{ id, name, index }`: a tela (`index` 1 = principal). |
| `space` | `{ index, count, fullscreen }`: a mesa do Mission Control. |
| `interactive` | `true` no modo interação. |
| `settings` | Ajustes da página padrão: `template`, `city`, `latitude`, `longitude`, `opacity`… |
| `weather` | `{ temperature, apparent, code, windSpeed, isDay, … }` com o Clima ao vivo ligado no Céu ao vivo; senão `null`. |
| `agents` | Sessões dos agentes de IA (Ajustes › Agentes), quem espera você primeiro: `{ id, source, project, state, detail, since, updated, app, folder, pinned, subagents, tasks }`. `project` é o apelido do projeto, se houver, e aí `folder` traz o nome da pasta. `pinned` é projeto fixado, `subagents` quantos subagentes trabalham agora e `tasks` a lista de tarefas, `{ done, total }` (0.35.1). `app` é o id do app em que o agente roda (`com.googlecode.iterm2`), quando o script dos hooks manda. `state` é `working`, `waiting`, `done`, `error` ou `idle`; `since` e `updated` em ms desde 1970. Vazio com a conexão local desligada; ausente em versões antigas. |
| `calendar` | Eventos dos calendários do Mac, de hoje até 7 dias à frente, já ordenados: `{ access, events: [{ id, title, start, end, allDay, busy, calendar, color, location }] }`. `start` e `end` em ms; `busy` é `false` nos eventos marcados como "livre". Precisa de Ajustes › Monitoramento › Calendários ligado. `access` é `off`, `pending` (esperando a permissão do macOS), `denied` ou `granted`; `events` só vem com `granted`. `null` fora da página padrão; ausente em versões antigas. |
| `accounts` | Endereço de cada conta de Ajustes › Contas, por id: `{ "<id>": "https://empresa.kanbanize.com" }`. Só o endereço, nunca a chave; serve para montar links (o card, o MR) quando o widget usa uma conta. Também em `window.deskweb.accounts`. Só na página padrão; ausente em versões antigas. |
| `reminders` | Lembretes por fazer, com prazo primeiro: `{ access, items: [{ id, title, due, dueTime, priority, list, color }] }`. `due` em ms ou `null`; `dueTime` diz se o prazo tem hora. `priority` segue o macOS: 0 sem, 1–4 alta, 5 média, 6–9 baixa. Mesmas regras de `calendar`. |
| `inbox` | Avisos (cards) mandados ao DeskWeb por scripts, n8n e agentes, mais recentes primeiro: `{ id, title, text, level, source, icon, created, updated, expires, progress, buttons, answer }`. `progress` vai de 0 a 100; `buttons` são as respostas que o card oferece e `answer`, a que a pessoa deu (0.35.1). `level` é `info`, `ok`, `warning` ou `error`. |
| `nowPlaying` | Música ou vídeo tocando em qualquer app (Música, Spotify, YouTube no navegador…): `{ app: { name, bundleId }, title, artist, album, kind, playing, rate, duration, elapsed, elapsedAt, artwork, artworkWidth, artworkHeight }`. `kind` é `music` ou `video` (dedução pelo app e pela capa). `artwork` é a capa em `data:image/jpeg;base64,…` (até 320 px), pronta para `<img :src>`. A posição não chega a cada segundo: calcule com `elapsed + (Date.now() - elapsedAt) / 1000 * rate` enquanto `playing`, sem passar de `duration`. Precisa de Ajustes › Monitoramento › Tocando agora ligado; `null` sem nada tocando, desligado ou fora da página padrão; ausente em versões antigas. |
| `profiles` | Perfis e as trocas deles (0.35): `{ list: [{ id, name, symbol, color, widgets }], current, active, fixed, desks, automatic, chosen, chosenUntil, reason, history, next, day }`. `current` é o desta tela, `active` o das telas sem perfil fixo, e `fixed` (`'screen'` ou `'desk'`) só existe quando este lugar tem o seu. `widgets` são os ids do perfil nesta tela, e falta quando ele mostra um site ou nada. `reason` é `{ kind, ssid, until, start, end, weekdays }`, com `kind` `manual`, `wifi`, `rule`, `fallback` (fora das regras) ou `meeting`; `start` e `end` em minutos, dias de 1 (domingo) a 7. `history` (desde que o app abriu), `next` (até 5 trocas em 8 dias) e `day` (hoje) trazem `{ at, profile, kind }`, com `at` em ms. `undefined` em versões antigas, `null` fora da página padrão |
| `iss` | Órbita da ISS (TLE do Celestrak), para os Céus calcularem as passagens: `{ name, line1, line2, fetched }`. O app busca 2 vezes por dia só com um Céu ativo; `null` antes da primeira busca, sem rede há dias ou sem Céu; ausente em versões antigas. |

### `props.format`

| Membro | Uso |
|---|---|
| `format.time(data)` | Hora no formato escolhido (24 h ou 12 h). |
| `format.date(data)` | Data no estilo escolhido. |
| `format.temperature(°C)` | Recebe Celsius e já converte para °F se for o caso. |
| `format.wind(km/h)` | Recebe km/h e já converte para mph se for o caso. |
| `format.number(n)` | Número no idioma escolhido. |
| `locale`, `language`, `hourCycle`, `temperatureUnit`, `dateStyle`, `firstWeekday` | Os valores crus, por exemplo para `Intl.NumberFormat(props.format.locale, …)`. |

## Estilo

- O CSS do `<style>` fica dentro do widget (Shadow DOM): não vaza para a página nem para outros widgets, e o CSS da página não entra. `scoped` não é necessário.
- A classe `.card` já vem pronta: fundo de vidro escuro, borda, cantos de 18 px, padding e o tamanho todo do quadro. Use-a no elemento raiz do `<template>`.
- O widget ocupa o quadro inteiro. Para o texto acompanhar o tamanho, use `cqw` e `cqh` (porcentagem da largura e da altura do `.card`), como em `font-size: min(40cqh, 24cqw)`.
- A fonte padrão é Inter, com texto claro. O papel de parede fica atrás: prefira fundos translúcidos.

## Regras

- Só JavaScript: `lang="ts"`, outras linguagens (`scss`, `pug`) e `src="..."` são recusados.
- Só imports de `'vue'` (`ref`, `computed`, `watch`, `onMounted`…). Não há npm nem outros arquivos: o widget é um arquivo só. Se precisar de uma função de biblioteca, copie-a para dentro do `<script>`.
- No dia a dia o widget não recebe cliques, porque fica no nível do papel de parede. Botões só funcionam no modo interação (`context.interactive`).
- Timers (`setInterval`, `setTimeout`) devem ser limpos em `onUnmounted`, porque o widget é desmontado ao editar o arquivo ou sair da tela.
- O widget pode ser remontado a qualquer momento: ao recarregar a página, trocar de perfil ou voltar do repouso. Quem busca dados na internet deve guardar a última resposta em `localStorage` para não mostrar "carregando" de novo (veja o exemplo abaixo).
- O que a pessoa anota no widget (um copo de água, um hábito) deve ir para o `localStorage` com a chave começando por `deskweb.registros.`, como `deskweb.registros.agua`. É só isso para entrar em Ajustes › Backup: o app copia e devolve tudo o que tem esse começo, sem conhecer o widget. Não mude a chave entre versões, e releia os dados de tempos em tempos (os da Galeria, a cada 5 segundos): outra tela ou uma restauração pode ter mudado. O que dá para baixar de novo fica com outro nome, fora do backup.
- `fetch` funciona para APIs públicas com CORS liberado. Marque `"network": true`. Não ponha chaves de API secretas no arquivo.
- Animação e CPU: prefira animar `transform` e `opacity` de elementos HTML, que saem quase de graça. Animar o que está dentro de um `<svg>` redesenha a cada quadro. Não ouça `animationstart`, `animationend` nem `animationiteration` (`@animationend`): um único ouvinte acorda a página inteira a cada volta de cada animação. Para saber que terminou, use `el.getAnimations()[0].onfinish`.
- O widget roda na página do DeskWeb. Importe só arquivos de quem você confia, principalmente os que usam a internet.

## Exemplo com internet (cache, tempo limite e nova tentativa)

Este é o padrão usado pelos widgets da galeria que acessam a rede (versão completa em [`gallery/cotacao.widget.vue`](../gallery/cotacao.widget.vue)):

```html
<widget>
{
  "name": "Cotação do dólar",
  "description": "Dólar em reais, atualizado a cada hora",
  "icon": "dollarsign.circle",
  "size": { "default": [2, 1], "min": [1, 1], "max": [3, 2] },
  "network": true
}
</widget>

<script setup>
import { onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const VALIDADE = 60 * 60 * 1000       // 1 hora
const NOVA_TENTATIVA = 5 * 60 * 1000  // 5 minutos
const CHAVE = 'meuwidget.dolar'       // prefixo próprio no localStorage
const valor = ref(null)
const erro = ref('')

let timer
function agendar(ms) { clearTimeout(timer); timer = setTimeout(buscar, ms) }

async function buscar() {
  let salvo = null
  try { salvo = JSON.parse(localStorage.getItem(CHAVE) || 'null') } catch (e) { salvo = null }
  if (salvo) valor.value = salvo.valor                      // mostra o último valor na hora
  if (salvo && Date.now() - salvo.em < VALIDADE) { agendar(VALIDADE - (Date.now() - salvo.em)); return }

  const controle = new AbortController()
  const limite = setTimeout(() => controle.abort(), 15000) // não fica preso numa conexão lenta
  try {
    const r = await fetch('https://economia.awesomeapi.com.br/json/last/USD-BRL', { signal: controle.signal })
    if (!r.ok) throw new Error(`HTTP ${r.status}`)
    const dados = await r.json()
    valor.value = Number(dados.USDBRL.bid)
    erro.value = ''
    try { localStorage.setItem(CHAVE, JSON.stringify({ em: Date.now(), valor: valor.value })) } catch (e) { /* sem espaço */ }
    agendar(VALIDADE)
  } catch (e) {
    erro.value = 'Sem conexão. Tentando de novo em 5 minutos.'
    agendar(NOVA_TENTATIVA)
  } finally {
    clearTimeout(limite)
  }
}
onMounted(buscar)
onUnmounted(() => clearTimeout(timer))

const reais = (v) => new Intl.NumberFormat(props.format.locale, { style: 'currency', currency: 'BRL' }).format(v)
</script>

<template>
  <div class="card">
    <b v-if="valor !== null">{{ reais(valor) }}</b>
    <p v-else>{{ erro || 'Buscando…' }}</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; justify-content: center; }
b { font-size: min(40cqh, 22cqw); font-weight: 300; font-variant-numeric: tabular-nums; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
```

## Erros comuns

| Mensagem | O que fazer |
|---|---|
| Falta o bloco `<widget>` | Acrescente o bloco com ao menos `{ "name": "..." }`. |
| não é um JSON válido | Vírgula sobrando ou faltando, aspas simples, ou comentário dentro do JSON. |
| Só dá para importar de `'vue'` | Tire o import do pacote externo; copie a função para dentro do `<script>`. |
| Erro no `<template>` | Tag não fechada ou `{{ }}` incompleto, na linha indicada. |
| Arquivo não encontrado | O arquivo foi apagado ou renomeado. O id do widget é o nome do arquivo: renomear o tira das telas. |
| Ligue esse grupo… | O dado vem de um grupo desligado em Monitoramento. |

## Lista de conferência

- [ ] Um arquivo só, nome em minúsculas com hífens, terminado em `.widget.vue`.
- [ ] `<widget>` com JSON válido e `name`; `size` coerente (`min` ≤ `default` ≤ `max`).
- [ ] `<script setup>` em JavaScript, imports só de `'vue'`, `defineProps([...])`.
- [ ] Acessos a `system` e `context` com `?.` (podem faltar).
- [ ] Raiz do `<template>` com `class="card"`; tamanhos de texto em `cqh`/`cqw`.
- [ ] Hora, data, temperatura e números pelo `format`, não fixos em pt-BR.
- [ ] Timers limpos em `onUnmounted`; rede com `localStorage`, tempo limite e `"network": true`.
- [ ] Layout que muda conforme `size.cols` e `size.rows`, sem estourar no menor tamanho.

## Mais exemplos

- [`gallery/`](../gallery/README.md): 16 widgets prontos (bateria, calendário, clima, previsão, cotação, rede, disco, memória, pomodoro, nota, lista, relógio mundial, fase da lua, sol do dia, frase do dia, contagem regressiva). O README explica como publicar um widget na galeria.
- `web/widget-templates/`: os modelos do botão Novo widget.
