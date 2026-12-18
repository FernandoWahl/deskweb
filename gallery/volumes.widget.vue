<widget>
{
  "name": "Volumes",
  "description": "Um anel de espaço usado para cada disco montado, com o espaço livre",
  "icon": "externaldrive",
  "open": "app:com.apple.DiskUtility",
  "size": { "default": [2, 1], "min": [1, 1], "max": [4, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const R = 40
const C = 2 * Math.PI * R

const disk = computed(() => props.system && props.system.disk)
const locale = computed(() => (props.format && props.format.locale) || 'pt-BR')

/** Como o Finder: base 1000. */
function tamanho(bytes) {
  const unidades = ['B', 'KB', 'MB', 'GB', 'TB']
  let valor = bytes || 0
  let i = 0
  while (valor >= 1000 && i < unidades.length - 1) {
    valor /= 1000
    i++
  }
  return `${new Intl.NumberFormat(locale.value, { maximumFractionDigits: valor >= 100 ? 0 : 1 }).format(valor)} ${unidades[i]}`
}

/** Um por quadro de largura (e o dobro com 2 linhas). */
const volumes = computed(() => {
  const d = disk.value
  if (!d) return []
  const lista = d.volumes && d.volumes.length ? d.volumes : [{ name: 'Disco', path: '/', total: d.total, free: d.free }]
  const cabem = Math.max(1, props.size.cols) * (props.size.rows > 1 ? 2 : 1)
  return lista.slice(0, cabem).map((v) => {
    const pct = v.total > 0 ? ((v.total - v.free) / v.total) * 100 : 0
    return { ...v, pct, cor: pct >= 90 ? '#ff453a' : pct >= 75 ? '#ff9f0a' : '#64d2ff' }
  })
})
</script>

<template>
  <div class="card">
    <div v-if="volumes.length" class="lista">
      <div v-for="v in volumes" :key="v.path" class="volume">
        <svg viewBox="0 0 100 100" aria-hidden="true">
          <circle cx="50" cy="50" :r="R" class="trilho" />
          <circle cx="50" cy="50" :r="R" class="uso" :stroke="v.cor" :stroke-dasharray="`${(v.pct / 100) * C} ${C}`" />
          <text x="50" y="57" text-anchor="middle">{{ Math.round(v.pct) }}%</text>
        </svg>
        <div class="texto">
          <b>{{ v.name }}</b>
          <small>{{ tamanho(v.free) }} livres</small>
        </div>
      </div>
    </div>
    <p v-else class="vazio">Ligue Disco em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; }
.lista { width: 100%; height: 100%; display: grid; grid-template-columns: repeat(auto-fit, minmax(80px, 1fr)); gap: 8px 10px; align-content: center; }
.volume { display: flex; flex-direction: column; align-items: center; gap: 4px; min-width: 0; }
svg { flex: none; width: min(46cqh, 54px); height: min(46cqh, 54px); transform: rotate(-90deg); }
.trilho { fill: none; stroke: rgba(255, 255, 255, 0.12); stroke-width: 10; }
.uso { fill: none; stroke-width: 10; stroke-linecap: round; transition: stroke-dasharray 0.6s; }
text { transform: rotate(90deg); transform-origin: 50px 50px; fill: #f4f4f5; font-size: 22px; font-weight: 500; }
.texto { display: flex; flex-direction: column; align-items: center; min-width: 0; max-width: 100%; text-align: center; }
.texto b { max-width: 100%; font-size: 12px; font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.texto small { max-width: 100%; font-size: 11px; opacity: 0.6; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
