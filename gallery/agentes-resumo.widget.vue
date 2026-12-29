<widget>
{
  "name": "Agentes: resumo",
  "description": "Quantos agentes de IA esperam você, trabalham ou pararam com erro",
  "icon": "sparkles.rectangle.stack",
  "size": { "default": [1, 1], "min": [1, 1], "max": [2, 1] },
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
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Os dados chegam do app em context.agents (Ajustes › Agentes de IA).
const ligado = computed(() => Array.isArray(props.context?.agents))
// As sessões do agente e dos projetos escolhidos nas opções.
const agentes = computed(() => {
  const projetos = String(props.options.projeto || '').toLowerCase().split(',').map((p) => p.trim()).filter(Boolean)
  const agente = props.options.agente || 'todos'
  return (props.context?.agents ?? []).filter((s) => (agente === 'todos' || s.source === agente)
    && (!projetos.length || [s.project, s.folder].some((nome) => nome && projetos.includes(nome.toLowerCase()))))
})
const conta = (estado) => agentes.value.filter((s) => s.state === estado).length
const esperando = computed(() => conta('waiting'))
const trabalhando = computed(() => conta('working'))
const erros = computed(() => conta('error'))

// O número grande é o que mais pede atenção: quem espera você; sem ninguém esperando, quem trabalha.
const destaque = computed(() => (esperando.value ? 'waiting' : trabalhando.value ? 'working' : 'nada'))
const numero = computed(() => (esperando.value || trabalhando.value))
const legenda = computed(() => {
  if (esperando.value) return 'esperando você'
  if (trabalhando.value) return 'trabalhando'
  return 'nenhum ativo'
})
const extra = computed(() => {
  const partes = []
  if (esperando.value && trabalhando.value) partes.push(`${trabalhando.value} trabalhando`)
  if (erros.value) partes.push(`${erros.value} ${erros.value === 1 ? 'erro' : 'erros'}`)
  return partes.join(' · ')
})
const largo = computed(() => (props.size?.cols ?? 1) >= 2)
// Um clique leva ao agente que mais pede atenção: quem espera você, depois quem trabalha, depois o que deu erro.
const alvo = computed(() => {
  const comApp = agentes.value.filter((s) => s.app)
  return ['waiting', 'working', 'error'].map((e) => comApp.find((s) => s.state === e)).find(Boolean) || comApp[0] || null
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
  <div class="card" :class="{ link: alvo }" @click="abrir(alvo)">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z" /></svg>
      <span class="titulo">Agentes</span>
    </header>
    <p v-if="!ligado" class="vazio">Ligue em Ajustes › Agentes de IA</p>
    <div v-else class="corpo" :class="{ largo }">
      <div class="principal">
        <span class="linha"><span class="ponto" :class="destaque" /><b>{{ numero }}</b></span>
        <small>{{ legenda }}</small>
      </div>
      <small v-if="extra" class="extra" :class="{ ruim: erros && !esperando && !trabalhando }">{{ extra }}</small>
    </div>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 6px; }
.card.link { cursor: pointer; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; min-width: 0; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.vazio { margin: auto 0; font-size: 11px; line-height: 1.35; opacity: 0.7; }
.corpo { flex: 1; display: flex; flex-direction: column; justify-content: flex-end; gap: 2px; min-width: 0; }
.corpo.largo { flex-direction: row; align-items: flex-end; justify-content: space-between; gap: 10px; }
.principal { display: flex; flex-direction: column; gap: 1px; min-width: 0; }
.linha { display: flex; align-items: center; gap: 7px; }
.linha b { font-size: min(34cqh, 40px); font-weight: 500; line-height: 1; font-variant-numeric: tabular-nums; }
.ponto { width: 9px; height: 9px; border-radius: 50%; flex: none; background: rgba(255, 255, 255, 0.35); }
.ponto.waiting { background: #ff9f0a; box-shadow: 0 0 0 4px rgba(255, 159, 10, 0.22); }
.ponto.working { background: #64d2ff; box-shadow: 0 0 0 4px rgba(100, 210, 255, 0.2); }
small { font-size: 11px; opacity: 0.6; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
small.ruim { color: #ff6961; opacity: 1; }
</style>
