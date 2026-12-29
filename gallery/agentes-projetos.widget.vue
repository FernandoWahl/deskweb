<widget>
{
  "name": "Agentes: por projeto",
  "description": "As sessões dos agentes de IA juntas por projeto, com o que pede atenção primeiro",
  "icon": "folder",
  "size": { "default": [4, 3], "min": [2, 2], "max": [6, 8] },
  "options": {
    "agente": { "type": "choice", "label": "Agente", "default": "todos", "choices": [
      { "value": "todos", "label": "Todos" },
      { "value": "claude", "label": "Claude Code" },
      { "value": "codex", "label": "Codex" },
      { "value": "cursor", "label": "Cursor" },
      { "value": "agy", "label": "Antigravity" },
      { "value": "gemini", "label": "Gemini CLI" },
      { "value": "copilot", "label": "Copilot CLI" },
      { "value": "opencode", "label": "OpenCode" }
    ] },
    "projeto": { "type": "text", "label": "Projeto", "default": "",
      "help": "Nome da pasta ou apelido. Separe vários por vírgula. Vazio mostra todos." }
  },
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Os dados chegam do app em context.agents (Ajustes › Agentes).
// Do estado que mais pede atenção para o que menos pede. Com uma sessão só, o nome dele; com várias, a contagem.
const ESTADOS = [
  { id: 'waiting', um: 'esperando você', conta: (n) => `${n} esperando` },
  { id: 'working', um: 'trabalhando', conta: (n) => `${n} trabalhando` },
  { id: 'error', um: 'erro', conta: (n) => (n === 1 ? '1 erro' : `${n} erros`) },
  { id: 'done', um: 'terminou', conta: (n) => (n === 1 ? '1 terminou' : `${n} terminaram`) },
  { id: 'idle', um: 'parada', conta: (n) => (n === 1 ? '1 parada' : `${n} paradas`) },
]
const peso = (s) => ESTADOS.findIndex((e) => e.id === s.state)

const agora = ref(Date.now())
let relogio
onMounted(() => { relogio = setInterval(() => { agora.value = Date.now() }, 30 * 1000) })
onUnmounted(() => clearInterval(relogio))

const ligado = computed(() => Array.isArray(props.context?.agents))
// As sessões do agente e dos projetos escolhidos nas opções.
const agentes = computed(() => {
  const projetos = String(props.options.projeto || '').toLowerCase().split(',').map((p) => p.trim()).filter(Boolean)
  const agente = props.options.agente || 'todos'
  return (props.context?.agents ?? []).filter((s) => (agente === 'todos' || s.source === agente)
    && (!projetos.length || [s.project, s.folder].some((nome) => nome && projetos.includes(nome.toLowerCase()))))
})
const projetos = computed(() => {
  const grupos = new Map()
  for (const s of agentes.value) grupos.set(s.project, [...(grupos.get(s.project) ?? []), s])
  return [...grupos].map(([nome, lista]) => {
    // Quem mais pede atenção manda na cor, no tempo e no clique.
    const sessoes = [...lista].sort((a, b) => peso(a) - peso(b) || a.since - b.since)
    const partes = ESTADOS.map((e) => ({ e, n: sessoes.filter((s) => s.state === e.id).length })).filter(({ n }) => n)
    const estado = sessoes.length === 1 ? partes[0]?.e.um : partes.map(({ e, n }) => e.conta(n)).join(' · ')
    return { nome, primeira: sessoes[0], alvo: sessoes.find((s) => s.app), total: sessoes.length, estado }
  }).sort((a, b) => peso(a.primeira) - peso(b.primeira) || a.nome.localeCompare(b.nome))
})
const cabem = computed(() => Math.max(1, Math.floor(((props.size?.height ?? 300) - 50) / 48)))
// Sem lugar para todos, a última linha vira "e mais N".
const visiveis = computed(() => projetos.value.slice(0, projetos.value.length > cabem.value ? Math.max(1, cabem.value - 1) : cabem.value))
const sobra = computed(() => projetos.value.length - visiveis.value.length)

function duracao(desde) {
  const minutos = Math.max(0, Math.round((agora.value - desde) / 60000))
  if (minutos < 60) return minutos ? `${minutos} min` : ''
  return `${Math.floor(minutos / 60)} h${minutos % 60 ? ` ${minutos % 60} min` : ''}`
}

// Leva à sessão: a aba certa no iTerm, ou o app em que o agente roda (o script dos hooks informa). Antes do DeskWeb 0.35.1, só o app.
function abrir(sessao) {
  const api = window.deskweb
  if (!sessao || !sessao.app || !api) return
  if (typeof api.openAgent === 'function') api.openAgent(sessao.id)
  else if (typeof api.openApp === 'function') api.openApp(sessao.app)
}
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z" /></svg>
      <span class="titulo">Agentes por projeto</span>
      <span v-if="projetos.length" class="quando">{{ projetos.length }} {{ projetos.length === 1 ? 'projeto' : 'projetos' }}</span>
    </header>
    <p v-if="!ligado" class="vazio">Ligue a conexão local em Ajustes › Agentes e conecte o agente que você usa.</p>
    <p v-else-if="!projetos.length" class="vazio">Nenhum agente por aqui.</p>
    <ul v-else>
      <li v-for="p in visiveis" :key="p.nome" :class="[p.primeira.state, { link: p.alvo }]" @click="abrir(p.alvo)">
        <span class="ponto" />
        <div class="texto">
          <div class="linha">
            <b>{{ p.nome }}</b>
            <span v-if="p.total > 1" class="fonte">{{ p.total }} sessões</span>
            <span class="quando">{{ duracao(p.primeira.since) || 'agora' }}</span>
          </div>
          <span class="estado">{{ p.estado }}</span>
        </div>
      </li>
      <li v-if="sobra > 0" class="mais">e mais {{ sobra }}</li>
    </ul>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 6px; }
.link { cursor: pointer; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; min-width: 0; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.quando { font-size: 11px; opacity: 0.55; font-variant-numeric: tabular-nums; white-space: nowrap; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
.fonte { flex: none; font-size: 10px; padding: 1px 6px; border-radius: 5px; background: rgba(255, 255, 255, 0.1); opacity: 0.8; white-space: nowrap; }
.ponto { width: 8px; height: 8px; border-radius: 50%; flex: none; background: rgba(255, 255, 255, 0.4); }
.working .ponto { background: #64d2ff; box-shadow: 0 0 0 4px rgba(100, 210, 255, 0.2); }
.waiting .ponto { background: #ff9f0a; box-shadow: 0 0 0 4px rgba(255, 159, 10, 0.22); }
.done .ponto { background: #30d158; }
.error .ponto { background: #ff6961; }
.estado { font-size: 12px; opacity: 0.6; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.working .estado { color: #64d2ff; opacity: 1; }
.waiting .estado { color: #ff9f0a; opacity: 1; }
.done .estado { color: #30d158; opacity: 1; }
.error .estado { color: #ff6961; opacity: 1; }
ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; min-height: 0; overflow: hidden; }
li { display: flex; gap: 10px; align-items: flex-start; padding: 6px 0 6px 4px; border-top: 1px solid rgba(255, 255, 255, 0.06); min-width: 0; }
li .ponto { margin-top: 6px; }
.texto { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 1px; }
.linha { display: flex; align-items: center; gap: 6px; min-width: 0; }
.linha b { font-size: 14px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.linha .quando { margin-left: auto; }
.mais { font-size: 11px; opacity: 0.5; }
</style>
