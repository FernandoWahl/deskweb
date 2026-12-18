<widget>
{
  "name": "GitLab: pipelines",
  "description": "A última pipeline de cada projeto, com branch, etapa e duração",
  "icon": "gearshape.2",
  "size": { "default": [2, 3], "min": [2, 1], "max": [4, 4] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "gitlab", "group": "Conexão",
      "help": "Uma conta de Ajustes › Contas. Nenhuma: use o token e o endereço abaixo." },
    "token": { "type": "text", "label": "Token", "placeholder": "glpat-…", "secret": true, "group": "Conexão",
      "help": "Token pessoal com o escopo read_api. Fica só neste widget. Vazio se usar uma conta." },
    "projetos": { "type": "text", "label": "Projetos", "placeholder": "loja, grupo/checkout", "group": "Exibição",
      "help": "Separados por vírgula. Vazio: os de atividade mais recente." },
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
watch(() => [props.options.url, props.options.token, props.options.conta, props.options.intervalo, props.options.projetos], () => {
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

const QUERY = `query($caminhos: [String!], $porCaminho: Boolean!, $n: Int!) {
  currentUser { username }
  recentes: projects(membership: true, sort: "latest_activity_desc", first: $n) { nodes { ...projeto } }
  porCaminho: projects(fullPaths: $caminhos, first: 20) @include(if: $porCaminho) { nodes { ...projeto } }
}
fragment projeto on Project {
  name fullPath
  pipelines(first: 3) { nodes { status ref createdAt finishedAt duration user { username } stages { nodes { name status } } } }
}`

const chaveCache = () => `deskweb.gitlab.projetos.${acesso()}.${listaProjetos().join(',')}`
const algumRodando = () => Boolean(dados.value && dados.value.projetos.some((p) => p.pipelines.some((x) => x.estado === 'run' || x.estado === 'pending')))
// Com pipeline rodando, atualiza a cada minuto.
const validade = () => (algumRodando() ? Math.min(60 * 1000, intervalo()) : intervalo())

function simplificarPipeline(p) {
  const etapas = p.stages && p.stages.nodes ? p.stages.nodes : []
  return {
    estado: estado(p.status),
    ref: p.ref,
    criada: p.createdAt,
    terminada: p.finishedAt,
    duracao: p.duration,
    autor: p.user ? p.user.username : '',
    etapas: etapas.map((e) => ({ nome: e.name, estado: estado(e.status) })),
  }
}

// Projetos pedidos por caminho (grupo/projeto) vêm direto; por nome, entre os 40 de atividade mais recente.
async function buscar() {
  const pedidos = listaProjetos()
  const caminhos = pedidos.filter((p) => p.includes('/'))
  const d = await consultar(QUERY, { caminhos, porCaminho: caminhos.length > 0, n: pedidos.some((p) => !p.includes('/')) ? 40 : 12 })
  const recentes = d.recentes && d.recentes.nodes ? d.recentes.nodes : []
  const todos = [...(d.porCaminho && d.porCaminho.nodes ? d.porCaminho.nodes : []), ...recentes]
  const acha = (nome) => todos.find((p) => p.fullPath.toLowerCase() === nome || p.name.toLowerCase() === nome || p.fullPath.toLowerCase().endsWith(`/${nome}`))
  const escolhidos = pedidos.length ? pedidos.map(acha).filter(Boolean) : recentes
  const vistos = new Set()
  const projetos = escolhidos
    .filter((p) => !vistos.has(p.fullPath) && vistos.add(p.fullPath))
    .map((p) => ({ nome: p.name, caminho: p.fullPath, pipelines: (p.pipelines && p.pipelines.nodes ? p.pipelines.nodes : []).map(simplificarPipeline) }))
    .filter((p) => p.pipelines.length)
  return { eu: d.currentUser.username, projetos, naoAchados: pedidos.filter((n) => !acha(n)) }
}

function duracao(segundos) {
  const s = Math.max(0, Math.round(segundos))
  const m = Math.floor(s / 60)
  if (m >= 60) return `${Math.floor(m / 60)} h ${m % 60} min`
  return m ? `${m} min ${s % 60} s` : `${s} s`
}
const feitas = (p) => p.etapas.filter((e) => e.estado === 'ok' || e.estado === 'skip' || e.estado === 'fail').length
const decorrido = (p) => duracao((agora.value - new Date(p.criada).getTime()) / 1000)

function detalhe(p) {
  if (p.estado === 'run') {
    const atual = p.etapas.find((e) => e.estado === 'run')
    return `${atual ? `${atual.nome} · ` : ''}${feitas(p)} de ${p.etapas.length} etapas · ${decorrido(p)}`
  }
  if (p.estado === 'fail') {
    const etapa = p.etapas.find((e) => e.estado === 'fail')
    return `falhou${etapa ? ` em ${etapa.nome}` : ''} · ${ha(p.terminada || p.criada)}`
  }
  if (p.estado === 'manual') return `aguardando ação manual · ${ha(p.criada)}`
  if (p.estado === 'pending') return `na fila · ${ha(p.criada)}`
  if (p.estado === 'skip') return `cancelada · ${ha(p.terminada || p.criada)}`
  return `${p.duracao ? `${duracao(p.duracao)} · ` : ''}${ha(p.terminada || p.criada)}`
}
const progresso = (p) => (p.etapas.length ? Math.round((feitas(p) / p.etapas.length) * 100) : 0)

const rodape = computed(() => {
  if (erro.value && dados.value) return 'sem conexão'
  return em.value ? ha(em.value) : ''
})
const compacto = computed(() => props.size.rows < 2)
const colunas = computed(() => (props.size.cols >= 4 ? 2 : 1))
// Cada projeto ocupa 58 px (24 px no modo compacto), tirando o cabeçalho.
const cabem = computed(() => Math.max(1, Math.floor((props.size.height - 44) / (compacto.value ? 24 : 58))) * colunas.value)
const linhas = computed(() => (dados.value ? dados.value.projetos.map((p) => ({ ...p.pipelines[0], projeto: p.nome, caminho: p.caminho })) : []))
const visiveis = computed(() => linhas.value.slice(0, cabem.value))
const falhas = computed(() => linhas.value.filter((p) => p.estado === 'fail').length)

// Endereço para os links: o da conta escolhida (Ajustes › Contas, só o endereço) ou o das opções.
const web = () => {
  const contas = window.deskweb && window.deskweb.accounts
  return semBarraNoFim(String((conta() && contas && contas[conta()]) || base()))
}
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><circle cx="5" cy="12" r="2.5" /><circle cx="12" cy="12" r="2.5" /><circle cx="19" cy="12" r="2.5" /><path d="M7.5 12h2M14.5 12h2" /></svg>
      <span class="titulo">Pipelines</span>
      <span class="quando" :class="{ aviso: erro && dados }">{{ rodape }}</span>
    </header>

    <p v-if="!dados" class="vazio">{{ erro || 'Buscando no GitLab…' }}</p>
    <p v-else-if="!linhas.length" class="vazio">Nenhuma pipeline nos projetos{{ dados.naoAchados.length ? ` (não achei: ${dados.naoAchados.join(', ')})` : '' }}.</p>

    <div v-else-if="compacto" class="lista">
      <a v-for="p in visiveis" :key="p.caminho" class="curta" :href="`${web()}/${p.caminho}/-/pipelines`" target="_blank">
        <svg class="estado" :class="p.estado" viewBox="0 0 24 24" role="img" :aria-label="NOMES_ESTADO[p.estado]"><circle cx="12" cy="12" r="9" /><path v-if="MARCAS[p.estado]" :d="MARCAS[p.estado]" /></svg>
        <span class="nome">{{ p.projeto }}</span>
        <small>{{ p.ref }}</small>
      </a>
    </div>

    <div v-else class="lista" :class="{ duas: colunas === 2 }">
      <a v-for="p in visiveis" :key="p.caminho" class="pipe" :href="`${web()}/${p.caminho}/-/pipelines`" target="_blank">
        <svg class="estado" :class="p.estado" viewBox="0 0 24 24" role="img" :aria-label="NOMES_ESTADO[p.estado]"><circle cx="12" cy="12" r="9" /><path v-if="MARCAS[p.estado]" :d="MARCAS[p.estado]" /></svg>
        <div class="texto">
          <span class="nome">{{ p.projeto }}</span>
          <small>{{ p.ref }}</small>
          <small class="meta" :class="p.estado">{{ detalhe(p) }}</small>
          <div v-if="p.estado === 'run'" class="barra"><div :style="{ width: `${progresso(p)}%` }"></div></div>
        </div>
      </a>
    </div>
    <small v-if="dados && linhas.length > visiveis.length" class="mais">+{{ linhas.length - visiveis.length }} projetos{{ falhas ? ` · ${falhas} com falha` : '' }}</small>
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
.lista { display: flex; flex-direction: column; min-height: 0; }
.lista.duas { display: grid; grid-template-columns: 1fr 1fr; column-gap: 16px; align-content: start; }
.pipe { display: flex; align-items: flex-start; gap: 9px; min-width: 0; padding: 7px 0; border-top: 1px solid rgba(255, 255, 255, 0.06); }
.curta { display: flex; align-items: center; gap: 8px; min-width: 0; height: 24px; color: inherit; text-decoration: none; border-radius: 8px; margin: 0 -4px; padding-left: 4px; padding-right: 4px; }
.pipe, .curta { color: inherit; text-decoration: none; }
.pipe:hover, .curta:hover { background: rgba(255, 255, 255, 0.08); border-radius: 8px; }
.curta .nome { flex: none; max-width: 55%; }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; flex: 1; }
.nome { font-size: 13px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.meta { font-variant-numeric: tabular-nums; }
.meta.fail { color: #ff6961; opacity: 1; }
.meta.run { color: #64d2ff; opacity: 1; }
.meta.manual { color: #ff9f0a; opacity: 1; }
.barra { height: 3px; margin-top: 4px; border-radius: 2px; background: rgba(255, 255, 255, 0.12); }
.barra div { height: 3px; border-radius: 2px; background: #64d2ff; }
.pipe .estado { width: 16px; height: 16px; margin-top: 1px; }
.mais { margin-top: auto; }
.estado { width: 15px; height: 15px; flex: none; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
.estado.ok { color: #30d158; }
.estado.fail { color: #ff6961; }
.estado.run { color: #64d2ff; }
.estado.run circle { stroke-opacity: 0.35; }
.estado.manual { color: #ff9f0a; }
.estado.pending, .estado.skip, .estado.sem { color: rgba(255, 255, 255, 0.45); }
.estado.pending circle, .estado.sem circle { stroke-dasharray: 3 3; }
</style>
