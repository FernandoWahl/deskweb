<widget>
{
  "name": "Previsão 5 dias",
  "description": "Máxima, mínima e o céu dos próximos dias, do Open‑Meteo",
  "icon": "calendar.day.timeline.right",
  "open": "app:com.apple.weather",
  "size": { "default": [4, 2], "min": [3, 2], "max": [6, 2] },
  "options": {
    "dias": { "type": "number", "label": "Dias", "default": 5, "min": 3, "max": 7, "step": 1 }
  },
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Com "Clima ao vivo" ligado, a previsão vem do app (context.weather.daily) e o widget não acessa a rede.
// Desligado, busca direto do Open‑Meteo (sem chave), com a coordenada de Ajustes › Página padrão.
// A última previsão buscada fica guardada: ao remontar (recarga da página, troca de perfil) aparece na hora,
// e só busca de novo depois de 3 horas. Falhou: tenta de novo em 5 minutos.
const VALIDADE = 3 * 60 * 60 * 1000
const NOVA_TENTATIVA = 5 * 60 * 1000
const dias = ref([])
const erro = ref('')
const doApp = computed(() => {
  const d = props.context && props.context.weather && props.context.weather.daily
  if (!Array.isArray(d) || !d.length) return null
  return d.map((x) => ({ dia: x.date, codigo: x.code, max: x.max, min: x.min, chuva: x.precipitationProbability }))
})
const lugar = computed(() => {
  const s = props.context && props.context.settings
  return s && Number.isFinite(s.latitude) && Number.isFinite(s.longitude) ? `${s.latitude.toFixed(2)},${s.longitude.toFixed(2)}` : ''
})
const chave = () => `deskweb.previsao.${lugar.value}`

function guardada() {
  try {
    const salvo = JSON.parse(localStorage.getItem(chave()) || 'null')
    return salvo && Array.isArray(salvo.dias) ? salvo : null
  } catch (e) {
    return null
  }
}

let timer
function agendar(ms) {
  clearTimeout(timer)
  timer = setTimeout(buscar, ms)
}

async function buscar() {
  if (doApp.value) {
    clearTimeout(timer)
    erro.value = ''
    return
  }
  if (!lugar.value) return
  const salvo = guardada()
  if (salvo) dias.value = salvo.dias.filter((d) => d.dia >= hojeISO())
  if (salvo && Date.now() - salvo.em < VALIDADE && dias.value.length >= 3) {
    agendar(VALIDADE - (Date.now() - salvo.em))
    return
  }
  const [lat, lon] = lugar.value.split(',')
  const url = `https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=7`
  const controle = new AbortController()
  const limite = setTimeout(() => controle.abort(), 15000)
  try {
    const resposta = await fetch(url, { signal: controle.signal })
    if (!resposta.ok) throw new Error(`HTTP ${resposta.status}`)
    const d = (await resposta.json()).daily
    dias.value = d.time.map((dia, i) => ({
      dia, codigo: d.weather_code[i], max: d.temperature_2m_max[i], min: d.temperature_2m_min[i], chuva: d.precipitation_probability_max[i],
    }))
    erro.value = ''
    try { localStorage.setItem(chave(), JSON.stringify({ em: Date.now(), dias: dias.value })) } catch (e) { /* sem espaço: só não guarda */ }
    agendar(VALIDADE)
  } catch (e) {
    erro.value = 'Sem conexão com o Open‑Meteo. Tentando de novo em 5 minutos.'
    agendar(NOVA_TENTATIVA)
  } finally {
    clearTimeout(limite)
  }
}

function hojeISO() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

onMounted(buscar)
onUnmounted(() => clearTimeout(timer))
watch(lugar, buscar)
watch(() => !!doApp.value, buscar)

const mostrados = computed(() => {
  const lista = doApp.value ? doApp.value.filter((d) => d.dia >= hojeISO()) : dias.value
  return lista.slice(0, Math.min(props.options.dias, Math.max(3, props.size.cols + 1)))
})
const nomeDia = (iso, i) => (i === 0 ? 'Hoje' : new Intl.DateTimeFormat(props.format.locale, { weekday: 'short' }).format(new Date(`${iso}T12:00`)).replace('.', ''))
function icone(codigo) {
  if (codigo === 0) return 'sol'
  if (codigo <= 2) return 'nuvem-sol'
  if (codigo <= 48) return 'nuvem'
  if (codigo <= 67 || (codigo >= 80 && codigo <= 82)) return 'chuva'
  if (codigo <= 86) return 'neve'
  return 'raio'
}
</script>

<template>
  <div class="card">
    <div v-if="mostrados.length" class="dias">
      <div v-for="(d, i) in mostrados" :key="d.dia" class="dia">
        <span class="nome">{{ nomeDia(d.dia, i) }}</span>
        <svg viewBox="0 0 48 48" aria-hidden="true">
          <circle v-if="icone(d.codigo) === 'sol' || icone(d.codigo) === 'nuvem-sol'" class="sol" cx="20" cy="18" r="8" />
          <path v-if="icone(d.codigo) !== 'sol'" class="nuvem" d="M14 36h20a8 8 0 0 0 1-16 11 11 0 0 0-21 3 7 7 0 0 0 0 13z" />
          <path v-if="icone(d.codigo) === 'chuva'" class="gota" d="M18 40l-2 5M26 40l-2 5M34 40l-2 5" />
          <path v-if="icone(d.codigo) === 'raio'" class="sol" d="M26 36l-4 6h6l-4 6" />
        </svg>
        <b>{{ format.temperature(d.max) }}</b>
        <span class="min">{{ format.temperature(d.min) }}</span>
        <span v-if="d.chuva >= 20" class="chuva">{{ d.chuva }}%</span>
      </div>
    </div>
    <p v-else-if="!lugar">Escolha a cidade em Ajustes › Página padrão.</p>
    <p v-else>{{ erro || 'Buscando a previsão…' }}</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; }
.dias { display: flex; justify-content: space-between; width: 100%; gap: 6px; }
.dia { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 4px; font-variant-numeric: tabular-nums; }
.nome { font-size: 12px; opacity: 0.75; text-transform: capitalize; }
svg { width: min(30cqh, 40px); height: min(30cqh, 40px); fill: none; stroke-width: 2.4; stroke-linecap: round; }
.sol { stroke: #ffd60a; }
.nuvem { stroke: #f4f4f5; fill: rgba(20, 22, 28, 0.6); }
.gota { stroke: #64d2ff; }
b { font-size: 16px; font-weight: 500; }
.min { font-size: 13px; opacity: 0.6; }
.chuva { font-size: 11px; color: #64d2ff; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
