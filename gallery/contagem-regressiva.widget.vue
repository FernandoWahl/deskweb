<widget>
{
  "name": "Contagem regressiva",
  "description": "Dias, horas e minutos até uma data, com o quanto já passou",
  "icon": "hourglass",
  "size": { "default": [2, 1], "min": [2, 1], "max": [4, 2] },
  "options": {
    "titulo": { "type": "text", "label": "Título", "default": "Férias", "placeholder": "Viagem, lançamento…" },
    "data": { "type": "date", "label": "Data", "default": "2027-07-01" },
    "hora": { "type": "text", "format": "time", "label": "Hora", "default": "00:00", "placeholder": "09:00" },
    "inicio": { "type": "date", "label": "Contar a partir de", "default": "2026-12-01",
      "help": "Início da barra de progresso." }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const agora = ref(Date.now())
let timer
onMounted(() => { timer = setInterval(() => { agora.value = Date.now() }, 30 * 1000) })
onUnmounted(() => clearInterval(timer))

const alvo = computed(() => {
  const hora = /^\d{1,2}:\d{2}$/.test(props.options.hora || '') ? props.options.hora.padStart(5, '0') : '00:00'
  const d = new Date(`${props.options.data}T${hora}`)
  return Number.isNaN(d.getTime()) ? null : d.getTime()
})
const partes = computed(() => {
  if (alvo.value == null) return null
  const ms = Math.abs(alvo.value - agora.value)
  const min = Math.floor(ms / 60000)
  return { dias: Math.floor(min / 1440), horas: Math.floor((min % 1440) / 60), minutos: min % 60, passou: alvo.value <= agora.value }
})
const progresso = computed(() => {
  const inicio = new Date(`${props.options.inicio}T00:00`).getTime()
  if (!alvo.value || Number.isNaN(inicio) || inicio >= alvo.value) return null
  return Math.min(1, Math.max(0, (agora.value - inicio) / (alvo.value - inicio)))
})
const quando = computed(() => (alvo.value ? props.format.date(new Date(alvo.value), 'short') : ''))
</script>

<template>
  <div class="card">
    <template v-if="partes">
      <header><span>{{ options.titulo }}</span><small>{{ partes.passou ? 'foi em' : '' }} {{ quando }}</small></header>
      <div class="numeros">
        <div><b>{{ partes.dias }}</b><small>{{ partes.dias === 1 ? 'dia' : 'dias' }}</small></div>
        <div><b>{{ partes.horas }}</b><small>h</small></div>
        <div v-if="size.cols > 2 || partes.dias < 100"><b>{{ partes.minutos }}</b><small>min</small></div>
      </div>
      <div v-if="progresso != null && !partes.passou" class="barra"><i :style="{ width: `${progresso * 100}%` }" /></div>
    </template>
    <p v-else>Escolha a data em Opções.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 6px; }
header { display: flex; justify-content: space-between; align-items: baseline; gap: 8px; font-size: 12px; }
header span { font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
header small { opacity: 0.6; white-space: nowrap; }
.numeros { display: flex; gap: 14px; align-items: baseline; }
.numeros div { display: flex; align-items: baseline; gap: 3px; }
b { font-size: min(40cqh, 16cqw); font-weight: 300; line-height: 1; font-variant-numeric: tabular-nums; }
.numeros small { font-size: 12px; opacity: 0.65; }
.barra { height: 4px; border-radius: 2px; background: rgba(255, 255, 255, 0.12); overflow: hidden; }
.barra i { display: block; height: 100%; background: #bf5af2; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
