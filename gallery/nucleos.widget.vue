<widget>
{
  "name": "Núcleos",
  "description": "Mapa de calor do uso de cada núcleo, separando os de desempenho e os de eficiência",
  "icon": "square.grid.3x3.fill",
  "open": "app:com.apple.ActivityMonitor",
  "size": { "default": [2, 2], "min": [2, 1], "max": [4, 3] },
  "options": {
    "valores": { "type": "toggle", "label": "Mostrar a % em cada núcleo", "default": false, "help": "Aparece a partir de 2 linhas." }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const cpu = computed(() => props.system && props.system.cpu)

/** Azul frio (parado) até vermelho (no talo). */
function cor(pct) {
  const v = Math.max(0, Math.min(100, pct || 0)) / 100
  const hue = 210 - 210 * v
  return `hsla(${hue}, 85%, ${45 + v * 10}%, ${0.25 + v * 0.75})`
}

/** No Apple Silicon o macOS lista primeiro os núcleos de eficiência, depois os de desempenho. */
const grupos = computed(() => {
  const c = cpu.value
  if (!c || !c.cores || !c.cores.length) return []
  const e = c.efficiencyCores || 0
  const p = c.performanceCores || 0
  if (e > 0 && p > 0 && e + p === c.cores.length) {
    return [
      { nome: 'Desempenho', sigla: 'P', nucleos: c.cores.slice(e) },
      { nome: 'Eficiência', sigla: 'E', nucleos: c.cores.slice(0, e) },
    ]
  }
  return [{ nome: 'Núcleos', sigla: '', nucleos: c.cores }]
})
const media = (lista) => (lista.length ? lista.reduce((a, b) => a + b, 0) / lista.length : 0)
const valores = computed(() => !!(props.options && props.options.valores) && props.size.rows > 1)
</script>

<template>
  <div class="card">
    <template v-if="grupos.length">
      <header><span>Núcleos</span><small>{{ Math.round(cpu.usage) }}% total</small></header>
      <section v-for="g in grupos" :key="g.sigla || 'todos'" class="grupo">
        <div class="titulo">
          <span>{{ g.sigla ? `${g.sigla} · ${g.nome}` : g.nome }}</span>
          <small>{{ Math.round(media(g.nucleos)) }}%</small>
        </div>
        <div class="grade">
          <i v-for="(n, i) in g.nucleos" :key="i" :style="{ background: cor(n) }" :title="`${Math.round(n)}%`">
            <template v-if="valores">{{ Math.round(n) }}</template>
          </i>
        </div>
      </section>
    </template>
    <p v-else class="vazio">Ligue CPU em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 8px; }
header { display: flex; justify-content: space-between; font-size: 12px; text-transform: uppercase; letter-spacing: 0.06em; opacity: 0.75; }
header small { text-transform: none; letter-spacing: 0; font-variant-numeric: tabular-nums; }
.grupo { display: flex; flex-direction: column; gap: 4px; flex: 1; min-height: 0; }
.titulo { display: flex; justify-content: space-between; font-size: 11px; opacity: 0.7; }
.titulo small { font-variant-numeric: tabular-nums; }
.grade { flex: 1; min-height: 10px; display: grid; grid-template-columns: repeat(auto-fit, minmax(14px, 1fr)); gap: 3px; }
.grade i {
  display: grid;
  place-items: center;
  min-height: 10px;
  border-radius: 4px;
  font-style: normal;
  font-size: 10px;
  font-variant-numeric: tabular-nums;
  transition: background 0.6s;
}
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
