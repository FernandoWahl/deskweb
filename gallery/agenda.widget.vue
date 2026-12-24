<widget>
{
  "name": "Agenda",
  "description": "Seus próximos eventos, dos calendários que você já usa (iCloud, Google, Outlook…)",
  "icon": "calendar.day.timeline.left",
  "open": "app:com.apple.iCal",
  "size": { "default": [3, 3], "min": [2, 2], "max": [4, 6] },
  "options": {
    "dias": { "type": "choice", "label": "Mostrar", "default": "amanha", "choices": [
      { "value": "hoje", "label": "Hoje" },
      { "value": "amanha", "label": "Hoje e amanhã" },
      { "value": "semana", "label": "7 dias" }
    ] },
    "diaInteiro": { "type": "toggle", "label": "Eventos de dia inteiro", "default": true },
    "local": { "type": "toggle", "label": "Mostrar o local", "default": false },
    "calendarios": { "type": "text", "label": "Calendários", "placeholder": "Trabalho, Casa", "group": "Filtro",
      "help": "Nomes separados por vírgula, como aparecem no app Calendário. Vazio: todos." }
  },
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Eventos chegam do app em context.calendar ({ access, events }), já ordenados, de hoje até 7 dias à frente.
// Precisa de Ajustes › Monitoramento › Calendários ligado (o macOS pede permissão uma vez).
const agora = ref(Date.now())
let relogio
onMounted(() => { relogio = setInterval(() => { agora.value = Date.now() }, 30 * 1000) })
onUnmounted(() => clearInterval(relogio))

const DIA = 24 * 60 * 60 * 1000
const QUANTOS_DIAS = { hoje: 1, amanha: 2, semana: 7 }
const feed = computed(() => props.context?.calendar)

const aviso = computed(() => {
  const f = feed.value
  if (f === undefined) return 'Atualize o DeskWeb para ver a agenda (versão 0.16 ou mais nova).'
  if (f === null) return 'A agenda só aparece na página padrão do DeskWeb.'
  if (f.access === 'off') return 'Para ver seus eventos, ligue Calendários em Ajustes › Monitoramento.'
  if (f.access === 'pending') return 'Responda ao pedido de permissão do macOS para ver seus eventos.'
  if (f.access === 'denied') return 'O macOS negou o acesso aos calendários. Libere em Ajustes do Sistema › Privacidade e Segurança › Calendários.'
  return ''
})

function inicioDoDia(ms) {
  const d = new Date(ms)
  d.setHours(0, 0, 0, 0)
  return d.getTime()
}

const filtro = computed(() => String(props.options.calendarios || '').split(',').map((c) => c.trim().toLowerCase()).filter(Boolean))

const eventos = computed(() => {
  const f = feed.value
  if (!f || f.access !== 'granted') return []
  const hoje = inicioDoDia(agora.value)
  const fim = hoje + (QUANTOS_DIAS[props.options.dias] || 2) * DIA
  return (f.events || []).filter((e) => e.end > agora.value && e.start < fim
    && (props.options.diaInteiro !== false || !e.allDay)
    && (!filtro.value.length || filtro.value.includes(String(e.calendar || '').toLowerCase())))
})

// Agrupa por dia; um evento de vários dias aparece no dia em que está agora (ou no primeiro).
const dias = computed(() => {
  const hoje = inicioDoDia(agora.value)
  const grupos = new Map()
  for (const e of eventos.value) {
    const dia = Math.max(inicioDoDia(e.start), hoje)
    if (!grupos.has(dia)) grupos.set(dia, [])
    grupos.get(dia).push(e)
  }
  return [...grupos.entries()].map(([dia, itens]) => ({ dia, nome: nomeDoDia(dia, hoje), itens }))
})

function nomeDoDia(dia, hoje) {
  if (dia === hoje) return 'Hoje'
  if (dia === hoje + DIA) return 'Amanhã'
  return new Date(dia).toLocaleDateString(props.format?.locale, { weekday: 'long', day: 'numeric', month: 'short' })
}

// Cabe um evento a cada 40 px (52 com local), tirando o cabeçalho; cada título de dia ocupa meia linha.
const alto = computed(() => (props.options.local ? 52 : 40))
const visiveis = computed(() => {
  let linhas = Math.max(1, Math.floor(((props.size?.height ?? 300) - 40) / alto.value))
  const mostrarDias = dias.value.length > 1 || (dias.value[0] && dias.value[0].nome !== 'Hoje')
  const saida = []
  for (const d of dias.value) {
    if (mostrarDias) linhas -= 0.5
    if (linhas < 1) break
    const itens = d.itens.slice(0, Math.floor(linhas))
    linhas -= itens.length
    saida.push({ ...d, itens, titulo: mostrarDias })
  }
  return saida
})
const escondidos = computed(() => eventos.value.length - visiveis.value.reduce((n, d) => n + d.itens.length, 0))
const deHoje = computed(() => dias.value.find((d) => d.nome === 'Hoje')?.itens.length || 0)

const hora = (ms) => new Date(ms).toLocaleTimeString(props.format?.locale, {
  hour: '2-digit', minute: '2-digit', hourCycle: props.format?.hourCycle || undefined,
})

function quando(e) {
  if (e.allDay) return 'dia todo'
  if (e.start <= agora.value) return `até ${hora(e.end)}`
  return hora(e.start)
}

function selo(e) {
  if (e.allDay) return null
  if (e.start <= agora.value) return { texto: 'agora', tipo: 'agora' }
  const minutos = Math.ceil((e.start - agora.value) / 60000)
  if (minutos <= 60) return { texto: `em ${minutos} min`, tipo: 'logo' }
  return null
}
</script>

<template>
  <div class="card">
    <header>
      <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><rect x="3.5" y="5" width="17" height="15" rx="2.5" /><path d="M3.5 10h17M8 3v4M16 3v4" /></svg>
      <span class="titulo">Agenda</span>
      <span v-if="!aviso && deHoje" class="quando">{{ deHoje }} hoje</span>
    </header>

    <p v-if="aviso" class="vazio">{{ aviso }}</p>
    <p v-else-if="!eventos.length" class="vazio">{{ props.options.dias === 'hoje' ? 'Nada mais na agenda hoje.' : 'Nada na agenda nos próximos dias.' }}</p>

    <template v-else>
      <template v-for="d in visiveis" :key="d.dia">
        <span v-if="d.titulo" class="dia">{{ d.nome }}</span>
        <div v-for="e in d.itens" :key="`${e.id}-${e.start}`" class="evento" :class="{ passando: selo(e)?.tipo === 'agora' }">
          <span class="barra" :style="{ background: e.color || '#0a84ff' }"></span>
          <div class="texto">
            <span class="nome">{{ e.title }}</span>
            <small>{{ quando(e) }}<template v-if="props.options.local && e.location"> · {{ e.location }}</template></small>
          </div>
          <a v-if="e.meeting && selo(e)" class="selo entrar" :href="e.meeting" target="_blank" title="Entrar na chamada">Entrar</a>
          <span v-else-if="selo(e)" class="selo" :class="selo(e).tipo">{{ selo(e).texto }}</span>
          <a v-else-if="e.meeting" class="video" :href="e.meeting" target="_blank" title="Entrar na chamada" aria-label="Entrar na chamada"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="7" width="12" height="10" rx="2" /><path d="M15 11l6-3v8l-6-3" /></svg></a>
        </div>
      </template>
      <small v-if="escondidos > 0" class="mais">+{{ escondidos }} {{ escondidos === 1 ? 'evento' : 'eventos' }}</small>
    </template>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 7px; }
header { display: flex; align-items: center; gap: 7px; flex: none; font-size: 12px; }
.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; opacity: 0.62; }
.titulo { flex: 1; font-weight: 600; opacity: 0.62; white-space: nowrap; }
.quando { font-size: 11px; opacity: 0.55; white-space: nowrap; }
.vazio { margin: auto 0; font-size: 12px; line-height: 1.4; opacity: 0.7; }
.dia { flex: none; font-size: 10px; font-weight: 600; letter-spacing: 0.06em; text-transform: uppercase; opacity: 0.45; margin-top: 2px; }
.evento { display: flex; align-items: center; gap: 9px; min-width: 0; flex: none; }
.barra { width: 3px; align-self: stretch; border-radius: 2px; flex: none; }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; flex: 1; }
.nome { font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.passando .nome { font-weight: 600; }
small { font-size: 11px; opacity: 0.55; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; font-variant-numeric: tabular-nums; }
.mais { margin-top: auto; }
.selo { flex: none; padding: 0 6px; border-radius: 999px; font-size: 10px; font-weight: 600; line-height: 16px; white-space: nowrap; }
.selo.agora { background: rgba(48, 209, 88, 0.16); color: #30d158; }
.selo.logo { background: rgba(255, 159, 10, 0.16); color: #ff9f0a; }
.selo.entrar { background: #30d158; color: #06210f; text-decoration: none; }
.selo.entrar:hover { filter: brightness(1.1); }
.video { flex: none; display: grid; place-items: center; width: 22px; height: 22px; border-radius: 6px; color: rgba(255, 255, 255, 0.7); }
.video:hover { background: rgba(255, 255, 255, 0.12); color: #fff; }
.video svg { width: 15px; height: 15px; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linejoin: round; }
</style>
