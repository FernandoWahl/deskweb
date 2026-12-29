<widget>
{
  "name": "Agentes: esperando você",
  "description": "Qual agente de IA espera sua resposta há mais tempo, e o que ele pediu",
  "icon": "hand.raised",
  "size": { "default": [3, 2], "min": [2, 1], "max": [6, 4] },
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
// Quem espera há mais tempo vem primeiro.
const esperando = computed(() => agentes.value.filter((s) => s.state === 'waiting').sort((a, b) => a.since - b.since))
const primeiro = computed(() => esperando.value[0] || null)
const trabalhando = computed(() => agentes.value.filter((s) => s.state === 'working').length)
const baixo = computed(() => (props.size?.rows ?? 2) < 2)
const linhas = computed(() => (baixo.value ? 1 : Math.max(2, Math.floor(((props.size?.height ?? 250) - 150) / 18))))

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
  <div class="card" :class="{ link: primeiro?.app, calmo: ligado && !primeiro }" @click="abrir(primeiro)">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z" /></svg>
      <span class="titulo">Esperando você</span>
      <span v-if="primeiro" class="quando">{{ duracao(primeiro.since) ? `há ${duracao(primeiro.since)}` : 'agora há pouco' }}</span>
    </header>
    <p v-if="!ligado" class="vazio">Ligue a conexão local em Ajustes › Agentes e conecte o agente que você usa.</p>
    <p v-else-if="!primeiro" class="vazio">Ninguém esperando você<template v-if="trabalhando"> · {{ trabalhando }} trabalhando</template></p>
    <template v-else>
      <div class="corpo waiting">
        <div class="linha">
          <span class="ponto" />
          <b>{{ primeiro.project }}</b>
          <span class="fonte">{{ FONTES[primeiro.source] || primeiro.source }}</span>
          <span v-if="baixo && esperando.length > 1" class="quando">+{{ esperando.length - 1 }}</span>
        </div>
        <span v-if="primeiro.detail" class="detalhe" :style="{ '-webkit-line-clamp': linhas }">{{ primeiro.detail }}</span>
      </div>
      <small v-if="!baixo && esperando.length > 1" class="mais">mais {{ esperando.length - 1 }} esperando</small>
    </template>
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
.corpo { flex: 1; min-height: 0; display: flex; flex-direction: column; justify-content: center; gap: 4px; overflow: hidden; }
.linha { flex: none; display: flex; align-items: center; gap: 9px; min-width: 0; padding-left: 4px; }
.linha b { font-size: clamp(17px, 16cqh, 34px); font-weight: 500; line-height: 1.2; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.detalhe { font-size: 13px; line-height: 1.35; opacity: 0.8; display: -webkit-box; -webkit-box-orient: vertical; overflow: hidden; overflow-wrap: anywhere; }
.ponto { width: 9px; height: 9px; border-radius: 50%; flex: none; background: #ff9f0a; box-shadow: 0 0 0 4px rgba(255, 159, 10, 0.22); }
.mais { flex: none; font-size: 12px; color: #ff9f0a; }
.calmo { opacity: 0.6; }
</style>
