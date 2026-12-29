<widget>
{
  "name": "Avisos na mesa",
  "description": "Avisos que seus scripts, o n8n, o ntfy e agentes de IA mandam ao DeskWeb (não lê e-mail)",
  "icon": "bell.badge",
  "size": { "default": [4, 3], "min": [2, 2], "max": [6, 8] },
  "options": {
    "origem": { "type": "toggle", "label": "Mostrar quem mandou", "default": true,
      "help": "O script, fluxo do n8n ou agente que mandou o aviso." },
    "nivel": { "type": "choice", "label": "Mostrar", "default": "todos", "choices": [
      { "value": "todos", "label": "Todos os avisos" },
      { "value": "importantes", "label": "Só alertas e erros" }
    ] }
  },
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Avisos (não é e-mail): chegam do app em context.inbox (POST /v1/cards ou MCP), mais recentes primeiro.
// Cards com prazo somem sozinhos; o filtro de vencidos aqui só evita mostrar um card no minuto entre a hora e a limpeza do app.
const agora = ref(Date.now())
let relogio
onMounted(() => { relogio = setInterval(() => { agora.value = Date.now() }, 30 * 1000) })
onUnmounted(() => clearInterval(relogio))

const ligado = computed(() => Array.isArray(props.context?.inbox))
const cards = computed(() => (props.context?.inbox ?? [])
  .filter((c) => !c.expires || c.expires > agora.value)
  .filter((c) => props.options.nivel !== 'importantes' || c.level === 'warning' || c.level === 'error' || (c.buttons && !c.answer)))
const altura = (c) => (props.options.origem === false ? 50 : 64) + (c.progress != null ? 10 : 0) + (c.buttons ? 32 : 0)
const visiveis = computed(() => {
  let livre = (props.size?.height ?? 240) - 40
  const corte = cards.value.findIndex((c) => (livre -= altura(c)) < 0)
  return corte < 0 ? cards.value : cards.value.slice(0, Math.max(1, corte))
})
const sobra = computed(() => cards.value.length - visiveis.value.length)

// Clique num botão: o agente que perguntou recebe a resposta, e o app a devolve em c.answer.
function responder(id, resposta) {
  const api = window.deskweb
  if (api && typeof api.answer === 'function') api.answer(id, resposta)
}

function hora(ms) {
  const minutos = Math.round((agora.value - ms) / 60000)
  if (minutos < 1) return 'agora'
  if (minutos < 60) return `${minutos} min`
  const data = new Date(ms)
  const hoje = new Date(agora.value).toDateString() === data.toDateString()
  return hoje
    ? data.toLocaleTimeString(props.format?.locale, { hour: '2-digit', minute: '2-digit', hourCycle: props.format?.hourCycle || undefined })
    : data.toLocaleDateString(props.format?.locale, { day: 'numeric', month: 'short' })
}
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z" /><path d="M10 20.5a2 2 0 0 0 4 0" /></svg>
      <span class="titulo">Avisos</span>
      <span v-if="cards.length" class="quando">{{ cards.length }} {{ cards.length === 1 ? 'aviso' : 'avisos' }}</span>
    </header>

    <p v-if="!ligado" class="vazio">Mostra avisos que seus scripts, o n8n e agentes de IA mandam ao DeskWeb. Não é e-mail. Para receber, ligue a conexão local em Ajustes › Agentes de IA ou assine tópicos do ntfy em Ajustes › Contas.</p>
    <p v-else-if="!cards.length" class="vazio">Nenhum aviso agora.</p>

    <ul v-else>
      <li v-for="c in visiveis" :key="c.id" :class="c.level">
        <div class="linha"><a v-if="c.url" class="titulo-link" :href="c.url" target="_blank"><b>{{ c.title }}</b></a><b v-else>{{ c.title }}</b><span class="tempo">{{ hora(c.updated) }}</span></div>
        <span v-if="c.text" class="texto">{{ c.text }}</span>
        <div v-if="c.progress != null" class="barra" role="progressbar" :aria-valuenow="c.progress" aria-valuemin="0" aria-valuemax="100" :aria-label="c.title"><span :style="{ width: `${c.progress}%` }" /></div>
        <span v-if="c.answer" class="resposta">Você respondeu: {{ c.answer }}</span>
        <div v-else-if="c.buttons" class="botoes"><button v-for="b in c.buttons" :key="b" type="button" @click="responder(c.id, b)">{{ b }}</button></div>
        <span v-if="props.options.origem !== false && c.source" class="origem">{{ c.source }}</span>
      </li>
      <li v-if="sobra > 0" class="mais">e mais {{ sobra }}</li>
    </ul>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 8px; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; min-width: 0; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.quando { font-size: 11px; opacity: 0.55; white-space: nowrap; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 6px; min-height: 0; overflow: hidden; }
li { display: flex; flex-direction: column; gap: 2px; padding: 7px 10px; border-radius: 10px; background: rgba(255, 255, 255, 0.05); border-left: 3px solid #64d2ff; min-width: 0; }
li.ok { border-left-color: #30d158; }
li.warning { border-left-color: #ff9f0a; }
li.error { border-left-color: #ff6961; }
.linha { display: flex; gap: 6px; align-items: baseline; min-width: 0; }
.linha b { flex: 1; font-size: 13px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.tempo { font-size: 11px; opacity: 0.5; font-variant-numeric: tabular-nums; white-space: nowrap; }
.texto { font-size: 12px; opacity: 0.68; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.barra { height: 4px; margin: 3px 0; border-radius: 2px; background: rgba(255, 255, 255, 0.14); overflow: hidden; flex: none; }
.barra span { display: block; height: 100%; border-radius: 2px; background: #64d2ff; }
.ok .barra span { background: #30d158; }
.warning .barra span { background: #ff9f0a; }
.error .barra span { background: #ff6961; }
.botoes { display: flex; gap: 6px; margin: 4px 0 2px; min-width: 0; }
.botoes button { min-width: 0; padding: 4px 12px; border: 0; border-radius: 7px; background: rgba(255, 255, 255, 0.14); color: inherit; font: inherit; font-size: 12px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; cursor: pointer; }
.botoes button:hover { background: rgba(255, 255, 255, 0.24); }
.resposta { font-size: 12px; color: #30d158; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.origem { font-size: 10px; opacity: 0.45; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.titulo-link { color: inherit; text-decoration: none; min-width: 0; overflow: hidden; text-overflow: ellipsis; }
.titulo-link:hover { text-decoration: underline; }
li.mais { background: none; border: 0; padding: 0 2px; font-size: 11px; opacity: 0.5; }
</style>
