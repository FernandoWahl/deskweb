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
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Dados da AwesomeAPI (economia.awesomeapi.com.br), gratuita e sem chave. A última cotação fica guardada:
// ao remontar aparece na hora, e só busca de novo depois de 1 hora. Falhou: tenta de novo em 5 minutos.
const VALIDADE = 60 * 60 * 1000
const NOVA_TENTATIVA = 5 * 60 * 1000
const cotacoes = ref([])
const erro = ref('')
const NOMES = { USD: 'Dólar', EUR: 'Euro', BTC: 'Bitcoin', GBP: 'Libra' }
const pares = () => String(props.options.moedas || 'USD').split(',').map((m) => `${m}-BRL`).join(',')
const chave = () => `deskweb.cotacao.${pares()}`

let timer
function agendar(ms) {
  clearTimeout(timer)
  timer = setTimeout(buscar, ms)
}

async function buscar() {
  let salvo = null
  try { salvo = JSON.parse(localStorage.getItem(chave()) || 'null') } catch (e) { salvo = null }
  if (salvo && Array.isArray(salvo.cotacoes)) cotacoes.value = salvo.cotacoes
  if (salvo && Date.now() - salvo.em < VALIDADE) {
    agendar(VALIDADE - (Date.now() - salvo.em))
    return
  }
  const controle = new AbortController()
  const limite = setTimeout(() => controle.abort(), 15000)
  try {
    const resposta = await fetch(`https://economia.awesomeapi.com.br/json/last/${pares()}`, { signal: controle.signal })
    if (!resposta.ok) throw new Error(`HTTP ${resposta.status}`)
    const dados = await resposta.json()
    cotacoes.value = Object.values(dados).map((c) => ({ moeda: c.code, valor: Number(c.bid), variacao: Number(c.pctChange) }))
    erro.value = ''
    try { localStorage.setItem(chave(), JSON.stringify({ em: Date.now(), cotacoes: cotacoes.value })) } catch (e) { /* sem espaço: só não guarda */ }
    agendar(VALIDADE)
  } catch (e) {
    erro.value = 'Sem conexão com a AwesomeAPI. Tentando de novo em 5 minutos.'
    agendar(NOVA_TENTATIVA)
  } finally {
    clearTimeout(limite)
  }
}
onMounted(buscar)
onUnmounted(() => clearTimeout(timer))
watch(() => props.options.moedas, () => { cotacoes.value = []; void buscar() })

const reais = (v) => new Intl.NumberFormat(props.format.locale, { style: 'currency', currency: 'BRL', maximumFractionDigits: v >= 1000 ? 0 : 2 }).format(v)
// Um clique numa moeda abre a cotação dela no Google Finance (modo interação).
function abrir(moeda) {
  const api = window.deskweb
  if (api && typeof api.open === 'function') api.open(`https://www.google.com/finance/quote/${encodeURIComponent(moeda)}-BRL`)
}
const mostradas = computed(() => cotacoes.value.slice(0, props.size.cols >= 3 || props.size.rows > 1 ? 4 : 2))
</script>

<template>
  <div class="card" :class="{ grade: size.rows > 1 }">
    <div v-for="c in mostradas" :key="c.moeda" class="moeda" @click="abrir(c.moeda)">
      <small>{{ NOMES[c.moeda] || c.moeda }}</small>
      <b>{{ reais(c.valor) }}</b>
      <span :class="c.variacao >= 0 ? 'sobe' : 'desce'">{{ c.variacao >= 0 ? '▲' : '▼' }} {{ Math.abs(c.variacao).toFixed(2) }}%</span>
    </div>
    <p v-if="!cotacoes.length">{{ erro || 'Buscando as cotações…' }}</p>
  </div>
</template>

<style>
.moeda { cursor: pointer; }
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
