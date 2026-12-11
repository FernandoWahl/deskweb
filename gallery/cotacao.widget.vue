<widget>
{
  "name": "Cotação de moedas",
  "description": "Dólar, euro e bitcoin em reais, atualizados a cada hora",
  "icon": "dollarsign.circle",
  "size": { "default": [2, 1], "min": [2, 1], "max": [4, 2] },
  "options": {
    "moedas": { "type": "choice", "label": "Moedas", "default": "USD,EUR,BTC", "choices": [
      { "value": "USD,EUR,BTC", "label": "Dólar, euro e bitcoin" },
      { "value": "USD,EUR,GBP", "label": "Dólar, euro e libra" },
      { "value": "USD,EUR", "label": "Dólar e euro" },
      { "value": "USD", "label": "Só o dólar" }
    ] }
  },
  "network": true
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Dados da AwesomeAPI (economia.awesomeapi.com.br), gratuita e sem chave.
const cotacoes = ref([])
const erro = ref('')
const NOMES = { USD: 'Dólar', EUR: 'Euro', BTC: 'Bitcoin', GBP: 'Libra' }

async function buscar() {
  const pares = String(props.options.moedas || 'USD').split(',').map((m) => `${m}-BRL`).join(',')
  try {
    const resposta = await fetch(`https://economia.awesomeapi.com.br/json/last/${pares}`)
    if (!resposta.ok) throw new Error(`HTTP ${resposta.status}`)
    const dados = await resposta.json()
    cotacoes.value = Object.values(dados).map((c) => ({ moeda: c.code, valor: Number(c.bid), variacao: Number(c.pctChange) }))
    erro.value = ''
  } catch (e) {
    erro.value = 'Sem conexão com a AwesomeAPI.'
  }
}
let timer
onMounted(() => { buscar(); timer = setInterval(buscar, 60 * 60 * 1000) })
onUnmounted(() => clearInterval(timer))
watch(() => props.options.moedas, buscar)

const reais = (v) => new Intl.NumberFormat(props.format.locale, { style: 'currency', currency: 'BRL', maximumFractionDigits: v >= 1000 ? 0 : 2 }).format(v)
const mostradas = computed(() => cotacoes.value.slice(0, props.size.cols >= 3 || props.size.rows > 1 ? 4 : 2))
</script>

<template>
  <div class="card" :class="{ grade: size.rows > 1 }">
    <div v-for="c in mostradas" :key="c.moeda" class="moeda">
      <small>{{ NOMES[c.moeda] || c.moeda }}</small>
      <b>{{ reais(c.valor) }}</b>
      <span :class="c.variacao >= 0 ? 'sobe' : 'desce'">{{ c.variacao >= 0 ? '▲' : '▼' }} {{ Math.abs(c.variacao).toFixed(2) }}%</span>
    </div>
    <p v-if="!cotacoes.length">{{ erro || 'Buscando as cotações…' }}</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; justify-content: space-around; gap: 10px; }
.card.grade { display: grid; grid-template-columns: 1fr 1fr; align-content: center; }
.moeda { display: flex; flex-direction: column; gap: 1px; min-width: 0; }
small { font-size: 11px; opacity: 0.65; }
b { font-size: min(26cqh, 17px); font-weight: 500; font-variant-numeric: tabular-nums; white-space: nowrap; }
span { font-size: 11px; font-variant-numeric: tabular-nums; }
.sobe { color: #30d158; }
.desce { color: #ff6961; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
