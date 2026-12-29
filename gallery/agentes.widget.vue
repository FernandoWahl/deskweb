<widget>
{
  "name": "Agentes",
  "description": "O que cada sessão do Claude Code, do Codex, do Cursor, do OpenCode e de outros agentes está fazendo agora",
  "icon": "sparkles",
  "size": { "default": [4, 4], "min": [2, 2], "max": [6, 8] },
  "options": {
    "mostrar": { "type": "choice", "label": "Mostrar", "default": "todas", "choices": [
      { "value": "todas", "label": "Todas as sessões" },
      { "value": "ativas", "label": "Só as que trabalham ou esperam você" }
    ] },
    "detalhe": { "type": "toggle", "label": "Mostrar o que está fazendo", "default": true },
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

// Os dados chegam do app em context.agents (Ajustes › Agentes de IA), já em ordem: quem espera você primeiro.
// Sem internet: o app recebe os eventos dos agentes conectados neste computador.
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
const sessoes = computed(() => (
  props.options.mostrar === 'ativas' ? agentes.value.filter((s) => s.state === 'working' || s.state === 'waiting') : agentes.value))
const esperando = computed(() => sessoes.value.filter((s) => s.state === 'waiting').length)
const cabem = computed(() => Math.max(1, Math.floor(((props.size?.height ?? 300) - 44) / (props.options.detalhe === false ? 40 : 58))))
const visiveis = computed(() => sessoes.value.slice(0, cabem.value))
const sobra = computed(() => sessoes.value.length - visiveis.value.length)
const estreito = computed(() => (props.size?.cols ?? 4) < 3)

// Trabalhando ou esperando: há quanto tempo está assim ("6 min"). Terminou, erro ou parada: quando foi ("há 3 min").
function tempo(sessao) {
  const minutos = Math.max(0, Math.round((agora.value - sessao.since) / 60000))
  const ativa = sessao.state === 'working' || sessao.state === 'waiting'
  if (minutos < 1) return ativa ? 'agora' : 'agora há pouco'
  const texto = minutos < 60 ? `${minutos} min` : `${Math.floor(minutos / 60)} h${minutos % 60 ? ` ${minutos % 60} min` : ''}`
  return ativa ? texto : `há ${texto}`
}
// "trabalhando · 2 subagentes · 3 de 7 tarefas"
const estado = (s) => [
  NOMES[s.state] || s.state,
  s.subagents && `${s.subagents} ${s.subagents === 1 ? 'subagente' : 'subagentes'}`,
  s.tasks && `${s.tasks.done} de ${s.tasks.total} tarefas`,
].filter(Boolean).join(' · ')
const fonte = (s) => FONTES[s.source] || s.source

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
      <span class="titulo">Agentes</span>
      <span v-if="esperando" class="pede">{{ esperando }} {{ esperando === 1 ? 'espera você' : 'esperam você' }}</span>
      <span v-else-if="sessoes.length" class="quando">{{ sessoes.length }} {{ sessoes.length === 1 ? 'sessão' : 'sessões' }}</span>
    </header>

    <p v-if="!ligado" class="vazio">Ligue a conexão local em Ajustes › Agentes de IA e instale os hooks do agente que você usa.</p>
    <p v-else-if="!sessoes.length" class="vazio">Nenhum agente {{ props.options.mostrar === 'ativas' ? 'trabalhando agora' : 'por aqui' }}.</p>

    <ul v-else>
      <li v-for="s in visiveis" :key="s.id" :class="[s.state, { link: s.app }]" @click="abrir(s)">
        <span class="ponto" />
        <div class="texto">
          <div class="linha">
            <svg v-if="s.pinned" class="pino" viewBox="0 0 24 24" role="img" aria-label="Fixado"><path d="M9 3h6l-1 6 4 4H6l4-4zM12 13v8" /></svg>
            <b>{{ s.project }}</b>
            <span v-if="!estreito" class="fonte">{{ fonte(s) }}</span>
            <span class="tempo">{{ tempo(s) }}</span>
          </div>
          <span class="estado">{{ estado(s) }}</span>
          <span v-if="props.options.detalhe !== false && s.detail" class="detalhe">{{ s.detail }}</span>
        </div>
      </li>
      <li v-if="sobra > 0" class="mais">e mais {{ sobra }}</li>
    </ul>
  </div>
</template>

<style>
li.link { cursor: pointer; }
.card { display: flex; flex-direction: column; gap: 6px; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; min-width: 0; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.quando { font-size: 11px; opacity: 0.55; white-space: nowrap; }
.pede { font-size: 11px; color: #ff9f0a; white-space: nowrap; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; min-height: 0; overflow: hidden; }
li { display: flex; gap: 10px; align-items: flex-start; padding: 7px 0; border-top: 1px solid rgba(255, 255, 255, 0.06); min-width: 0; }
.ponto { width: 8px; height: 8px; border-radius: 50%; flex: none; margin-top: 5px; background: rgba(255, 255, 255, 0.4); }
.working .ponto { background: #64d2ff; box-shadow: 0 0 0 4px rgba(100, 210, 255, 0.2); }
.waiting .ponto { background: #ff9f0a; box-shadow: 0 0 0 4px rgba(255, 159, 10, 0.22); }
.done .ponto { background: #30d158; }
.error .ponto { background: #ff6961; }
.texto { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 1px; }
.linha { display: flex; align-items: center; gap: 6px; min-width: 0; }
.linha b { font-size: 14px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.pino { width: 11px; height: 11px; flex: none; fill: currentColor; stroke: currentColor; stroke-width: 1.8; stroke-linejoin: round; opacity: 0.55; }
.fonte { font-size: 10px; padding: 1px 6px; border-radius: 5px; background: rgba(255, 255, 255, 0.1); opacity: 0.8; white-space: nowrap; }
.tempo { margin-left: auto; font-size: 11px; opacity: 0.5; font-variant-numeric: tabular-nums; white-space: nowrap; }
.estado { font-size: 12px; opacity: 0.6; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.working .estado { color: #64d2ff; opacity: 1; }
.waiting .estado { color: #ff9f0a; opacity: 1; }
.done .estado { color: #30d158; opacity: 1; }
.error .estado { color: #ff6961; opacity: 1; }
.detalhe { font-size: 12px; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.mais { font-size: 11px; opacity: 0.5; border-top: 1px solid rgba(255, 255, 255, 0.06); }
</style>
