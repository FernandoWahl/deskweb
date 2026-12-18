<widget>
{
  "name": "GitHub: pull requests",
  "description": "PRs com revisão pedida a você e os seus, com checks e aprovação",
  "icon": "arrow.triangle.pull",
  "size": { "default": [4, 2], "min": [2, 2], "max": [4, 4] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "github", "group": "Conexão",
      "help": "Uma conta de Ajustes › Contas. Nenhuma: use o token abaixo." },
    "token": { "type": "text", "label": "Token", "placeholder": "ghp_… ou github_pat_…", "secret": true, "group": "Conexão",
      "help": "Token pessoal: clássico com o escopo repo, ou fine-grained com leitura de Pull requests. Fica só neste widget. Vazio se usar uma conta." },
    "mostrar": { "type": "choice", "label": "Mostrar", "default": "revisao,meus", "group": "Exibição", "choices": [
      { "value": "revisao,meus", "label": "Revisão pedida a mim e meus PRs" },
      { "value": "revisao", "label": "Só revisão pedida a mim" },
      { "value": "meus", "label": "Só meus PRs" },
      { "value": "tudo", "label": "Revisão, atribuídos e meus" }
    ] },
    "rascunhos": { "type": "toggle", "label": "Incluir rascunhos", "default": true, "group": "Exibição" },
    "repositorios": { "type": "text", "label": "Repositórios", "placeholder": "loja, acme/checkout", "group": "Exibição",
      "help": "Separados por vírgula. Vazio: todos." },
    "intervalo": { "type": "choice", "label": "Atualizar a cada", "default": "5", "group": "Exibição", "choices": [
      { "value": "2", "label": "2 min" },
      { "value": "5", "label": "5 min" },
      { "value": "10", "label": "10 min" },
      { "value": "15", "label": "15 min" }
    ] },
    "url": { "type": "text", "label": "Endereço do GitHub", "default": "https://github.com", "group": "Conexão",
      "help": "Troque só se usa o GitHub Enterprise Server." }
  },
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// ---- GitHub: token, consulta e cache (o mesmo bloco nos widgets do GitHub) ----
// A API do GitHub aceita chamadas de qualquer origem com o token no cabeçalho, então não precisa de proxy.
// A última resposta fica guardada: ao remontar aparece na hora. Falhou: mostra o que tinha e tenta de novo em 5 minutos.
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
const base = () => semBarraNoFim(String(props.options.url || 'https://github.com').trim())
const noGitHubCom = () => /^https?:\/\/(www\.)?github\.com$/i.test(base())
const api = () => (noGitHubCom() ? 'https://api.github.com' : `${base()}/api/v3`)
const graphql = () => (noGitHubCom() ? 'https://api.github.com/graphql' : `${base()}/api/graphql`)
const intervalo = () => Math.max(1, Number(props.options.intervalo) || 5) * 60 * 1000
const listaRepositorios = () => String(props.options.repositorios || '').split(',').map((r) => r.trim().toLowerCase()).filter(Boolean)

// Cada widget usa só o próprio token, que nunca vai para o armazenamento da página.
const token = () => String(props.options.token || '').trim()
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
// Sem conta, o widget chama com o próprio token. `caminho` é o da API REST (/user/repos) ou /graphql.
async function responder(caminho, init) {
  const c = conta()
  if (c) {
    if (!window.deskweb || typeof window.deskweb.fetch !== 'function') throw falha('versao', 'sem deskweb.fetch')
    try {
      return await window.deskweb.fetch(c, caminho, init)
    } catch (e) {
      throw falha(e && e.code === 'account-missing' ? 'conta' : 'rede', (e && e.message) || 'falha')
    }
  }
  const t = token()
  if (!t) throw falha('token', 'sem token')
  const controle = new AbortController()
  const limite = setTimeout(() => controle.abort(), 15000)
  try {
    const url = caminho === '/graphql' ? graphql() : `${api()}${caminho}`
    return await fetch(url, {
      ...init,
      headers: { accept: 'application/vnd.github+json', authorization: `Bearer ${t}`, ...(init.headers || {}) },
      signal: controle.signal,
    })
  } finally {
    clearTimeout(limite)
  }
}

async function pedir(caminho, init = {}) {
  const r = await responder(caminho, init)
  if (r.status === 401) throw falha('recusado', 'HTTP 401')
  if ((r.status === 403 || r.status === 429) && r.headers.get('x-ratelimit-remaining') === '0') throw falha('limite', `HTTP ${r.status}`)
  if (r.status === 403) throw falha('recusado', 'HTTP 403')
  if (r.status === 404) throw falha('nao-achou', 'HTTP 404')
  if (!r.ok) throw falha('rede', `HTTP ${r.status}`)
  return await r.json()
}

async function consultar(query) {
  const d = await pedir('/graphql', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ query }) })
  if (d.errors && d.errors.length) throw falha('api', d.errors[0].message)
  if (!d.data || !d.data.viewer) throw falha('recusado', 'sem usuário')
  return d.data
}

function mensagemDeErro(e) {
  if (e.tipo === 'token') return 'Escolha uma conta ou informe o token do GitHub em Opções….'
  if (e.tipo === 'conta') return 'A conta escolhida não existe mais. Escolha outra em Opções….'
  if (e.tipo === 'versao') return 'Atualize o DeskWeb (0.17 ou mais nova) para usar contas.'
  if (e.tipo === 'recusado') return 'O GitHub recusou a chave. Confira a conta ou o token em Opções… (validade e acesso aos repositórios).'
  if (e.tipo === 'limite') return 'Limite de consultas do GitHub atingido. Tentando de novo em 5 minutos.'
  if (e.tipo === 'nao-achou') return 'Endereço não encontrado. Confira o endereço do GitHub em Opções….'
  if (e.tipo === 'api') return `GitHub: ${e.message}`
  return 'Sem conexão com o GitHub. Tentando de novo em 5 minutos.'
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

const busca = (filtro) => `search(type: ISSUE, first: 20, query: "is:pr is:open archived:false ${filtro} sort:updated-desc") { nodes { ...pr } }`
const QUERY = `query {
  viewer { login }
  revisao: ${busca('review-requested:@me')}
  atribuidos: ${busca('assignee:@me')}
  meus: ${busca('author:@me')}
}
fragment pr on PullRequest {
  number title isDraft url updatedAt reviewDecision mergeable
  repository { name nameWithOwner }
  commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
}`

const chaveCache = () => `deskweb.github.prs.${acesso()}`

const CHECKS = { SUCCESS: 'ok', FAILURE: 'fail', ERROR: 'fail', PENDING: 'run', EXPECTED: 'pending' }

function simplificar(p) {
  const commit = p.commits && p.commits.nodes && p.commits.nodes[0] ? p.commits.nodes[0].commit : null
  const checks = commit && commit.statusCheckRollup ? commit.statusCheckRollup.state : null
  return {
    id: p.url,
    numero: p.number,
    titulo: p.title,
    rascunho: Boolean(p.isDraft),
    quando: p.updatedAt,
    repositorio: p.repository ? p.repository.name : '',
    caminho: p.repository ? p.repository.nameWithOwner : '',
    checks: checks ? CHECKS[checks] || 'pending' : null,
    revisao: p.reviewDecision || null,
    conflito: p.mergeable === 'CONFLICTING',
  }
}

async function buscar() {
  const d = await consultar(QUERY)
  // A busca pode trazer issues vazias ({}) quando o tipo não bate: só PRs com número.
  const lista = (r) => (r && r.nodes ? r.nodes.filter((n) => n && n.number).map(simplificar) : [])
  return { revisao: lista(d.revisao), atribuidos: lista(d.atribuidos), meus: lista(d.meus) }
}

watch(() => [props.options.url, props.options.token, props.options.conta, props.options.intervalo], () => {
  dados.value = null
  erro.value = ''
  void atualizar()
})

// Seções na ordem: o que espera você e depois os seus. Um PR aparece uma vez só.
const secoes = computed(() => {
  if (!dados.value) return []
  const filtro = listaRepositorios()
  const modo = props.options.mostrar || 'revisao,meus'
  const passa = (p) => (props.options.rascunhos !== false || !p.rascunho)
    && (!filtro.length || filtro.some((f) => p.caminho.toLowerCase() === f || p.repositorio.toLowerCase() === f))
  const meusIds = new Set(dados.value.meus.map((p) => p.id))
  const vistos = new Set()
  const unicos = (lista) => lista.filter((p) => passa(p) && !vistos.has(p.id) && vistos.add(p.id))
  const resultado = []
  if (modo !== 'meus') {
    const pedidos = modo === 'tudo' ? [...dados.value.revisao, ...dados.value.atribuidos] : dados.value.revisao
    resultado.push({ nome: modo === 'tudo' ? 'Para você' : 'Revisão pedida a você', itens: unicos(pedidos.filter((p) => !meusIds.has(p.id))) })
  }
  if (modo !== 'revisao') resultado.push({ nome: 'Seus', itens: unicos(dados.value.meus) })
  return resultado.filter((s) => s.itens.length)
})

const total = computed(() => secoes.value.reduce((n, s) => n + s.itens.length, 0))
const comSecoes = computed(() => secoes.value.length > 1 && props.size.cols >= 3)
const largo = computed(() => props.size.cols >= 3)

// Cabe uma linha de PR a cada 36 px, tirando o cabeçalho; cada título de seção ocupa meia linha.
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

function selo(p) {
  if (p.rascunho) return { texto: 'rascunho', tipo: 'aviso' }
  if (p.conflito) return { texto: 'conflito', tipo: 'ruim' }
  if (p.revisao === 'CHANGES_REQUESTED') return { texto: 'mudanças pedidas', tipo: 'aviso' }
  if (p.revisao === 'APPROVED') return { texto: 'aprovado', tipo: 'bom' }
  return null
}
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><circle cx="6" cy="6" r="2.4" /><circle cx="6" cy="18" r="2.4" /><circle cx="18" cy="18" r="2.4" /><path d="M6 8.4v7.2M18 15.6V11a4 4 0 0 0-4-4h-3.5M12.5 4.5L10 7l2.5 2.5" /></svg>
      <span class="titulo">Pull requests</span>
      <span class="quando" :class="{ aviso: erro && dados }">{{ largo ? resumo : total || '' }}<template v-if="largo && rodape"> · {{ rodape }}</template></span>
    </header>

    <p v-if="!dados" class="vazio">{{ erro || 'Buscando no GitHub…' }}</p>
    <p v-else-if="!total" class="vazio">Nenhum PR aberto esperando você.</p>

    <template v-else>
      <template v-for="s in visiveis" :key="s.nome">
      <span v-if="comSecoes" class="secao">{{ s.nome }}</span>
      <a v-for="p in s.itens" :key="p.id" class="pr" :href="p.id" target="_blank" :title="p.titulo">
        <svg v-if="p.checks" class="estado" :class="p.checks" viewBox="0 0 24 24" role="img" :aria-label="`checks: ${NOMES_ESTADO[p.checks]}`"><circle cx="12" cy="12" r="9" /><path v-if="MARCAS[p.checks]" :d="MARCAS[p.checks]" /></svg>
        <svg v-else class="estado sem" viewBox="0 0 24 24" role="img" aria-label="sem checks"><circle cx="12" cy="12" r="9" /></svg>
        <div class="texto">
          <span class="nome">{{ p.titulo }}</span>
          <small>{{ p.repositorio }} · #{{ p.numero }} · {{ ha(p.quando) }}</small>
        </div>
        <span v-if="largo && selo(p)" class="selo" :class="selo(p).tipo">{{ selo(p).texto }}</span>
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
.pr { display: flex; align-items: center; gap: 9px; min-width: 0; flex: none; color: inherit; text-decoration: none; border-radius: 8px; margin: 0 -4px; padding: 0 4px; }
.pr:hover { background: rgba(255, 255, 255, 0.08); }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; flex: 1; }
.nome { font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
small { font-size: 11px; opacity: 0.55; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.mais { margin-top: auto; }
.selo { flex: none; padding: 0 6px; border-radius: 999px; font-size: 10px; font-weight: 600; line-height: 16px; white-space: nowrap; }
.selo.aviso { background: rgba(255, 159, 10, 0.16); color: #ff9f0a; }
.selo.bom { background: rgba(48, 209, 88, 0.14); color: #30d158; }
.selo.ruim { background: rgba(255, 105, 97, 0.16); color: #ff6961; }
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
