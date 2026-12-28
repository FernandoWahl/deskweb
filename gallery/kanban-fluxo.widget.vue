<widget>
{
  "name": "Kanban: fluxo do board",
  "description": "Quantos cards há em cada coluna do board, contra o limite de WIP",
  "icon": "rectangle.split.3x1",
  "size": { "default": [4, 1], "min": [2, 1], "max": [4, 2] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "kanbanize", "group": "Conexão",
      "help": "Uma conta de Ajustes › Contas: o DeskWeb chama o Kanbanize direto, sem proxy. Nenhuma: use o endereço e a chave abaixo." },
    "endereco": { "type": "text", "label": "Endereço", "placeholder": "https://empresa.kanbanize.com", "group": "Conexão",
      "help": "Sem conta: um proxy com os mesmos caminhos /api/v2 (direto no Kanbanize o navegador bloqueia, por CORS)." },
    "chave": { "type": "text", "label": "Chave de API", "secret": true, "group": "Conexão",
      "help": "Sem conta. Fica só neste widget. Vazio: a chave fica no proxy." },
    "abrir": { "type": "text", "label": "Abrir o board em", "placeholder": "https://empresa.kanbanize.com", "group": "Conexão",
      "help": "Endereço do Kanbanize no navegador: um clique no widget abre o board lá. Vazio: o endereço da conta escolhida; sem conta, o widget não abre nada." },
    "board": { "type": "text", "label": "Board", "placeholder": "42", "required": true, "group": "Conexão",
      "help": "O número no endereço do board: …/ctrl_board/42." },
    "backlog": { "type": "toggle", "label": "Mostrar colunas do backlog", "default": false, "group": "Exibição" },
    "intervalo": { "type": "choice", "label": "Atualizar a cada", "default": "5", "group": "Exibição", "choices": [
      { "value": "2", "label": "2 min" },
      { "value": "5", "label": "5 min" },
      { "value": "10", "label": "10 min" },
      { "value": "15", "label": "15 min" }
    ] }
  },
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// ---- Kanban (Businessmap/Kanbanize): endereço, chave, consulta e cache (o mesmo bloco nos widgets de kanban) ----
// Com uma conta do Kanbanize (Ajustes › Contas), o app faz as chamadas direto, com a chave da conta.
// Sem conta: o endereço de um proxy que repita os caminhos /api/v2/... (o Kanbanize não libera CORS para outras
// origens). A chave vai no cabeçalho apikey; com proxy ela pode ficar no proxy e o campo, vazio.
const NOVA_TENTATIVA = 5 * 60 * 1000
const SEM_CONFIG = 60 * 1000
const UM_DIA = 24 * 60 * 60 * 1000
const dados = ref(null)
const em = ref(0)
const erro = ref('')
const agora = ref(Date.now())
let timer
let relogio

// Cada widget usa só as próprias opções. A versão 1.0 guardava endereço, chave e board para os outros widgets: apaga.
try {
  for (const c of ['endereco', 'chave', 'board']) localStorage.removeItem(`deskweb.kanban.${c}`)
} catch (e) { /* sem acesso ao armazenamento */ }
function config(campo) {
  return String(props.options[campo] || '').trim()
}
// Os dados guardados são separados por endereço e por uma impressão curta da chave (nunca a própria chave).
function impressao(texto) {
  let h = 0
  for (const ch of texto) h = (h * 31 + ch.codePointAt(0)) >>> 0
  return h.toString(36)
}
// Sem regex: /\/+$/ pode demorar muito com textos longos (backtracking).
const semBarraNoFim = (s) => { while (s.endsWith('/')) s = s.slice(0, -1); return s }
const base = () => semBarraNoFim(config('endereco'))
const acesso = () => (config('conta') ? `conta:${config('conta')}` : `${base()}#${impressao(config('chave'))}`)
const board = () => config('board')
const intervalo = () => Math.max(1, Number(props.options.intervalo) || 5) * 60 * 1000

function falha(tipo, mensagem) {
  const e = new Error(mensagem)
  e.tipo = tipo
  return e
}

// Com conta (Ajustes › Contas), o app faz a chamada direto no Kanbanize, sem CORS e sem proxy, com a chave
// da conta. Sem conta, o widget chama o endereço das opções (um proxy, dentro do DeskWeb).
async function responder(caminhoCompleto) {
  const c = config('conta')
  if (c) {
    if (!window.deskweb || typeof window.deskweb.fetch !== 'function') throw falha('versao', 'sem deskweb.fetch')
    try {
      return await window.deskweb.fetch(c, caminhoCompleto)
    } catch (e) {
      throw falha(e && e.code === 'account-missing' ? 'conta' : 'rede', (e && e.message) || 'falha')
    }
  }
  const endereco = base()
  if (!endereco) throw falha('config', 'sem endereço')
  const chave = config('chave')
  const controle = new AbortController()
  const limite = setTimeout(() => controle.abort(), 15000)
  try {
    return await fetch(`${endereco}${caminhoCompleto}`, { headers: chave ? { apikey: chave } : {}, signal: controle.signal })
  } finally {
    clearTimeout(limite)
  }
}

async function api(caminho, params = {}) {
  const pares = Object.entries(params)
    .filter(([, v]) => v !== '' && v !== null && v !== undefined)
    .map(([k, v]) => [k, Array.isArray(v) ? v.join(',') : String(v)])
  const query = new URLSearchParams(pares).toString()
  const r = await responder(`/api/v2${caminho}${query ? `?${query}` : ''}`)
  if (r.status === 401 || r.status === 403) {
    const { error } = await r.json().catch(() => ({}))
    throw falha(error && error.code === 'A000' ? 'sem-acesso' : 'recusado', `HTTP ${r.status}`)
  }
  if (r.status === 404) throw falha('api', 'caminho não encontrado (404). Confira o endereço.')
  if (!r.ok) throw falha('rede', `HTTP ${r.status}`)
  const corpo = await r.json()
  return corpo && typeof corpo === 'object' && 'data' in corpo ? corpo.data : corpo
}

// Valores que mudam pouco (o usuário, a estrutura do board) ficam guardados por mais tempo.
async function guardado(chave, validade, buscarValor) {
  try {
    const salvo = JSON.parse(localStorage.getItem(chave) || 'null')
    if (salvo && Date.now() - salvo.em < validade) return salvo.valor
  } catch (e) { /* cache estragado: busca de novo */ }
  const valor = await buscarValor()
  try { localStorage.setItem(chave, JSON.stringify({ em: Date.now(), valor })) } catch (e) { /* sem espaço: só não guarda */ }
  return valor
}

const eu = () => guardado(`deskweb.kanban.eu.${acesso()}`, UM_DIA, async () => {
  const me = await api('/me')
  if (!me || !me.user_id) throw falha('recusado', 'sem usuário')
  return me.user_id
})

// Colunas do workflow de cards na ordem do quadro; cada uma sabe a coluna de cima (topo) a que pertence.
function resumirEstrutura(d) {
  const colunas = (d && d.columns) || {}
  const filhas = (d && d.child_columns) || {}
  const fluxos = (d && d.workflows) || {}
  const deCards = (wid) => {
    const w = fluxos[wid]
    return !w || (Number(w.type) === 0 && w.is_enabled !== 0)
  }
  const topo = (id) => {
    let atual = Number(id)
    for (let i = 0; i < 10; i++) {
      const pai = colunas[atual] && Number(colunas[atual].parent_column_id)
      if (!pai || !colunas[pai]) return atual
      atual = pai
    }
    return atual
  }
  const ids = []
  const visita = (id) => {
    if (ids.includes(Number(id)) || !colunas[id]) return
    ids.push(Number(id))
    for (const f of filhas[id] || []) visita(f)
  }
  for (const wid of (d && d.workflow_order) || Object.keys(fluxos)) {
    const w = fluxos[wid]
    if (!w || !deCards(wid)) continue
    const porSecao = w.section_columns ? Object.keys(w.section_columns).sort((a, b) => a - b).flatMap((s) => w.section_columns[s]) : []
    for (const id of [...porSecao, ...(w.top_columns || []), ...(w.bottom_columns || [])]) visita(id)
  }
  for (const id of Object.keys(colunas)) if (deCards(colunas[id].workflow_id)) visita(id)
  return {
    nome: (d && d.name) || '',
    colunas: ids.map((id) => ({ id, nome: colunas[id].name, secao: Number(colunas[id].section), limite: Number(colunas[id].limit) || 0, topo: topo(id) })),
  }
}
const estrutura = (id) => guardado(`deskweb.kanban.estrutura.${acesso()}.${id}`, 6 * 60 * 60 * 1000,
  async () => resumirEstrutura(await api(`/boards/${encodeURIComponent(id)}/currentStructure`)))

const CAMPOS = 'card_id,custom_id,title,board_id,owner_user_id,column_id,section,is_blocked,block_reason,deadline,in_current_position_since'
function simplificarCard(c) {
  const motivo = c.block_reason && typeof c.block_reason === 'object' ? (c.block_reason.comment || c.block_reason.label || '') : (c.block_reason || '')
  return {
    id: c.card_id,
    codigo: c.custom_id || '',
    titulo: c.title || '',
    board: c.board_id,
    dono: c.owner_user_id,
    coluna: c.column_id,
    secao: Number(c.section),
    bloqueado: Boolean(Number(c.is_blocked)),
    motivo: String(motivo),
    prazo: c.deadline || null,
    desde: c.in_current_position_since || null,
  }
}
const cardsDe = (lista) => ((lista && (lista.data || lista)) || []).map(simplificarCard)

function mensagemDeErro(e) {
  if (e.tipo === 'config') return 'Escolha uma conta do Kanbanize (Ajustes › Contas) ou informe o endereço de um proxy em Opções….'
  if (e.tipo === 'conta') return 'A conta escolhida não existe mais. Escolha outra em Opções….'
  if (e.tipo === 'versao') return 'Atualize o DeskWeb (0.17 ou mais nova) para usar contas.'
  if (e.tipo === 'board') return 'Informe o número do board em Opções….'
  if (e.tipo === 'sem-acesso') return 'Sua chave é válida, mas seu usuário não tem acesso à API. Peça a quem administra o Kanbanize.'
  if (e.tipo === 'recusado') return 'A chave de API foi recusada. Confira a conta ou a chave em Opções….'
  if (e.tipo === 'api') return `Kanbanize: ${e.message}`
  return 'Sem resposta do endereço. Direto no Kanbanize o navegador bloqueia (CORS): use um proxy. Tentando de novo em 5 minutos.'
}

function agendar(ms) {
  clearTimeout(timer)
  timer = setTimeout(atualizar, ms)
}

async function atualizar() {
  let salvo = null
  try { salvo = JSON.parse(localStorage.getItem(chaveCache()) || 'null') } catch (e) { salvo = null }
  if (salvo && salvo.dados) {
    dados.value = salvo.dados
    em.value = salvo.em
  }
  if (salvo && salvo.dados && Date.now() - salvo.em < intervalo()) {
    agendar(intervalo() - (Date.now() - salvo.em))
    return
  }
  try {
    dados.value = await buscar()
    em.value = Date.now()
    erro.value = ''
    try { localStorage.setItem(chaveCache(), JSON.stringify({ em: em.value, dados: dados.value })) } catch (e) { /* sem espaço: só não guarda */ }
    agendar(intervalo())
  } catch (e) {
    erro.value = mensagemDeErro(e)
    agendar(e.tipo === 'config' || e.tipo === 'board' ? SEM_CONFIG : NOVA_TENTATIVA)
  }
}

onMounted(() => {
  void atualizar()
  relogio = setInterval(() => { agora.value = Date.now() }, 60 * 1000)
})
onUnmounted(() => {
  clearTimeout(timer)
  clearInterval(relogio)
})
watch(() => [props.options.conta, props.options.endereco, props.options.chave, props.options.board, props.options.intervalo], () => {
  dados.value = null
  erro.value = ''
  void atualizar()
})

const dias = (quando) => (quando ? Math.floor((agora.value - new Date(quando).getTime()) / UM_DIA) : 0)
function prazo(card) {
  if (!card.prazo) return null
  const fim = new Date(card.prazo)
  if (Number.isNaN(fim.getTime())) return null
  const hoje = new Date(agora.value)
  hoje.setHours(0, 0, 0, 0)
  const alvo = new Date(fim)
  alvo.setHours(0, 0, 0, 0)
  const faltam = Math.round((alvo - hoje) / UM_DIA)
  if (faltam < 0) return { texto: `atrasado ${-faltam} d`, atrasado: true }
  if (faltam === 0) return { texto: 'vence hoje', atrasado: false, perto: true }
  if (faltam <= 3) return { texto: `vence em ${faltam} d`, atrasado: false, perto: true }
  return { texto: `até ${fim.toLocaleDateString(props.format.locale, { day: '2-digit', month: '2-digit' })}`, atrasado: false }
}
const atrasado = (card) => Boolean(prazo(card) && prazo(card).atrasado)
const parado = (card, limite) => card.secao === 3 && limite > 0 && dias(card.desde) >= limite
const rodape = computed(() => {
  if (erro.value && dados.value) return 'sem conexão'
  if (!em.value) return ''
  const minutos = Math.round((agora.value - em.value) / 60000)
  return minutos < 1 ? 'agora' : `há ${minutos} min`
})
// ---- fim do bloco comum ----

const chaveCache = () => `deskweb.kanban.board.${acesso()}.${board()}`
async function buscar() {
  const b = board()
  if (!b) throw falha('board', 'sem board')
  const est = await estrutura(b)
  const lista = await api('/cards', { board_ids: b, state: 'active', fields: CAMPOS, per_page: 1000 })
  return { estrutura: est, cards: cardsDe(lista), eu: await eu() }
}

// Colunas de cima das seções pedido e em andamento (e backlog, se ligado); cards das filhas contam na mãe.
const colunas = computed(() => {
  if (!dados.value) return []
  const secoes = props.options.backlog ? [1, 2, 3] : [2, 3]
  const todas = dados.value.estrutura.colunas
  const topos = todas.filter((c) => c.topo === c.id && secoes.includes(c.secao))
  const topoDe = new Map(todas.map((c) => [c.id, c.topo]))
  return topos.map((col) => {
    const cards = dados.value.cards.filter((c) => (topoDe.get(c.coluna) ?? c.coluna) === col.id)
    const n = cards.length
    return { id: col.id, nome: col.nome, n, limite: col.limite, acima: col.limite > 0 && n > col.limite, bloqueados: cards.filter((c) => c.bloqueado).length }
  })
})
const acima = computed(() => colunas.value.filter((c) => c.acima))
const emAndamento = computed(() => (dados.value ? dados.value.cards.filter((c) => c.secao === 3).length : 0))
const largo = computed(() => props.size.cols >= 4)
const mostradas = computed(() => colunas.value.slice(0, largo.value ? 8 : 4))
const barra = (c) => `${Math.min(100, c.limite ? (c.n / c.limite) * 100 : Math.min(100, c.n * 10))}%`

const temBloqueados = computed(() => mostradas.value.some((c) => c.bloqueados))

// Endereço da conta escolhida (Ajustes › Contas); o app manda só o endereço, nunca a chave.
const webDaConta = () => {
  const contas = window.deskweb && window.deskweb.accounts
  return (config('conta') && contas && contas[config('conta')]) || ''
}
function linkDoBoard(b) {
  const raiz = semBarraNoFim(config('abrir') || webDaConta())
  if (!raiz || !/^https?:\/\//i.test(raiz)) return undefined
  return b ? `${raiz}/ctrl_board/${encodeURIComponent(b)}` : raiz
}
// Abre um link no navegador pelo app (só no modo interação, que é quando a página recebe cliques).
function abrir(url) {
  const api = window.deskweb
  if (url && api && typeof api.open === 'function') api.open(url)
}
const link = computed(() => linkDoBoard(board()))
</script>

<template>
  <div class="card" :class="{ link }" @click="abrir(link)">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2" /><path d="M9 4v16M15 4v16" /></svg>
      <span class="titulo">{{ dados && dados.estrutura.nome ? dados.estrutura.nome : 'Fluxo do board' }}</span>
      <span class="quando" :class="{ aviso: erro && dados }">{{ rodape }}</span>
    </header>

    <p v-if="!dados" class="vazio">{{ erro || 'Buscando no Kanbanize…' }}</p>
    <p v-else-if="!colunas.length" class="vazio">Nenhuma coluna em andamento neste board.</p>

    <div v-else-if="largo || size.rows > 1" class="colunas" :class="{ alto: size.rows > 1 }">
      <div v-for="c in mostradas" :key="c.id" class="col" :class="{ acima: c.acima }">
        <span class="nome">{{ c.nome }}</span>
        <b>{{ c.n }}<small v-if="c.limite">/{{ c.limite }}</small></b>
        <div class="trilho"><div :style="{ width: barra(c) }"></div></div>
        <!-- Com algum bloqueado, todas as colunas reservam a linha, para nome, número e barra ficarem alinhados. -->
        <small v-if="temBloqueados" class="bloq" :class="{ ruim: c.bloqueados }">{{ c.bloqueados ? `${c.bloqueados} bloq.` : '\u00a0' }}</small>
      </div>
    </div>

    <div v-else class="resumo">
      <span><b>{{ emAndamento }}</b> em andamento</span>
      <small :class="{ ruim: acima.length }">{{ acima.length ? `${acima.length} acima do limite: ${acima.map((c) => c.nome).join(', ')}` : 'Todas as colunas dentro do limite' }}</small>
    </div>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 8px; }
.card.link { cursor: pointer; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; min-width: 0; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.quando { font-size: 11px; opacity: 0.55; font-variant-numeric: tabular-nums; white-space: nowrap; }
.quando.aviso { color: #ff9f0a; opacity: 1; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
small { font-size: 11px; opacity: 0.55; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.ruim { color: #ff6961; opacity: 1; }
.alerta { color: #ff9f0a; opacity: 1; }
.colunas { flex: 1; display: flex; gap: 12px; align-items: flex-end; min-height: 0; }
.col { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 3px; }
.col .nome { font-size: 11px; opacity: 0.7; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.col b { font-size: 20px; font-weight: 500; font-variant-numeric: tabular-nums; line-height: 1.1; }
.colunas.alto .col b { font-size: 26px; }
.col b small { font-size: 12px; }
.trilho { height: 4px; border-radius: 2px; background: rgba(255, 255, 255, 0.12); }
.trilho div { height: 4px; border-radius: 2px; background: #64d2ff; }
.col.acima .trilho div { background: #ff6961; }
.col.acima b { color: #ff6961; }
.resumo { flex: 1; display: flex; flex-direction: column; justify-content: flex-end; gap: 3px; min-width: 0; }
.resumo span { font-size: 13px; }
.resumo b { font-size: 24px; font-weight: 500; font-variant-numeric: tabular-nums; }
</style>
