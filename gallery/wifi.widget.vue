<widget>
{
  "name": "Wi-Fi",
  "description": "Sinal, ruído, qualidade e velocidade do link Wi-Fi, com nível em barras",
  "icon": "wifi",
  "open": "x-apple.systempreferences:com.apple.wifi-settings-extension",
  "size": { "default": [2, 1], "min": [1, 1], "max": [3, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const NIVEIS = ['Muito fraco', 'Fraco', 'Razoável', 'Bom', 'Excelente']
const CORES = ['#ff6961', '#ff9f0a', '#ffd60a', '#30d158', '#30d158']

const network = computed(() => props.system && props.system.network)
const wifi = computed(() => network.value && network.value.type === 'wifi' && network.value.online ? network.value.wifi : null)
/** 0 a 4 barras pelo RSSI (dBm). */
const barras = computed(() => {
  const rssi = wifi.value && wifi.value.rssi
  if (rssi == null) return 0
  if (rssi >= -55) return 4
  if (rssi >= -67) return 3
  if (rssi >= -75) return 2
  if (rssi >= -85) return 1
  return 0
})
/** Relação sinal-ruído: acima de 25 dB é confortável; abaixo de 15 dB a conexão sofre. */
const snr = computed(() => (wifi.value && wifi.value.noise ? wifi.value.rssi - wifi.value.noise : null))
const mensagem = computed(() => {
  const n = network.value
  if (!n) return 'Ligue Rede em Ajustes › Monitoramento.'
  if (!n.online) return 'Sem conexão'
  if (n.type !== 'wifi') return 'Conectado sem Wi-Fi'
  return 'Sem dados do Wi-Fi'
})
</script>

<template>
  <div class="card" :style="{ '--cor': CORES[barras] }">
    <template v-if="wifi">
      <div class="topo">
        <span class="barras" aria-hidden="true">
          <i v-for="n in 4" :key="n" :class="{ on: n <= barras }" :style="{ height: `${n * 25}%` }" />
        </span>
        <div class="texto">
          <b>{{ wifi.rssi }}<small> dBm</small></b>
          <span>{{ NIVEIS[barras] }}</span>
        </div>
      </div>
      <ul v-if="size.cols > 1">
        <li><span>Ruído</span><b>{{ wifi.noise }} dBm</b></li>
        <li v-if="snr != null"><span>Sinal/ruído</span><b>{{ snr }} dB</b></li>
        <li><span>Link</span><b>{{ wifi.txRate }} Mbps</b></li>
      </ul>
    </template>
    <p v-else class="vazio">{{ mensagem }}</p>
  </div>
</template>

<style>
.card { display: flex; gap: 14px; align-items: center; }
.topo { display: flex; align-items: center; gap: 10px; flex: none; }
.barras { display: inline-flex; align-items: flex-end; gap: 3px; height: min(40cqh, 34px); }
.barras i { width: min(6cqh, 6px); border-radius: 2px; background: rgba(255, 255, 255, 0.18); }
.barras i.on { background: var(--cor); }
.texto { display: flex; flex-direction: column; }
.texto b { font-size: min(30cqh, 26px); font-weight: 300; font-variant-numeric: tabular-nums; line-height: 1.05; }
.texto b small { font-size: 0.5em; opacity: 0.6; }
.texto span { font-size: 12px; color: var(--cor); }
ul { list-style: none; margin: 0 0 0 auto; padding: 0; display: flex; flex-direction: column; gap: 3px; font-size: 11px; min-width: 0; }
li { display: flex; justify-content: space-between; gap: 10px; }
li span { opacity: 0.6; }
li b { font-weight: 500; font-variant-numeric: tabular-nums; white-space: nowrap; }
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
