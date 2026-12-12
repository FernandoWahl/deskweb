<widget>
{
  "name": "Rede",
  "description": "Velocidade de envio e recebimento, com gráfico curto",
  "icon": "arrow.up.arrow.down",
  "size": { "default": [2, 1], "min": [2, 1], "max": [4, 2] },
  "options": {
    "unidade": {
      "type": "choice",
      "label": "Unidade",
      "default": "bytes",
      "choices": [
        { "value": "bytes", "label": "Bytes (MB/s)" },
        { "value": "bits", "label": "Bits (Mbps)" }
      ]
    }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const net = computed(() => props.system && props.system.network)
// Últimas leituras, para o gráfico (a página manda uma a cada poucos segundos).
const historico = ref([])
watch(net, (n) => {
  if (!n) return
  historico.value = [...historico.value, { d: n.download, u: n.upload }].slice(-40)
}, { immediate: true })

function velocidade(bytes) {
  const bits = props.options.unidade === 'bits'
  let v = bits ? bytes * 8 : bytes
  const unidades = bits ? ['bps', 'Kbps', 'Mbps', 'Gbps'] : ['B/s', 'KB/s', 'MB/s', 'GB/s']
  let i = 0
  while (v >= 1000 && i < unidades.length - 1) { v /= 1000; i++ }
  return `${v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)} ${unidades[i]}`
}
const TIPO = { wifi: 'Wi‑Fi', ethernet: 'Ethernet', cellular: 'Celular', other: 'Rede', none: 'Sem rede' }

function linha(chave) {
  const h = historico.value
  if (h.length < 2) return ''
  const max = Math.max(1, ...h.map((p) => Math.max(p.d, p.u)))
  return h.map((p, i) => `${(i / (h.length - 1)) * 100},${30 - (p[chave] / max) * 28}`).join(' ')
}
</script>

<template>
  <div class="card">
    <template v-if="net">
      <div class="topo">
        <div class="valor"><small>↓</small>{{ velocidade(net.download) }}</div>
        <div class="valor up"><small>↑</small>{{ velocidade(net.upload) }}</div>
        <span class="tipo">{{ net.online ? TIPO[net.type] || 'Rede' : 'Sem conexão' }}{{ net.vpn ? ' · VPN' : '' }}</span>
      </div>
      <svg v-if="size.rows > 1 || size.cols > 2" viewBox="0 0 100 30" preserveAspectRatio="none" aria-hidden="true">
        <polyline :points="linha('d')" class="d" />
        <polyline :points="linha('u')" class="u" />
      </svg>
    </template>
    <p v-else>Ligue Rede em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 8px; }
.topo { display: flex; align-items: baseline; gap: 14px; flex-wrap: wrap; }
.valor { font-size: min(34cqh, 13cqw); font-weight: 300; font-variant-numeric: tabular-nums; white-space: nowrap; }
.valor small { font-size: 0.6em; margin-right: 3px; color: #64d2ff; }
.valor.up small { color: #ff9f0a; }
.tipo { font-size: 11px; opacity: 0.6; margin-left: auto; }
svg { flex: 1; width: 100%; min-height: 0; }
polyline { fill: none; stroke-width: 1.5; vector-effect: non-scaling-stroke; }
.d { stroke: #64d2ff; }
.u { stroke: #ff9f0a; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
