<widget>
{
  "name": "Métrica do computador",
  "description": "Um número do Monitoramento, com barra",
  "icon": "gauge.with.dots.needle.33percent",
  "size": { "default": [2, 1], "min": [1, 1], "max": [4, 2] },
  "options": {
    "metrica": {
      "type": "choice",
      "label": "Métrica",
      "default": "cpu",
      "choices": [
        { "value": "cpu", "label": "CPU" },
        { "value": "memoria", "label": "Memória" },
        { "value": "disco", "label": "Disco" },
        { "value": "bateria", "label": "Bateria" }
      ]
    },
    "alerta": { "type": "number", "label": "Ficar vermelho acima de (%)", "default": 85, "min": 0, "max": 100, "step": 5 }
  },
  "network": false
}
</widget>

<script setup>
import { computed } from 'vue'

// `system` traz só os grupos ligados em Monitoramento (cpu, memory, disk, power, network...).
const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const leitura = computed(() => {
  const s = props.system || {}
  switch (props.options.metrica) {
    case 'cpu': return s.cpu && { nome: 'CPU', valor: s.cpu.usage }
    case 'memoria': return s.memory && { nome: 'Memória', valor: (s.memory.used / s.memory.total) * 100 }
    case 'disco': return s.disk && { nome: 'Disco', valor: (s.disk.used / s.disk.total) * 100 }
    case 'bateria': return s.power && s.power.hasBattery && { nome: 'Bateria', valor: s.power.percent }
    default: return null
  }
})
const alto = computed(() => leitura.value && leitura.value.valor > props.options.alerta)
</script>

<template>
  <div class="card" :class="{ alto }">
    <template v-if="leitura">
      <header>{{ leitura.nome }}</header>
      <b>{{ Math.round(leitura.valor) }}<small>%</small></b>
      <div class="barra"><i :style="{ width: `${Math.min(100, leitura.valor)}%` }" /></div>
    </template>
    <p v-else>Ligue esse grupo em Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 6px; }
header { font-size: 12px; opacity: 0.7; text-transform: uppercase; letter-spacing: 0.06em; }
b { font-size: min(40cqh, 24cqw); font-weight: 300; line-height: 1; font-variant-numeric: tabular-nums; }
b small { font-size: 0.45em; opacity: 0.7; }
.barra { height: 5px; border-radius: 3px; background: rgba(255, 255, 255, 0.12); overflow: hidden; }
.barra i { display: block; height: 100%; background: #0a84ff; transition: width 0.6s; }
.alto .barra i { background: #ff453a; }
.alto b { color: #ff8a80; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
