<widget>
{
  "name": "Térmico e carga",
  "description": "Estado térmico do Mac e a carga média de 1, 5 e 15 minutos comparada aos núcleos",
  "icon": "thermometer.medium",
  "open": "app:com.apple.ActivityMonitor",
  "size": { "default": [2, 1], "min": [1, 1], "max": [3, 2] },
  "options": {},
  "network": false,
  "platform": "mac",
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const ESTADOS = {
  nominal: { nome: 'Normal', cor: '#30d158', nivel: 1 },
  fair: { nome: 'Morno', cor: '#ffd60a', nivel: 2 },
  serious: { nome: 'Quente', cor: '#ff9f0a', nivel: 3 },
  critical: { nome: 'Muito quente', cor: '#ff453a', nivel: 4 },
}

const cpu = computed(() => props.system && props.system.cpu)
const estado = computed(() => (cpu.value && ESTADOS[cpu.value.thermal]) || { nome: '—', cor: '#8e8e93', nivel: 0 })
const locale = computed(() => (props.format && props.format.locale) || 'pt-BR')
const numero = (v) => new Intl.NumberFormat(locale.value, { minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(v)
/** Carga dividida pelos núcleos: 100% = todos ocupados. */
const cargas = computed(() => {
  const c = cpu.value
  if (!c || !c.load) return []
  return ['1 min', '5 min', '15 min'].map((rotulo, i) => {
    const valor = c.load[i] ?? 0
    const pct = c.count ? Math.min(100, (valor / c.count) * 100) : 0
    return { rotulo, valor, pct, cor: pct >= 90 ? '#ff9f0a' : pct >= 60 ? '#ffd60a' : '#0a84ff' }
  })
})
</script>

<template>
  <div class="card" :style="{ '--cor': estado.cor }">
    <template v-if="cpu">
      <div class="estado">
        <span class="termometro" aria-hidden="true">
          <i v-for="n in 4" :key="n" :class="{ on: n <= estado.nivel }" />
        </span>
        <div>
          <small>Térmico</small>
          <b>{{ estado.nome }}</b>
        </div>
      </div>
      <ul v-if="size.cols > 1">
        <li v-for="c in cargas" :key="c.rotulo">
          <span>{{ c.rotulo }}</span>
          <span class="barra"><i :style="{ width: `${c.pct}%`, background: c.cor }" /></span>
          <b>{{ numero(c.valor) }}</b>
        </li>
      </ul>
    </template>
    <p v-else class="vazio">Ligue CPU em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; gap: 14px; }
.estado { display: flex; align-items: center; gap: 10px; flex: none; }
.estado small { display: block; font-size: 11px; text-transform: uppercase; letter-spacing: 0.06em; opacity: 0.6; }
.estado b { font-size: min(24cqh, 20px); font-weight: 500; color: var(--cor); white-space: nowrap; }
.termometro { display: flex; flex-direction: column-reverse; gap: 2px; }
.termometro i { width: 8px; height: min(9cqh, 8px); border-radius: 2px; background: rgba(255, 255, 255, 0.15); }
.termometro i.on { background: var(--cor); }
ul { flex: 1; list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 5px; font-size: 11px; min-width: 0; }
li { display: grid; grid-template-columns: 3.6em 1fr auto; align-items: center; gap: 8px; }
li span:first-child { opacity: 0.6; }
.barra { height: 5px; border-radius: 3px; background: rgba(255, 255, 255, 0.12); overflow: hidden; }
.barra i { display: block; height: 100%; border-radius: 3px; }
li b { font-weight: 500; font-variant-numeric: tabular-nums; }
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
