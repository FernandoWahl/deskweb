<widget>
{
  "name": "Contador de dias",
  "description": "Quantos dias faltam (ou passaram) para uma data",
  "icon": "calendar",
  "size": { "default": [2, 1], "min": [2, 1], "max": [4, 2] },
  "options": {
    "titulo": { "type": "text", "label": "Título", "default": "Férias" },
    "data": { "type": "date", "label": "Data", "default": "2027-01-15" },
    "cor": { "type": "color", "label": "Cor do número", "default": "#ffffff" }
  },
  "network": false
}
</widget>

<script setup>
import { computed } from 'vue'

// size: colunas, linhas e px · options: o que se escolhe nos Ajustes
// system: dados do Monitoramento · context: tela, ajustes e clima
const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const dias = computed(() => {
  const alvo = new Date(`${props.options.data}T00:00:00`)
  if (Number.isNaN(alvo.getTime())) return null
  const hoje = new Date()
  hoje.setHours(0, 0, 0, 0)
  return Math.round((alvo - hoje) / 864e5)
})
const legenda = computed(() => {
  if (dias.value === null) return 'Escolha a data nas Opções'
  if (dias.value === 0) return `${props.options.titulo} é hoje`
  return dias.value > 0 ? `para ${props.options.titulo}` : `desde ${props.options.titulo}`
})
</script>

<template>
  <div class="card" :class="{ row: size.rows === 1 }">
    <b :style="{ color: options.cor }">{{ dias === null ? '–' : Math.abs(dias) }}</b>
    <div class="info">
      <span>{{ Math.abs(dias ?? 0) === 1 ? 'dia' : 'dias' }}</span>
      <small>{{ legenda }}</small>
    </div>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 2px; }
.card.row { flex-direction: row; align-items: center; gap: 12px; }
b { font-size: min(52cqh, 30cqw); font-weight: 200; line-height: 1; font-variant-numeric: tabular-nums; }
.info { display: flex; flex-direction: column; }
span { font-size: 15px; }
small { font-size: 12px; opacity: 0.65; }
</style>
