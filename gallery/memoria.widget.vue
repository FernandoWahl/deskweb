<widget>
{
  "name": "Memória",
  "description": "Uso de memória, pressão e como ela está dividida",
  "icon": "memorychip",
  "open": "app:com.apple.ActivityMonitor",
  "size": { "default": [2, 2], "min": [2, 1], "max": [3, 3] },
  "options": {
    "swap": { "type": "toggle", "label": "Mostrar swap", "default": true }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const GB = 1024 ** 3
const mem = computed(() => props.system && props.system.memory)
const pct = computed(() => (mem.value ? (mem.value.used / mem.value.total) * 100 : 0))
const gb = (bytes) => (bytes / GB).toFixed(bytes >= 10 * GB ? 0 : 1)
const PRESSAO = { normal: 'Pressão normal', warning: 'Pressão alta', critical: 'Pressão crítica' }
const partes = computed(() => {
  const m = mem.value
  if (!m) return []
  // O Windows só informa o total em uso.
  if (m.app == null) return [{ nome: 'Em uso', valor: m.used, cor: '#64d2ff' }, { nome: 'Livre', valor: m.free, cor: 'transparent' }]
  return [
    { nome: 'Apps', valor: m.app, cor: '#64d2ff' },
    { nome: 'Fixa', valor: m.wired, cor: '#ff9f0a' },
    { nome: 'Comprimida', valor: m.compressed, cor: '#bf5af2' },
  ]
})
</script>

<template>
  <div class="card" :class="mem && mem.pressure">
    <template v-if="mem">
      <header><span>Memória</span><small>{{ PRESSAO[mem.pressure] || '' }}</small></header>
      <b>{{ gb(mem.used) }}<small> de {{ gb(mem.total) }} GB</small></b>
      <div class="barra">
        <i v-for="p in partes" :key="p.nome" :style="{ width: `${(p.valor / mem.total) * 100}%`, background: p.cor }" />
      </div>
      <ul v-if="size.rows > 1">
        <li v-for="p in partes" :key="p.nome"><i :style="{ background: p.cor }" />{{ p.nome }}<span>{{ gb(p.valor) }} GB</span></li>
        <li v-if="options.swap && mem.swapTotal > 0"><i class="swap" />Swap<span>{{ gb(mem.swapUsed) }} GB</span></li>
      </ul>
    </template>
    <p v-else>Ligue Memória em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 8px; }
header { display: flex; justify-content: space-between; font-size: 12px; text-transform: uppercase; letter-spacing: 0.06em; opacity: 0.75; }
header small { text-transform: none; letter-spacing: 0; }
.warning header small { color: #ffd60a; opacity: 1; }
.critical header small { color: #ff6961; opacity: 1; }
b { font-size: min(30cqh, 20cqw); font-weight: 300; line-height: 1; font-variant-numeric: tabular-nums; }
b small { font-size: 0.42em; opacity: 0.7; }
.barra { display: flex; height: 6px; border-radius: 3px; background: rgba(255, 255, 255, 0.12); overflow: hidden; }
ul { list-style: none; margin: auto 0 0; padding: 0; display: flex; flex-direction: column; gap: 4px; font-size: 12px; }
li { display: flex; align-items: center; gap: 6px; }
li i { width: 8px; height: 8px; border-radius: 2px; }
li i.swap { background: rgba(255, 255, 255, 0.4); }
li span { margin-left: auto; opacity: 0.7; font-variant-numeric: tabular-nums; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
