<widget>
{
  "name": "Pomodoro",
  "description": "Ciclos de foco e pausa que seguem o relógio, sem precisar clicar",
  "icon": "timer",
  "size": { "default": [2, 2], "min": [1, 1], "max": [3, 3] },
  "options": {
    "foco": { "type": "number", "label": "Foco", "unit": "min", "default": 25, "min": 5, "max": 90, "step": 5, "group": "Ciclo" },
    "pausa": { "type": "number", "label": "Pausa", "unit": "min", "default": 5, "min": 1, "max": 30, "step": 1, "group": "Ciclo" },
    "inicio": { "type": "text", "format": "time", "label": "Começar os ciclos às", "default": "09:00", "placeholder": "09:00", "group": "Horário" },
    "fim": { "type": "text", "format": "time", "label": "Parar às", "default": "18:00", "placeholder": "18:00", "group": "Horário" }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Sem cliques no papel de parede: os ciclos começam no horário escolhido e se repetem até o fim do expediente.
const agora = ref(new Date())
let timer
onMounted(() => { timer = setInterval(() => { agora.value = new Date() }, 1000) })
onUnmounted(() => clearInterval(timer))

const minutosDe = (texto, padrao) => {
  const m = /^(\d{1,2}):(\d{2})$/.exec(texto || '')
  return m ? Number(m[1]) * 60 + Number(m[2]) : padrao
}
const estado = computed(() => {
  const foco = Math.max(1, props.options.foco) * 60
  const pausa = Math.max(1, props.options.pausa) * 60
  const d = agora.value
  const s = d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds()
  const inicio = minutosDe(props.options.inicio, 540) * 60
  const fim = minutosDe(props.options.fim, 1080) * 60
  if (s < inicio || s >= fim) return { fase: 'fora', resta: 0, fracao: 0, ciclo: 0 }
  const decorrido = s - inicio
  const ciclo = Math.floor(decorrido / (foco + pausa))
  const dentro = decorrido % (foco + pausa)
  return dentro < foco
    ? { fase: 'foco', resta: foco - dentro, fracao: dentro / foco, ciclo: ciclo + 1 }
    : { fase: 'pausa', resta: foco + pausa - dentro, fracao: (dentro - foco) / pausa, ciclo: ciclo + 1 }
})
const tempo = computed(() => {
  const r = estado.value.resta
  return `${Math.floor(r / 60)}:${String(r % 60).padStart(2, '0')}`
})
const R = 42
const C = 2 * Math.PI * R
</script>

<template>
  <div class="card" :class="estado.fase">
    <svg viewBox="0 0 100 100" aria-hidden="true">
      <circle cx="50" cy="50" :r="R" class="fundo" />
      <circle cx="50" cy="50" :r="R" class="anel" :stroke-dasharray="C" :stroke-dashoffset="C * estado.fracao" />
    </svg>
    <div class="centro">
      <template v-if="estado.fase !== 'fora'">
        <b>{{ tempo }}</b>
        <span>{{ estado.fase === 'foco' ? 'Foco' : 'Pausa' }}<template v-if="size.rows > 1"> · ciclo {{ estado.ciclo }}</template></span>
      </template>
      <span v-else>Fora do horário<br>{{ options.inicio }}–{{ options.fim }}</span>
    </div>
  </div>
</template>

<style>
.card { position: relative; display: flex; align-items: center; justify-content: center; padding: 10px; }
svg { width: 100%; height: 100%; transform: rotate(-90deg); }
circle { fill: none; stroke-width: 6; }
.fundo { stroke: rgba(255, 255, 255, 0.1); }
.anel { stroke-linecap: round; transition: stroke-dashoffset 1s linear; }
.foco .anel { stroke: #ff6961; }
.pausa .anel { stroke: #30d158; }
.fora .anel { stroke: transparent; }
.centro { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; gap: 2px; }
b { font-size: min(22cqh, 22cqw); font-weight: 300; line-height: 1; font-variant-numeric: tabular-nums; }
span { font-size: min(9cqh, 12px); opacity: 0.75; }
</style>
