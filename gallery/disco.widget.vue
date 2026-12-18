<widget>
{
  "name": "Disco",
  "description": "Espaço livre no disco e nos volumes ligados",
  "icon": "internaldrive",
  "open": "app:com.apple.DiskUtility",
  "size": { "default": [2, 1], "min": [1, 1], "max": [3, 3] },
  "options": {
    "alerta": { "type": "number", "label": "Ficar vermelho com menos de (GB livres)", "default": 20, "min": 1, "max": 500, "step": 5 }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const GB = 1000 ** 3
const disco = computed(() => props.system && props.system.disk)
// Na altura 1, só o disco principal; com mais linhas, os outros volumes também.
const volumes = computed(() => {
  const d = disco.value
  if (!d) return []
  const lista = d.volumes && d.volumes.length ? d.volumes : [{ name: 'Disco', total: d.total, free: d.free }]
  return lista.slice(0, Math.max(1, props.size.rows * 2 - 1))
})
const gb = (bytes) => (bytes >= 1000 * GB ? `${(bytes / (1000 * GB)).toFixed(1)} TB` : `${Math.round(bytes / GB)} GB`)
</script>

<template>
  <div class="card">
    <template v-if="disco">
      <div v-for="v in volumes" :key="v.name" class="vol" :class="{ alto: v.free / GB < options.alerta }">
        <div class="linha"><span>{{ v.name }}</span><b>{{ gb(v.free) }} <small>livres</small></b></div>
        <div class="barra"><i :style="{ width: `${((v.total - v.free) / v.total) * 100}%` }" /></div>
        <small v-if="size.cols > 1" class="total">{{ gb(v.total - v.free) }} usados de {{ gb(v.total) }}</small>
      </div>
    </template>
    <p v-else>Ligue Disco em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 10px; }
.vol { display: flex; flex-direction: column; gap: 4px; }
.linha { display: flex; justify-content: space-between; align-items: baseline; gap: 8px; font-size: 12px; }
.linha span { opacity: 0.75; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
b { font-size: 16px; font-weight: 500; white-space: nowrap; font-variant-numeric: tabular-nums; }
b small { font-size: 11px; font-weight: 400; opacity: 0.7; }
.barra { height: 5px; border-radius: 3px; background: rgba(255, 255, 255, 0.12); overflow: hidden; }
.barra i { display: block; height: 100%; background: #64d2ff; border-radius: 3px; }
.alto .barra i { background: #ff6961; }
.alto b { color: #ff6961; }
.total { font-size: 11px; opacity: 0.55; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
