<widget>
{
  "name": "GitHub: Actions",
  "description": "A última execução das Actions em cada repositório, com quem rodou e a branch",
  "icon": "play.circle",
  "size": { "default": [4, 2], "min": [2, 2], "max": [4, 4] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "github", "group": "Conexão",
      "help": "Uma conta de Ajustes › Contas. Nenhuma: use o token abaixo." },
    "token": { "type": "text", "label": "Token", "placeholder": "ghp_… ou github_pat_…", "secret": true, "group": "Conexão",
      "help": "Token pessoal: clássico com o escopo repo, ou fine-grained com leitura de Actions e Metadata. Fica só neste widget. Vazio se usar uma conta." },
    "repositorios": { "type": "text", "label": "Repositórios", "placeholder": "acme/loja, acme/site", "group": "Exibição",
      "help": "dono/repositório, separados por vírgula. Vazio: os 6 em que você mexeu por último." },
    "branch": { "type": "text", "label": "Branch", "placeholder": "main", "group": "Exibição",
      "help": "Só as execuções desta branch. Vazio: todas." },
    "intervalo": { "type": "choice", "label": "Atualizar a cada", "default": "2", "group": "Exibição", "choices": [
      { "value": "1", "label": "1 min" },
      { "value": "2", "label": "2 min" },
      { "value": "5", "label": "5 min" },
      { "value": "10", "label": "10 min" }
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
const intervalo = () => Math.max(1, Number(props.options.intervalo) || 2) * 60 * 1000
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

const MAX_REPOSITORIOS = 6
const branch = () => String(props.options.branch || '').trim()
const chaveCache = () => `deskweb.github.actions.${acesso()}.${listaRepositorios().join(',')}.${branch()}`

// Situação da execução no GitHub → os mesmos estados dos widgets de pipeline.
function estado(run) {
  if (run.status !== 'completed') {
    if (run.status === 'in_progress') return 'run'
    if (run.status === 'waiting' || run.status === 'action_required') return 'manual'
    return 'pending'
  }
  const c = run.conclusion
  if (c === 'success') return 'ok'
  if (c === 'failure' || c === 'timed_out' || c === 'startup_failure') return 'fail'
  if (c === 'action_required') return 'manual'
  return 'skip'
}

// Sem lista nas opções: os repositórios em que você fez push por último.
async function repositorios() {
  const escolhidos = listaRepositorios().filter((r) => r.includes('/'))
  if (escolhidos.length) return escolhidos.slice(0, MAX_REPOSITORIOS)
  const lista = await pedir(`/user/repos?sort=pushed&per_page=${MAX_REPOSITORIOS}`)
  return (Array.isArray(lista) ? lista : []).map((r) => r.full_name).filter(Boolean)
}

async function ultimaExecucao(nome) {
  const filtro = branch() ? `&branch=${encodeURIComponent(branch())}` : ''
  const caminho = nome.split('/').map(encodeURIComponent).join('/')
  const d = await pedir(`/repos/${caminho}/actions/runs?per_page=1${filtro}`)
  const run = d && d.workflow_runs && d.workflow_runs[0]
  if (!run) return { id: nome, repositorio: nome.split('/').pop(), caminho: nome, vazio: true }
  return {
    id: nome,
    repositorio: nome.split('/').pop(),
    caminho: nome,
    estado: estado(run),
    fluxo: run.name || '',
    titulo: run.display_title || '',
    ref: run.head_branch || '',
    quem: run.actor ? run.actor.login : '',
    quando: run.updated_at || run.created_at,
    link: run.html_url || '',
  }
}

/** Execução no GitHub; sem ela (ou em dados guardados antes da 1.x), as Actions do repositório. */
// Endereço para os links: o da conta escolhida (Ajustes › Contas, só o endereço) ou o das opções.
const web = () => {
  const contas = window.deskweb && window.deskweb.accounts
  return semBarraNoFim(String((conta() && contas && contas[conta()]) || base()))
}
const linkDe = (r) => r.link || `${web()}/${r.caminho}/actions`

async function buscar() {
  const nomes = await repositorios()
  // Um repositório sem acesso ou apagado não derruba os outros.
  const resultados = await Promise.allSettled(nomes.map(ultimaExecucao))
  const falhas = resultados.filter((r) => r.status === 'rejected').map((r) => r.reason)
  // Problema da conexão (não de um repositório): todos falham do mesmo jeito, então vira a mensagem do widget.
  const geral = falhas.find((e) => e && ['recusado', 'limite', 'token', 'conta', 'versao'].includes(e.tipo))
  if (geral && falhas.length === resultados.length) throw geral
  const repos = resultados.map((r, i) => (r.status === 'fulfilled' ? r.value
    : { id: nomes[i], repositorio: nomes[i].split('/').pop(), caminho: nomes[i], erro: true }))
  return { repos }
}

watch(() => [props.options.url, props.options.token, props.options.conta, props.options.intervalo, props.options.repositorios, props.options.branch], () => {
  dados.value = null
  erro.value = ''
  void atualizar()
})

// Rodando e falhas primeiro; depois o mais recente.
const PESO = { run: 0, pending: 1, manual: 1, fail: 2, ok: 3, skip: 4 }
const linhas = computed(() => {
  if (!dados.value) return []
  return dados.value.repos.filter((r) => !r.vazio).slice().sort((a, b) => {
    const pa = a.erro ? 5 : PESO[a.estado] ?? 4
    const pb = b.erro ? 5 : PESO[b.estado] ?? 4
    if (pa !== pb) return pa - pb
    return String(b.quando || '').localeCompare(String(a.quando || ''))
  })
})

const largo = computed(() => props.size.cols >= 3)
const cabem = computed(() => Math.max(1, Math.floor((props.size.height - 56) / 36)))
const visiveis = computed(() => linhas.value.slice(0, cabem.value))
const escondidos = computed(() => linhas.value.length - visiveis.value.length)

const resumo = computed(() => {
  const conta = (e) => linhas.value.filter((r) => r.estado === e).length
  const partes = []
  if (conta('run')) partes.push(`${conta('run')} rodando`)
  if (conta('fail')) partes.push(`${conta('fail')} ${conta('fail') === 1 ? 'falhou' : 'falharam'}`)
  if (!partes.length && linhas.value.some((r) => !r.erro)) partes.push('tudo em dia')
  return partes.join(' · ')
})
const rodape = computed(() => {
  if (erro.value && dados.value) return 'sem conexão'
  return em.value ? ha(em.value) : ''
})

function detalhe(r) {
  if (r.erro) return 'sem acesso ao repositório'
  return [largo.value ? r.fluxo : '', r.ref, r.quem, ha(r.quando)].filter(Boolean).join(' · ')
}
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9" /><path d="M10 8.5l5 3.5-5 3.5z" /></svg>
      <span class="titulo">Actions</span>
      <span class="quando" :class="{ aviso: erro && dados }">{{ resumo }}<template v-if="largo && rodape"> · {{ rodape }}</template></span>
    </header>

    <p v-if="!dados" class="vazio">{{ erro || 'Buscando no GitHub…' }}</p>
    <p v-else-if="!linhas.length" class="vazio">Nenhuma execução das Actions nesses repositórios.</p>

    <template v-else>
      <a v-for="r in visiveis" :key="r.id" class="run" :href="linkDe(r)" target="_blank">
        <svg v-if="!r.erro" class="estado" :class="r.estado" viewBox="0 0 24 24" role="img" :aria-label="NOMES_ESTADO[r.estado]"><circle cx="12" cy="12" r="9" /><path v-if="MARCAS[r.estado]" :d="MARCAS[r.estado]" /></svg>
        <svg v-else class="estado sem" viewBox="0 0 24 24" role="img" aria-label="sem acesso"><circle cx="12" cy="12" r="9" /></svg>
        <div class="texto">
          <span class="nome">{{ r.repositorio }}<span v-if="largo && r.titulo" class="sub"> · {{ r.titulo }}</span></span>
          <small>{{ detalhe(r) }}</small>
        </div>
      </a>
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
.run { display: flex; align-items: center; gap: 9px; min-width: 0; flex: none; color: inherit; text-decoration: none; border-radius: 8px; margin: 0 -4px; padding-left: 4px; padding-right: 4px; }
a.run:hover { background: rgba(255, 255, 255, 0.08); }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; flex: 1; }
.nome { font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.sub { opacity: 0.6; }
small { font-size: 11px; opacity: 0.55; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.mais { margin-top: auto; }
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
