<widget>
{
  "name": "Lembretes",
  "description": "Lembretes por fazer do app Lembretes, com os atrasados primeiro",
  "icon": "checklist",
  "open": "app:com.apple.reminders",
  "size": { "default": [3, 3], "min": [2, 2], "max": [4, 6] },
  "options": {
    "mostrar": { "type": "choice", "label": "Mostrar", "default": "todos", "choices": [
      { "value": "todos", "label": "Todos" },
      { "value": "prazo", "label": "Com prazo" },
      { "value": "hoje", "label": "Até hoje" }
    ] },
    "lista": { "type": "toggle", "label": "Mostrar a lista de cada lembrete", "default": true },
    "listas": { "type": "text", "label": "Listas", "placeholder": "Mercado, Trabalho", "group": "Filtro",
      "help": "Nomes separados por vírgula, como aparecem no app Lembretes. Vazio: todas." }
  },
  "platform": "mac",
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Lembretes chegam do app em context.reminders ({ access, items }): com prazo primeiro, do mais antigo.
// Precisa de Ajustes › Monitoramento › Lembretes ligado (o macOS pede permissão uma vez).
const agora = ref(Date.now())
let relogio
onMounted(() => { relogio = setInterval(() => { agora.value = Date.now() }, 60 * 1000) })
onUnmounted(() => clearInterval(relogio))

const DIA = 24 * 60 * 60 * 1000
const feed = computed(() => props.context?.reminders)

const aviso = computed(() => {
  const f = feed.value
  if (f === undefined) return 'Atualize o DeskWeb para ver os lembretes (versão 0.16 ou mais nova).'
  if (f === null) return 'Os lembretes só aparecem na página padrão do DeskWeb.'
  if (f.access === 'off') return 'Para ver seus lembretes, ligue Lembretes em Ajustes › Monitoramento.'
  if (f.access === 'pending') return 'Responda ao pedido de permissão do macOS para ver seus lembretes.'
  if (f.access === 'denied') return 'O macOS negou o acesso aos lembretes. Libere em Ajustes do Sistema › Privacidade e Segurança › Lembretes.'
  return ''
})

function inicioDoDia(ms) {
  const d = new Date(ms)
  d.setHours(0, 0, 0, 0)
  return d.getTime()
}

// Prazo só com dia vence no fim do dia; com hora, na hora.
const vence = (r) => (r.dueTime ? r.due : inicioDoDia(r.due) + DIA)
const atrasado = (r) => r.due != null && vence(r) <= agora.value

const filtro = computed(() => String(props.options.listas || '').split(',').map((l) => l.trim().toLowerCase()).filter(Boolean))

const itens = computed(() => {
  const f = feed.value
  if (!f || f.access !== 'granted') return []
  const amanha = inicioDoDia(agora.value) + DIA
  const modo = props.options.mostrar || 'todos'
  return (f.items || []).filter((r) => (!filtro.value.length || filtro.value.includes(String(r.list || '').toLowerCase()))
    && (modo === 'todos' || (r.due != null && (modo === 'prazo' || r.due < amanha))))
})
const atrasados = computed(() => itens.value.filter(atrasado).length)

const cabem = computed(() => Math.max(1, Math.floor(((props.size?.height ?? 300) - 40) / (props.options.lista === false ? 32 : 40))))
const visiveis = computed(() => itens.value.slice(0, cabem.value))
const escondidos = computed(() => itens.value.length - visiveis.value.length)

function prazo(r) {
  if (r.due == null) return ''
  const hoje = inicioDoDia(agora.value)
  const dia = inicioDoDia(r.due)
  const hora = r.dueTime
    ? new Date(r.due).toLocaleTimeString(props.format?.locale, { hour: '2-digit', minute: '2-digit', hourCycle: props.format?.hourCycle || undefined })
    : ''
  let nome
  if (dia === hoje) nome = 'hoje'
  else if (dia === hoje + DIA) nome = 'amanhã'
  else if (dia === hoje - DIA) nome = 'ontem'
  else nome = new Date(r.due).toLocaleDateString(props.format?.locale, { weekday: 'short', day: 'numeric', month: 'short' })
  return hora ? `${nome} ${hora}` : nome
}

// Como no app Lembretes: 1–4 alta (!!!), 5 média (!!), 6–9 baixa (!).
const prioridade = (p) => (!p ? '' : p <= 4 ? '!!!' : p === 5 ? '!!' : '!')
const detalhe = (r) => [prazo(r), props.options.lista !== false ? r.list : ''].filter(Boolean).join(' · ')
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 6.5l1.5 1.5L8 5.5M4 12.5l1.5 1.5L8 11.5M4 18.5l1.5 1.5L8 17.5M11 7h9M11 13h9M11 19h9" /></svg>
      <span class="titulo">Lembretes</span>
      <span v-if="!aviso && itens.length" class="quando">
        <b v-if="atrasados" class="atraso">{{ atrasados }} {{ atrasados === 1 ? 'atrasado' : 'atrasados' }}</b>
        <template v-else>{{ itens.length }} por fazer</template>
      </span>
    </header>

    <p v-if="aviso" class="vazio">{{ aviso }}</p>
    <p v-else-if="!itens.length" class="vazio">Nenhum lembrete por fazer.</p>

    <template v-else>
      <div v-for="r in visiveis" :key="r.id" class="lembrete" :class="{ atrasado: atrasado(r) }">
        <span class="bola" :style="{ borderColor: r.color || '#0a84ff' }"></span>
        <div class="texto">
          <span class="nome"><b v-if="prioridade(r.priority)" class="prioridade">{{ prioridade(r.priority) }}</b>{{ r.title }}</span>
          <small v-if="detalhe(r)">{{ detalhe(r) }}</small>
        </div>
      </div>
      <small v-if="escondidos > 0" class="mais">+{{ escondidos }} {{ escondidos === 1 ? 'lembrete' : 'lembretes' }}</small>
    </template>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 7px; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; }
.quando { font-size: 11px; opacity: 0.55; white-space: nowrap; }
.atraso { color: #ff6961; font-weight: 600; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
.lembrete { display: flex; align-items: center; gap: 9px; min-width: 0; flex: none; }
.bola { width: 12px; height: 12px; flex: none; border: 1.6px solid; border-radius: 50%; }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; flex: 1; }
.nome { font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.prioridade { color: #ff9f0a; margin-right: 4px; font-weight: 700; }
small { font-size: 11px; opacity: 0.55; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.atrasado small { color: #ff6961; opacity: 0.9; }
.mais { margin-top: auto; }
</style>
