<widget>
{
  "name": "Sol do dia",
  "description": "Nascer, pôr e quanto falta de luz hoje",
  "icon": "sunrise",
  "open": "app:com.apple.weather",
  "size": { "default": [2, 1], "min": [2, 1], "max": [4, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const agora = ref(new Date())
let timer
onMounted(() => { timer = setInterval(() => { agora.value = new Date() }, 60 * 1000) })
onUnmounted(() => clearInterval(timer))

const coordenada = computed(() => {
  const s = props.context && props.context.settings
  return s && Number.isFinite(s.latitude) ? { lat: s.latitude, lon: s.longitude } : null
})

// Algoritmo do NOAA (precisão de cerca de 1 minuto): nascer e pôr do sol para a data local.
function solDoDia(data, lat, lon) {
  const rad = Math.PI / 180
  const meioDia = Date.UTC(data.getFullYear(), data.getMonth(), data.getDate(), 12)
  const j = meioDia / 86400000 + 2440587.5 - 2451545.0
  const n = Math.round(j - lon / 360)
  const media = n - lon / 360
  const M = (357.5291 + 0.98560028 * media) % 360
  const C = 1.9148 * Math.sin(M * rad) + 0.02 * Math.sin(2 * M * rad) + 0.0003 * Math.sin(3 * M * rad)
  const lambda = (M + C + 180 + 102.9372) % 360
  const transito = 2451545.0 + media + 0.0053 * Math.sin(M * rad) - 0.0069 * Math.sin(2 * lambda * rad)
  const decl = Math.asin(Math.sin(lambda * rad) * Math.sin(23.4397 * rad))
  const cosH = (Math.sin(-0.833 * rad) - Math.sin(lat * rad) * Math.sin(decl)) / (Math.cos(lat * rad) * Math.cos(decl))
  if (cosH > 1 || cosH < -1) return null // sol da meia-noite ou noite polar
  const H = Math.acos(cosH) / rad / 360
  const paraData = (jd) => new Date((jd - 2440587.5) * 86400000)
  return { nascer: paraData(transito - H), por: paraData(transito + H) }
}

const sol = computed(() => coordenada.value && solDoDia(agora.value, coordenada.value.lat, coordenada.value.lon))
const progresso = computed(() => {
  if (!sol.value) return 0
  const { nascer, por } = sol.value
  return Math.min(1, Math.max(0, (agora.value - nascer) / (por - nascer)))
})
function duracao(ms) {
  const min = Math.max(0, Math.round(ms / 60000))
  return `${Math.floor(min / 60)} h ${String(min % 60).padStart(2, '0')}`
}
const legenda = computed(() => {
  if (!sol.value) return ''
  const { nascer, por } = sol.value
  if (agora.value < nascer) return `Nasce em ${duracao(nascer - agora.value)}`
  if (agora.value < por) return `${duracao(por - agora.value)} de luz`
  return `Dia de ${duracao(por - nascer)}`
})
const ponto = computed(() => {
  const a = Math.PI * (1 - progresso.value)
  return { x: 50 + 42 * Math.cos(a), y: 46 - 38 * Math.sin(a) }
})
</script>

<template>
  <div class="card">
    <template v-if="sol">
      <svg v-if="size.rows > 1" viewBox="0 0 100 50" aria-hidden="true">
        <path d="M8 46 A42 38 0 0 1 92 46" class="arco" />
        <line x1="2" y1="46" x2="98" y2="46" class="horizonte" />
        <circle :cx="ponto.x" :cy="ponto.y" r="4" class="sol" />
      </svg>
      <div class="horas">
        <div><small>Nascer</small><b>{{ format.time(sol.nascer) }}</b></div>
        <div class="meio">{{ legenda }}</div>
        <div class="fim"><small>Pôr</small><b>{{ format.time(sol.por) }}</b></div>
      </div>
      <div v-if="size.rows === 1" class="barra"><i :style="{ width: `${progresso * 100}%` }" /></div>
    </template>
    <p v-else-if="!coordenada">Escolha a cidade em Ajustes › Página padrão.</p>
    <p v-else>Hoje o sol não nasce ou não se põe aqui.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 8px; }
svg { width: 100%; flex: 1; min-height: 0; }
.arco { fill: none; stroke: rgba(255, 214, 10, 0.45); stroke-width: 1.2; stroke-dasharray: 2 2; }
.horizonte { stroke: rgba(255, 255, 255, 0.25); stroke-width: 0.6; }
.sol { fill: #ffd60a; }
.horas { display: flex; align-items: flex-end; justify-content: space-between; gap: 8px; }
.horas div { display: flex; flex-direction: column; }
.horas .fim { align-items: flex-end; }
small { font-size: 11px; opacity: 0.6; }
b { font-size: min(30cqh, 20px); font-weight: 400; font-variant-numeric: tabular-nums; }
.meio { font-size: 11px; opacity: 0.75; text-align: center; padding-bottom: 3px; }
.barra { height: 4px; border-radius: 2px; background: rgba(255, 255, 255, 0.12); overflow: hidden; }
.barra i { display: block; height: 100%; background: #ffd60a; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
