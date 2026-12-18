<widget>
{
  "name": "Relógio",
  "description": "Hora e data, no formato escolhido em Ajustes › Idioma",
  "icon": "clock",
  "open": "app:com.apple.clock",
  "size": { "default": [2, 1], "min": [2, 1], "max": [6, 3] },
  "options": {
    "segundos": { "type": "toggle", "label": "Mostrar os segundos", "default": false },
    "data": { "type": "toggle", "label": "Mostrar a data", "default": true,
      "help": "Aparece com 2 linhas de altura ou 3 colunas de largura." }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onUnmounted, ref } from 'vue'

// A hora cresce com o tamanho do widget; a data aparece a partir de 2 linhas ou em widget largo.
const props = defineProps(['size', 'options', 'system', 'context', 'format'])
const agora = ref(new Date())
const timer = setInterval(() => (agora.value = new Date()), 1000)
onUnmounted(() => clearInterval(timer))

const hora = computed(() => {
  if (!props.options.segundos) return props.format.timeParts(agora.value)
  // Com segundos: o AM/PM continua à parte, menor.
  const { period } = props.format.timeParts(agora.value)
  const texto = props.format.time(agora.value, { seconds: true })
  return { time: period ? texto.replace(period, '').trim() : texto, period }
})
const data = computed(() => {
  const texto = props.format.date(agora.value, 'long')
  return texto.charAt(0).toUpperCase() + texto.slice(1)
})
const mostrarData = computed(() => props.options.data !== false && (props.size.rows >= 2 || props.size.cols >= 3))
</script>

<template>
  <div class="card relogio" :class="{ segundos: options.segundos }">
    <div class="hora">{{ hora.time }}<small v-if="hora.period" class="periodo">{{ hora.period }}</small></div>
    <div v-if="mostrarData" class="data">{{ data }}</div>
  </div>
</template>

<style>
.relogio { display: flex; flex-direction: column; justify-content: center; align-items: center; gap: 2cqh; text-align: center; }
.hora { font-size: min(58cqh, 30cqw); font-weight: 200; letter-spacing: -0.03em; line-height: 1; font-variant-numeric: tabular-nums; }
.segundos .hora { font-size: min(58cqh, 21cqw); }
.data { font-size: clamp(11px, min(10cqh, 6cqw), 22px); color: rgba(255, 255, 255, 0.7); }
/* AM/PM do relógio de 12 h: menor, ao lado da hora. */
.periodo { font-size: 0.32em; margin-left: 0.18em; letter-spacing: 0.02em; font-weight: 400; opacity: 0.8; }
</style>
