<widget>
{
  "name": "Kanban: meus cards",
  "description": "Os cards em que você é o responsável, por coluna, com bloqueio, prazo e tempo parado",
  "icon": "person.text.rectangle",
  "size": { "default": [2, 3], "min": [2, 2], "max": [6, 8] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "kanbanize", "group": "Conexão",
      "help": "Uma conta de Ajustes › Contas: o DeskWeb chama o Kanbanize direto, sem proxy. Nenhuma: use o endereço e a chave abaixo." },
    "endereco": { "type": "text", "label": "Endereço", "placeholder": "https://empresa.kanbanize.com", "group": "Conexão",
      "help": "Sem conta: um proxy com os mesmos caminhos /api/v2 (direto no Kanbanize o navegador bloqueia, por CORS)." },
    "chave": { "type": "text", "label": "Chave de API", "secret": true, "group": "Conexão",
      "help": "Sem conta. Fica só neste widget. Vazio: a chave fica no proxy." },
    "abrir": { "type": "text", "label": "Abrir os cards em", "placeholder": "https://empresa.kanbanize.com", "group": "Conexão",
      "help": "Endereço do Kanbanize no navegador: um clique no card abre ele lá. Vazio: o endereço da conta escolhida; sem conta, os cards não abrem." },
    "board": { "type": "text", "label": "Board", "placeholder": "42", "group": "Conexão",
      "help": "O número no endereço do board: …/ctrl_board/42. Vazio: os seus cards de todos os boards." },
    "backlog": { "type": "toggle", "label": "Incluir backlog", "default": false, "group": "Exibição" },
    "parado": { "type": "number", "label": "Parado há", "unit": "dias", "default": 5, "min": 0, "max": 60, "step": 1, "group": "Exibição",
      "help": "Destaca o card que está há esse tempo na mesma coluna. 0 desliga." },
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
/** Card no navegador (opção "Abrir os cards em"); sem endereço, nenhum link. */
// Endereço da conta escolhida (Ajustes › Contas); o app manda só o endereço, nunca a chave.
const webDaConta = () => {
  const contas = window.deskweb && window.deskweb.accounts
  return (config('conta') && contas && contas[config('conta')]) || ''
}
function linkDe(c) {
  const raiz = semBarraNoFim(config('abrir') || webDaConta())
  return raiz && /^https?:\/\//i.test(raiz) && c.board ? `${raiz}/ctrl_board/${c.board}/cards/${c.id}/details/` : undefined
}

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

const chaveCache = () => `deskweb.kanban.meus.${acesso()}.${board()}`
async function buscar() {
  const id = await eu()
  const lista = await api('/cards', { owner_user_ids: id, board_ids: board(), state: 'active', fields: CAMPOS, per_page: 200 })
  const cards = cardsDe(lista)
  const estruturas = {}
  for (const b of [...new Set(cards.map((c) => c.board))].slice(0, 6)) estruturas[b] = await estrutura(b)
  return { cards, estruturas }
}

function tipoDe(c) {
  if (c.bloqueado) return 'bloqueado'
  if (atrasado(c)) return 'atrasado'
  if (parado(c, Number(props.options.parado) || 0)) return 'parado'
  return 'normal'
}
const ROTULOS = { bloqueado: 'bloqueado', atrasado: 'atrasado', parado: 'parado', normal: 'em dia' }
const rotuloDe = (c) => ROTULOS[tipoDe(c)]
function metaDe(c, nomeColuna) {
  const partes = []
  if (c.codigo) partes.push(c.codigo)
  if (nomeColuna) partes.push(nomeColuna)
  if (c.bloqueado) partes.push(c.motivo ? `bloqueado: ${c.motivo}` : 'bloqueado')
  const p = prazo(c)
  if (p) partes.push(p.texto)
  if (c.desde && c.secao === 3) partes.push(`${dias(c.desde)} d na coluna`)
  return partes.join(' · ')
}

// Seções do Kanbanize: 1 backlog, 2 pedido, 3 em andamento, 4 concluído, 5 arquivo.
const visiveisSecoes = computed(() => (props.options.backlog ? [1, 2, 3] : [2, 3]))
const grupos = computed(() => {
  if (!dados.value) return []
  const cards = dados.value.cards.filter((c) => visiveisSecoes.value.includes(c.secao))
  const saida = []
  for (const b of Object.keys(dados.value.estruturas)) {
    for (const col of dados.value.estruturas[b].colunas) {
      const itens = cards.filter((c) => String(c.board) === String(b) && c.coluna === col.id)
      if (itens.length) saida.push({ chave: `${b}-${col.id}`, nome: col.nome, itens })
    }
  }
  const usados = new Set(saida.flatMap((g) => g.itens.map((c) => c.id)))
  const soltos = cards.filter((c) => !usados.has(c.id))
  if (soltos.length) saida.push({ chave: 'outros', nome: 'Outras colunas', itens: soltos })
  return saida
})
const total = computed(() => grupos.value.reduce((n, g) => n + g.itens.length, 0))
// Cada card ocupa 36 px e cada nome de coluna 18 px, tirando o cabeçalho.
const visiveis = computed(() => {
  let resto = Math.max(1, Math.floor((props.size.height - 56) / 36))
  const saida = []
  for (const g of grupos.value) {
    if (resto <= 0) break
    resto -= 0.5
    const itens = g.itens.slice(0, Math.max(1, Math.floor(resto)))
    resto -= itens.length
    saida.push({ ...g, itens })
  }
  return saida
})
const escondidos = computed(() => total.value - visiveis.value.reduce((n, g) => n + g.itens.length, 0))
const bloqueados = computed(() => grupos.value.reduce((n, g) => n + g.itens.filter((c) => c.bloqueado).length, 0))

</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2" /><path d="M9 4v16M15 4v16" /></svg>
      <span class="titulo">Meus cards</span>
      <span class="quando" :class="{ aviso: erro && dados }">{{ total ? `${total}${bloqueados ? ` · ${bloqueados} bloq.` : ''}` : '' }}<template v-if="size.cols >= 3 && rodape"> · {{ rodape }}</template></span>
    </header>

    <p v-if="!dados" class="vazio">{{ erro || 'Buscando no Kanbanize…' }}</p>
    <p v-else-if="!total" class="vazio">Nenhum card seu em andamento.</p>

    <template v-else>
      <template v-for="g in visiveis" :key="g.chave">
        <span class="coluna">{{ g.nome }}</span>
        <a v-for="c in g.itens" :key="c.id" class="item" :href="linkDe(c)" target="_blank">
          <svg class="marca" :class="tipoDe(c)" viewBox="0 0 24 24" role="img" :aria-label="rotuloDe(c)">
          <template v-if="tipoDe(c) === 'bloqueado'"><rect x="4" y="4" width="16" height="16" rx="3" /><path d="M8 12h8" /></template>
          <template v-else-if="tipoDe(c) === 'atrasado'"><circle cx="12" cy="12" r="8" /><path d="M12 8v4l3 2" /></template>
          <template v-else-if="tipoDe(c) === 'parado'"><circle cx="12" cy="12" r="8" /><path d="M10 9v6M14 9v6" /></template>
          <circle v-else cx="12" cy="12" r="3" />
        </svg>
          <div class="texto">
            <span class="nome">{{ c.titulo }}</span>
            <small :class="{ ruim: c.bloqueado, alerta: !c.bloqueado && atrasado(c) }">{{ metaDe(c, '') }}</small>
          </div>
        </a>
      </template>
    </template>
    <small v-if="dados && escondidos > 0" class="mais">+{{ escondidos }} {{ escondidos === 1 ? 'outro' : 'outros' }}</small>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 8px; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; min-width: 0; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.quando { font-size: 11px; opacity: 0.55; font-variant-numeric: tabular-nums; white-space: nowrap; }
.quando.aviso { color: #ff9f0a; opacity: 1; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
small { font-size: 11px; opacity: 0.55; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.ruim { color: #ff6961; opacity: 1; }
.alerta { color: #ff9f0a; opacity: 1; }
.marca { width: 15px; height: 15px; flex: none; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; color: rgba(255, 255, 255, 0.45); }
.marca.bloqueado { color: #ff6961; }
.marca.atrasado { color: #ff9f0a; }
.marca.parado { color: #64d2ff; }
.marca.normal circle { fill: currentColor; stroke: none; }
.coluna { flex: none; font-size: 10px; font-weight: 600; letter-spacing: 0.06em; text-transform: uppercase; opacity: 0.45; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.item { display: flex; align-items: center; gap: 9px; min-width: 0; flex: none; }
a.item { color: inherit; text-decoration: none; border-radius: 8px; margin: 0 -4px; padding: 0 4px; }
a.item[href]:hover { background: rgba(255, 255, 255, 0.08); }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; flex: 1; }
.nome { font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.mais { margin-top: auto; }
</style>
