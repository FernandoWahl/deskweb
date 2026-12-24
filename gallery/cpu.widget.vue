<widget>
{
  "name": "CPU",
  "description": "Uso da CPU agora e o gráfico do último minuto",
  "icon": "cpu",
  "open": "app:com.apple.ActivityMonitor",
  "size": { "default": [2, 2], "min": [2, 1], "max": [4, 3] },
  "options": {
    "grafico": { "type": "toggle", "label": "Mostrar o gráfico", "default": true,
      "help": "O último minuto, com 2 linhas de altura ou mais." }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, ref, watch } from 'vue'

// Uso total, apps · sistema (no Mac) e, com 2 linhas ou mais, o gráfico do último minuto.
const props = defineProps(['size', 'options', 'system', 'context', 'format'])
const JANELA = 60 * 1000
const W = 240
const H = 60
const historico = ref([])
const cpu = computed(() => props.system && props.system.cpu)

watch(cpu, (c) => {
  if (!c) return
  const agora = Date.now()
  historico.value = [...historico.value.filter((p) => agora - p.em <= JANELA), { em: agora, uso: c.usage }]
}, { immediate: true })

const pct = (n) => `${Math.round(n)}%`
const linha = computed(() => {
  const pontos = historico.value
  if (pontos.length < 2) return ''
  const inicio = pontos[pontos.length - 1].em - JANELA
  return pontos.map((p, i) => {
    const x = Math.max(0, ((p.em - inicio) / JANELA) * W)
    const y = H - (Math.min(100, Math.max(0, p.uso)) / 100) * H
    return `${i ? 'L' : 'M'}${x.toFixed(1)} ${y.toFixed(1)}`
  }).join(' ')
})
const area = computed(() => {
  if (!linha.value) return ''
  const primeiro = linha.value.slice(1).split(' ')[0]
  return `${linha.value} L${W} ${H} L${primeiro} ${H} Z`
})
const alto = computed(() => props.size.rows >= 2)
</script>

<template>
  <div class="card cpu" :class="{ alto }">
    <header><span class="ponto" />CPU</header>
    <template v-if="cpu">
      <div class="grande">{{ Math.round(cpu.usage) }}<small>%</small></div>
      <div v-if="cpu.user != null" class="sub">Apps {{ pct(cpu.user) }} · Sistema {{ pct(cpu.system) }}</div>
      <svg v-if="alto && options.grafico !== false" class="grafico" :viewBox="`0 0 ${W} ${H}`" preserveAspectRatio="none" aria-hidden="true">
        <path v-if="area" :d="area" fill="rgba(10, 132, 255, 0.22)" />
        <path v-if="linha" :d="linha" fill="none" stroke="#0a84ff" stroke-width="1.6" vector-effect="non-scaling-stroke" />
      </svg>
    </template>
    <p v-else class="vazio">Ligue a CPU em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.cpu { display: flex; flex-direction: column; gap: 4px; }
header { display: flex; align-items: center; gap: 8px; font-size: 13px; font-weight: 500; color: rgba(255, 255, 255, 0.72); }
.ponto { width: 8px; height: 8px; border-radius: 50%; background: #0a84ff; }
.grande { font-size: clamp(26px, 26cqh, 64px); font-weight: 300; line-height: 1.05; font-variant-numeric: tabular-nums; }
.cpu:not(.alto) .grande { font-size: clamp(22px, 34cqh, 44px); }
.grande small { font-size: 0.5em; color: rgba(255, 255, 255, 0.7); margin-left: 2px; }
.sub { font-size: 12px; color: rgba(255, 255, 255, 0.6); }
.grafico { display: block; width: 100%; flex: 1; min-height: 24px; margin-top: 6px; }
.vazio { margin: auto 0; font-size: 12px; color: rgba(255, 255, 255, 0.5); }
</style>
