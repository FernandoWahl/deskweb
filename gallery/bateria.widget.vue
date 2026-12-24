<widget>
{
  "name": "Bateria",
  "description": "Carga, tempo restante e se está na tomada",
  "icon": "battery.75percent",
  "open": "x-apple.systempreferences:com.apple.Battery-Settings.extension",
  "size": { "default": [1, 1], "min": [1, 1], "max": [2, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const power = computed(() => props.system && props.system.power)
const pct = computed(() => Math.round((power.value && power.value.percent) || 0))
const cor = computed(() => (power.value && power.value.charging ? '#30d158' : pct.value <= 20 ? '#ff6961' : pct.value <= 40 ? '#ffd60a' : '#f4f4f5'))
const R = 42
const C = 2 * Math.PI * R
const estado = computed(() => {
  const p = power.value
  if (!p) return ''
  if (p.charging) return 'Carregando'
  if (p.pluggedIn) return 'Na tomada'
  if (p.timeRemaining > 0) {
    const h = Math.floor(p.timeRemaining / 60)
    const m = Math.round(p.timeRemaining % 60)
    return h ? `${h} h ${m} min` : `${m} min`
  }
  return 'Na bateria'
})
</script>

<template>
  <div class="card">
    <template v-if="power && power.hasBattery">
      <svg viewBox="0 0 100 100" aria-hidden="true">
        <circle cx="50" cy="50" :r="R" class="fundo" />
        <circle cx="50" cy="50" :r="R" class="carga" :stroke="cor" :stroke-dasharray="C" :stroke-dashoffset="C * (1 - pct / 100)" />
      </svg>
      <div class="centro">
        <b>{{ pct }}<small>%</small></b>
        <span>{{ estado }}</span>
      </div>
    </template>
    <p v-else-if="power">Este computador não tem bateria.</p>
    <p v-else>Ligue Energia em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { position: relative; display: flex; align-items: center; justify-content: center; padding: 10px; }
svg { width: 100%; height: 100%; transform: rotate(-90deg); }
circle { fill: none; stroke-width: 7; }
.fundo { stroke: rgba(255, 255, 255, 0.12); }
.carga { stroke-linecap: round; transition: stroke-dashoffset 0.6s; }
.centro { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 2px; }
b { font-size: min(24cqh, 24cqw); font-weight: 300; line-height: 1; }
b small { font-size: 0.5em; opacity: 0.7; }
span { font-size: min(9cqh, 11px); opacity: 0.7; }
p { margin: 0; font-size: 12px; opacity: 0.7; text-align: center; }
</style>
