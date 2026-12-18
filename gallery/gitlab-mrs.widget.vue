<widget>
{
  "name": "GitLab: merge requests",
  "description": "MRs com revisão pedida a você e os seus, com pipeline e aprovações",
  "icon": "arrow.triangle.merge",
  "size": { "default": [4, 2], "min": [2, 2], "max": [4, 4] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "gitlab", "group": "Conexão",
      "help": "Uma conta de Ajustes › Contas. Nenhuma: use o token e o endereço abaixo." },
    "token": { "type": "text", "label": "Token", "placeholder": "glpat-…", "secret": true, "group": "Conexão",
      "help": "Token pessoal com o escopo read_api. Fica só neste widget. Vazio se usar uma conta." },
    "mostrar": { "type": "choice", "label": "Mostrar", "default": "revisao,meus", "group": "Exibição", "choices": [
      { "value": "revisao,meus", "label": "Revisão pedida a mim e meus MRs" },
      { "value": "revisao", "label": "Só revisão pedida a mim" },
      { "value": "meus", "label": "Só meus MRs" },
      { "value": "tudo", "label": "Revisão, atribuídos e meus" }
    ] },
    "rascunhos": { "type": "toggle", "label": "Incluir rascunhos", "default": true, "group": "Exibição" },
    "projetos": { "type": "text", "label": "Projetos", "placeholder": "loja, grupo/checkout", "group": "Exibição",
      "help": "Separados por vírgula. Vazio: todos." },
    "intervalo": { "type": "choice", "label": "Atualizar a cada", "default": "5", "group": "Exibição", "choices": [
      { "value": "2", "label": "2 min" },
      { "value": "5", "label": "5 min" },
      { "value": "10", "label": "10 min" },
      { "value": "15", "label": "15 min" }
    ] },
    "url": { "type": "text", "label": "Endereço do GitLab", "default": "https://gitlab.com", "group": "Conexão",
      "help": "Troque só se usa um GitLab próprio." }
  },
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// ---- GitLab: token, consulta e cache (o mesmo bloco nos widgets do GitLab) ----
// A API GraphQL do GitLab aceita chamadas de qualquer origem com o token no cabeçalho. A última resposta fica
// guardada: ao remontar aparece na hora. Falhou: mostra o que tinha e tenta de novo em 5 minutos.
const NOVA_TENTATIVA = 5 * 60 * 1000
const SEM_TOKEN = 60 * 1000
const dados = ref(null)
const em = ref(0)
const erro = ref('')
const agora = ref(Date.now())
let timer
let relogio

// Sem regex: /\/+$/ pode demorar muito com textos longos (backtracking).
const semBarraNoFim = (s) => { while (s.endsWith('/')) s = s.slice(0, -1); return s }
const base = () => semBarraNoFim(String(props.options.url || 'https://gitlab.com').trim())
const intervalo = () => Math.max(1, Number(props.options.intervalo) || 5) * 60 * 1000
const listaProjetos = () => String(props.options.projetos || '').split(',').map((p) => p.trim().toLowerCase()).filter(Boolean)

// Cada widget usa só o próprio token. A versão 1.0 guardava o token para os outros widgets do GitLab: apaga.
try {
  for (const k of Object.keys(localStorage)) if (k.startsWith('deskweb.gitlab.token.')) localStorage.removeItem(k)
} catch (e) { /* sem acesso ao armazenamento */ }
function token() {
  return String(props.options.token || '').trim()
}
const conta = () => String(props.options.conta || '').trim()
// Os dados guardados são separados por endereço e por uma impressão curta da chave (nunca a própria chave).
function impressao(texto) {
  let h = 0
  for (const ch of texto) h = (h * 31 + ch.codePointAt(0)) >>> 0
  return h.toString(36)
}
const acesso = () => (conta() ? `conta:${conta()}` : `${base()}#${impressao(token())}`)

function falha(tipo, mensagem) {
  const e = new Error(mensagem)
  e.tipo = tipo
  return e
}

// Com conta (Ajustes › Contas), o app faz a chamada com a chave da conta e o widget nunca a vê.
// Sem conta, o widget chama com o próprio token.
async function postar(corpo) {
  const init = { method: 'POST', headers: { 'content-type': 'application/json' }, body: corpo }
  const c = conta()
  if (c) {
    if (!window.deskweb || typeof window.deskweb.fetch !== 'function') throw falha('versao', 'sem deskweb.fetch')
    try {
      return await window.deskweb.fetch(c, '/api/graphql', init)
    } catch (e) {
      throw falha(e && e.code === 'account-missing' ? 'conta' : 'rede', (e && e.message) || 'falha')
    }
  }
  const t = token()
  if (!t) throw falha('token', 'sem token')
  const controle = new AbortController()
  const limite = setTimeout(() => controle.abort(), 15000)
  try {
    return await fetch(`${base()}/api/graphql`, {
      ...init,
      headers: { ...init.headers, authorization: `Bearer ${t}` },
      signal: controle.signal,
    })
  } finally {
    clearTimeout(limite)
  }
}

async function consultar(query, variables) {
  const r = await postar(JSON.stringify({ query, variables }))
  if (r.status === 401 || r.status === 403) throw falha('recusado', `HTTP ${r.status}`)
  if (!r.ok) throw falha('rede', `HTTP ${r.status}`)
  const d = await r.json()
  if (d.errors && d.errors.length) throw falha('api', d.errors[0].message)
  if (!d.data || !d.data.currentUser) throw falha('recusado', 'sem usuário')
  return d.data
}

function mensagemDeErro(e) {
  if (e.tipo === 'token') return 'Escolha uma conta ou informe o token do GitLab em Opções… (escopo read_api).'
  if (e.tipo === 'conta') return 'A conta escolhida não existe mais. Escolha outra em Opções….'
  if (e.tipo === 'versao') return 'Atualize o DeskWeb (0.17 ou mais nova) para usar contas.'
  if (e.tipo === 'recusado') return 'O GitLab recusou a chave. Confira a conta ou o token em Opções… (escopo read_api).'
  if (e.tipo === 'api') return `GitLab: ${e.message}`
  return 'Sem conexão com o GitLab. Tentando de novo em 5 minutos.'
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
  if (salvo && salvo.dados && Date.now() - salvo.em < validade()) {
    agendar(validade() - (Date.now() - salvo.em))
    return
  }
  try {
    dados.value = await buscar()
    em.value = Date.now()
    erro.value = ''
    try { localStorage.setItem(chaveCache(), JSON.stringify({ em: em.value, dados: dados.value })) } catch (e) { /* sem espaço: só não guarda */ }
    agendar(validade())
  } catch (e) {
    erro.value = mensagemDeErro(e)
    agendar(e.tipo === 'token' ? SEM_TOKEN : NOVA_TENTATIVA)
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
watch(() => [props.options.url, props.options.token, props.options.conta, props.options.intervalo], () => {
  dados.value = null
  erro.value = ''
  void atualizar()
})

const ESTADOS = {
  success: 'ok', failed: 'fail', running: 'run', preparing: 'run', canceling: 'run',
  manual: 'manual', scheduled: 'manual', waiting_for_resource: 'manual', waiting_for_callback: 'manual',
  pending: 'pending', created: 'pending', canceled: 'skip', skipped: 'skip',
}
const estado = (s) => ESTADOS[String(s || '').toLowerCase()] || 'pending'
const NOMES_ESTADO = { ok: 'passou', fail: 'falhou', run: 'rodando', manual: 'aguardando', pending: 'na fila', skip: 'cancelada' }
const MARCAS = { ok: 'M8 12.5l2.7 2.7L16 9.5', fail: 'M9 9l6 6M15 9l-6 6', manual: 'M10 9v6M14 9v6', skip: 'M8 12h8', run: 'M12 3a9 9 0 0 1 9 9', pending: '' }

function ha(quando) {
  const segundos = Math.round((new Date(quando).getTime() - agora.value) / 1000)
  if (!Number.isFinite(segundos)) return ''
  if (Math.abs(segundos) < 60) return 'agora'
  const rtf = new Intl.RelativeTimeFormat(props.format.locale, { numeric: 'auto', style: 'narrow' })
  const minutos = Math.round(segundos / 60)
  if (Math.abs(minutos) < 60) return rtf.format(minutos, 'minute')
  const horas = Math.round(minutos / 60)
  if (Math.abs(horas) < 24) return rtf.format(horas, 'hour')
  return rtf.format(Math.round(horas / 24), 'day')
}
// ---- fim do bloco comum ----

const QUERY = `query {
  currentUser {
    username
    revisao: reviewRequestedMergeRequests(state: opened, first: 20, sort: UPDATED_DESC) { nodes { ...mr } }
    atribuidos: assignedMergeRequests(state: opened, first: 20, sort: UPDATED_DESC) { nodes { ...mr } }
    meus: authoredMergeRequests(state: opened, first: 20, sort: UPDATED_DESC) { nodes { ...mr } }
  }
}
fragment mr on MergeRequest {
  iid title draft webUrl updatedAt approved approvalsRequired approvalsLeft detailedMergeStatus
  project { name fullPath }
  headPipeline { status }
}`

const chaveCache = () => `deskweb.gitlab.mrs.${acesso()}`
const validade = () => intervalo()

function simplificar(m) {
  return {
    id: m.webUrl,
    iid: m.iid,
    titulo: m.title,
    rascunho: Boolean(m.draft),
    quando: m.updatedAt,
    projeto: m.project ? m.project.name : '',
    caminho: m.project ? m.project.fullPath : '',
    pipeline: m.headPipeline ? estado(m.headPipeline.status) : null,
    exigidas: m.approvalsRequired || 0,
    faltam: m.approvalsLeft || 0,
    pronto: m.detailedMergeStatus === 'MERGEABLE',
  }
}

async function buscar() {
  const eu = (await consultar(QUERY)).currentUser
  const lista = (conexao) => (conexao && conexao.nodes ? conexao.nodes.map(simplificar) : [])
  return { revisao: lista(eu.revisao), atribuidos: lista(eu.atribuidos), meus: lista(eu.meus) }
}

// Seções na ordem: o que espera você e depois os seus. Um MR aparece uma vez só.
const secoes = computed(() => {
  if (!dados.value) return []
  const filtro = listaProjetos()
  const modo = props.options.mostrar || 'revisao,meus'
  const passa = (m) => (props.options.rascunhos !== false || !m.rascunho)
    && (!filtro.length || filtro.some((f) => m.caminho.toLowerCase() === f || m.projeto.toLowerCase() === f))
  const meusIds = new Set(dados.value.meus.map((m) => m.id))
  const vistos = new Set()
  const unicos = (lista) => lista.filter((m) => passa(m) && !vistos.has(m.id) && vistos.add(m.id))
  const resultado = []
  if (modo !== 'meus') {
    const pedidos = modo === 'tudo' ? [...dados.value.revisao, ...dados.value.atribuidos] : dados.value.revisao
    resultado.push({ nome: modo === 'tudo' ? 'Para você' : 'Revisão pedida a você', itens: unicos(pedidos.filter((m) => !meusIds.has(m.id))) })
  }
  if (modo !== 'revisao') resultado.push({ nome: 'Seus', itens: unicos(dados.value.meus) })
  return resultado.filter((s) => s.itens.length)
})

const total = computed(() => secoes.value.reduce((n, s) => n + s.itens.length, 0))
const comSecoes = computed(() => secoes.value.length > 1 && props.size.cols >= 3)
const largo = computed(() => props.size.cols >= 3)

// Cabe uma linha de MR a cada 36 px, tirando o cabeçalho; cada título de seção ocupa meia linha.
const visiveis = computed(() => {
  let linhas = Math.max(1, Math.floor((props.size.height - 56) / 36))
  if (comSecoes.value) linhas -= Math.ceil(secoes.value.length / 2)
  const saida = []
  for (const s of secoes.value) {
    if (linhas <= 0) break
    const itens = s.itens.slice(0, linhas)
    linhas -= itens.length
    saida.push({ nome: s.nome, itens })
  }
  return saida
})
const escondidos = computed(() => total.value - visiveis.value.reduce((n, s) => n + s.itens.length, 0))

const resumo = computed(() => secoes.value.map((s) => `${s.itens.length} ${s.nome === 'Seus' ? (s.itens.length === 1 ? 'seu' : 'seus') : 'para você'}`).join(' · '))
const rodape = computed(() => {
  if (erro.value && dados.value) return 'sem conexão'
  return em.value ? ha(em.value) : ''
})

function selo(m) {
  if (m.rascunho) return { texto: 'rascunho', tipo: 'aviso' }
  if (m.pronto) return { texto: 'pronto p/ merge', tipo: 'bom' }
  if (m.exigidas) return { texto: `${m.exigidas - m.faltam}/${m.exigidas}`, tipo: 'neutro' }
  return null
}
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><circle cx="6" cy="6" r="2.4" /><circle cx="6" cy="18" r="2.4" /><circle cx="18" cy="18" r="2.4" /><path d="M6 8.4v7.2M18 15.6V11a4 4 0 0 0-4-4h-3.5M12.5 4.5L10 7l2.5 2.5" /></svg>
      <span class="titulo">Merge requests</span>
      <span class="quando" :class="{ aviso: erro && dados }">{{ largo ? resumo : total || '' }}<template v-if="largo && rodape"> · {{ rodape }}</template></span>
    </header>

    <p v-if="!dados" class="vazio">{{ erro || 'Buscando no GitLab…' }}</p>
    <p v-else-if="!total" class="vazio">Nenhum MR aberto esperando você.</p>

    <template v-else>
      <template v-for="s in visiveis" :key="s.nome">
      <span v-if="comSecoes" class="secao">{{ s.nome }}</span>
      <a v-for="m in s.itens" :key="m.id" class="mr" :href="m.id" target="_blank" :title="m.titulo">
        <svg v-if="m.pipeline" class="estado" :class="m.pipeline" viewBox="0 0 24 24" role="img" :aria-label="`pipeline ${NOMES_ESTADO[m.pipeline]}`"><circle cx="12" cy="12" r="9" /><path v-if="MARCAS[m.pipeline]" :d="MARCAS[m.pipeline]" /></svg>
        <svg v-else class="estado sem" viewBox="0 0 24 24" role="img" aria-label="sem pipeline"><circle cx="12" cy="12" r="9" /></svg>
        <div class="texto">
          <span class="nome">{{ m.titulo }}</span>
          <small>{{ m.projeto }} · !{{ m.iid }} · {{ ha(m.quando) }}</small>
        </div>
        <span v-if="largo && selo(m)" class="selo" :class="selo(m).tipo">{{ selo(m).texto }}</span>
      </a>
      </template>
    </template>
    <small v-if="dados && escondidos > 0" class="mais">+{{ escondidos }} {{ escondidos === 1 ? 'outro' : 'outros' }}</small>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 8px; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; }
.quando { font-size: 11px; opacity: 0.55; font-variant-numeric: tabular-nums; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.quando.aviso { color: #ff9f0a; opacity: 1; }
.secao { flex: none; font-size: 10px; font-weight: 600; letter-spacing: 0.06em; text-transform: uppercase; opacity: 0.45; }
.mr { display: flex; align-items: center; gap: 9px; min-width: 0; flex: none; color: inherit; text-decoration: none; border-radius: 8px; margin: 0 -4px; padding-left: 4px; padding-right: 4px; }
.mr:hover { background: rgba(255, 255, 255, 0.08); }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; flex: 1; }
.nome { font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
small { font-size: 11px; opacity: 0.55; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.mais { margin-top: auto; }
.selo { flex: none; padding: 0 6px; border-radius: 999px; font-size: 10px; font-weight: 600; line-height: 16px; white-space: nowrap; }
.selo.neutro { background: rgba(255, 255, 255, 0.1); color: rgba(255, 255, 255, 0.7); }
.selo.aviso { background: rgba(255, 159, 10, 0.16); color: #ff9f0a; }
.selo.bom { background: rgba(48, 209, 88, 0.14); color: #30d158; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
.estado { width: 15px; height: 15px; flex: none; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
.estado.ok { color: #30d158; }
.estado.fail { color: #ff6961; }
.estado.run { color: #64d2ff; }
.estado.run circle { stroke-opacity: 0.35; }
.estado.manual { color: #ff9f0a; }
.estado.pending, .estado.skip, .estado.sem { color: rgba(255, 255, 255, 0.45); }
.estado.pending circle, .estado.sem circle { stroke-dasharray: 3 3; }
</style>
