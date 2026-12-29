<widget>
{
  "name": "Agente em foco",
  "description": "Uma sessão em tamanho grande: o que ela faz, há quanto tempo, subagentes e tarefas",
  "icon": "scope",
  "size": { "default": [4, 2], "min": [2, 2], "max": [6, 4] },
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
      "help": "Nome da pasta ou apelido do projeto que você quer acompanhar. Vazio mostra a sessão que mais pede atenção." }
  },
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Os dados chegam do app em context.agents (Ajustes › Agentes).
const NOMES = { working: 'trabalhando', waiting: 'esperando você', done: 'terminou', error: 'erro', idle: 'parada' }
const FONTES = { claude: 'Claude Code', codex: 'Codex', cursor: 'Cursor', agy: 'Antigravity', gemini: 'Gemini CLI', copilot: 'Copilot CLI', opencode: 'OpenCode' }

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
// Uma sessão só: a que mais pede atenção e, entre iguais, a que mudou de estado por último.
const ORDEM = ['waiting', 'working', 'error', 'done', 'idle']
const sessao = computed(() => [...agentes.value].sort((a, b) => ORDEM.indexOf(a.state) - ORDEM.indexOf(b.state) || b.since - a.since)[0] || null)
const escolhido = computed(() => String(props.options.projeto || '').trim())
const linhas = computed(() => Math.max(1, Math.floor(((props.size?.height ?? 250) - 160) / 18)))

function duracao(desde) {
  const minutos = Math.max(0, Math.round((agora.value - desde) / 60000))
  if (minutos < 60) return minutos ? `${minutos} min` : ''
  return `${Math.floor(minutos / 60)} h${minutos % 60 ? ` ${minutos % 60} min` : ''}`
}
// "trabalhando há 12 min"
const estado = computed(() => {
  const tempo = duracao(sessao.value.since)
  return `${NOMES[sessao.value.state] || sessao.value.state} ${tempo ? `há ${tempo}` : 'agora há pouco'}`
})
// "2 subagentes · 3 de 5 tarefas"
const extras = computed(() => {
  const { subagents, tasks } = sessao.value
  return [
    subagents && `${subagents} ${subagents === 1 ? 'subagente' : 'subagentes'}`,
    tasks && `${tasks.done} de ${tasks.total} tarefas`,
  ].filter(Boolean).join(' · ')
})

// Leva à sessão: a aba certa no iTerm, ou o app em que o agente roda (o script dos hooks informa). Antes do DeskWeb 0.35.1, só o app.
function abrir(sessao) {
  const api = window.deskweb
  if (!sessao || !sessao.app || !api) return
  if (typeof api.openAgent === 'function') api.openAgent(sessao.id)
  else if (typeof api.openApp === 'function') api.openApp(sessao.app)
}
</script>

<template>
  <div class="card" :class="{ link: sessao?.app }" @click="abrir(sessao)">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z" /></svg>
      <span class="titulo">Agente em foco</span>
      <span v-if="sessao" class="fonte">{{ FONTES[sessao.source] || sessao.source }}</span>
    </header>
    <p v-if="!ligado" class="vazio">Ligue a conexão local em Ajustes › Agentes e conecte o agente que você usa.</p>
    <p v-else-if="!sessao" class="vazio">Nenhuma sessão agora<template v-if="escolhido"> em {{ escolhido }}</template>.</p>
    <div v-else class="corpo" :class="sessao.state">
      <div class="linha"><span class="ponto" /><b>{{ sessao.project }}</b></div>
      <span class="estado">{{ estado }}</span>
      <span v-if="sessao.detail" class="detalhe" :style="{ '-webkit-line-clamp': linhas }">{{ sessao.detail }}</span>
      <span v-if="extras" class="extras">{{ extras }}</span>
    </div>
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
.corpo { flex: 1; min-height: 0; display: flex; flex-direction: column; justify-content: center; gap: 4px; overflow: hidden; }
.linha { flex: none; display: flex; align-items: center; gap: 9px; min-width: 0; padding-left: 4px; }
.linha b { font-size: clamp(17px, 16cqh, 34px); font-weight: 500; line-height: 1.2; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.detalhe { font-size: 13px; line-height: 1.35; opacity: 0.8; display: -webkit-box; -webkit-box-orient: vertical; overflow: hidden; overflow-wrap: anywhere; }
.corpo .estado { flex: none; font-size: 14px; }
.extras { flex: none; font-size: 12px; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
</style>
