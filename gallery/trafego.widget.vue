<widget>
{
  "name": "Tráfego da sessão",
  "description": "Total baixado e enviado desde que o computador ligou, com VPN e IP local",
  "icon": "arrow.up.arrow.down.circle",
  "open": "app:com.apple.ActivityMonitor",
  "size": { "default": [2, 1], "min": [2, 1], "max": [3, 2] },
  "options": {
    "ip": {
      "type": "toggle",
      "label": "Mostrar IP local",
      "default": true,
      "help": "Desligue se costuma compartilhar a tela."
    }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const network = computed(() => props.system && props.system.network)
const uptime = computed(() => props.system && props.system.system && props.system.system.uptime)
const locale = computed(() => (props.format && props.format.locale) || 'pt-BR')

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

function duracao(segundos) {
  const min = Math.floor((segundos || 0) / 60)
  const h = Math.floor(min / 60)
  const d = Math.floor(h / 24)
  if (d > 0) return h % 24 ? `${d} d ${h % 24} h` : `${d} d`
  if (h > 0) return `${h} h ${min % 60} min`
  return `${min} min`
}

const proporcao = computed(() => {
  const n = network.value
  const total = n ? n.totalDownload + n.totalUpload : 0
  return total > 0 ? (n.totalDownload / total) * 100 : 50
})
const rodape = computed(() => {
  const n = network.value
  if (!n) return []
  const partes = []
  if (uptime.value) partes.push(`em ${duracao(uptime.value)}`)
  if (n.vpn) partes.push('VPN')
  if (props.options && props.options.ip !== false && n.localIP) partes.push(n.localIP)
  return partes
})
</script>

<template>
  <div class="card">
    <template v-if="network">
      <div class="totais">
        <div><small class="baixo">↓ Baixado</small><b>{{ tamanho(network.totalDownload) }}</b></div>
        <div><small class="cima">↑ Enviado</small><b>{{ tamanho(network.totalUpload) }}</b></div>
      </div>
      <div class="barra"><i :style="{ width: `${proporcao}%` }" /></div>
      <p v-if="rodape.length" class="rodape">
        <span v-for="(p, i) in rodape" :key="i" :class="{ vpn: p === 'VPN' }">{{ p }}</span>
      </p>
    </template>
    <p v-else class="vazio">Ligue Rede em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 8px; }
.totais { display: flex; gap: 18px; }
.totais div { display: flex; flex-direction: column; min-width: 0; }
.totais small { font-size: 11px; }
.totais .baixo { color: #30d1bf; }
.totais .cima { color: #bf5af2; }
.totais b { font-size: min(26cqh, 22px); font-weight: 300; font-variant-numeric: tabular-nums; white-space: nowrap; }
.barra { height: 5px; border-radius: 3px; background: #bf5af2; overflow: hidden; }
.barra i { display: block; height: 100%; background: #30d1bf; }
.rodape { display: flex; flex-wrap: wrap; gap: 4px 10px; margin: 0; font-size: 11px; opacity: 0.6; font-variant-numeric: tabular-nums; }
.rodape .vpn { color: #30d158; opacity: 1; }
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
