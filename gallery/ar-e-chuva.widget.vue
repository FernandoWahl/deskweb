<widget>
{
  "name": "Ar, UV e chuva",
  "description": "Qualidade do ar, índice UV e chuva na próxima hora, do Open‑Meteo",
  "icon": "aqi.medium",
  "size": { "default": [3, 1], "min": [2, 1], "max": [4, 2] },
  "options": {},
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Direto do Open‑Meteo (sem chave), com a coordenada de Ajustes › Página padrão. A última leitura fica guardada: ao
// remontar aparece na hora, e só busca de novo depois de 15 minutos. Com mais de 1 hora, some: chuva velha engana.
const VALIDADE = 15 * 60 * 1000
const VENCIDA = 60 * 60 * 1000
const NOVA_TENTATIVA = 5 * 60 * 1000
const leitura = ref(null)
const erro = ref('')
const lugar = computed(() => {
  const s = props.context && props.context.settings
  return s && Number.isFinite(s.latitude) && Number.isFinite(s.longitude) ? `${s.latitude.toFixed(2)},${s.longitude.toFixed(2)}` : ''
})
const chave = () => `deskweb.ar.${lugar.value}`

function guardada() {
  try {
    const salvo = JSON.parse(localStorage.getItem(chave()) || 'null')
    return salvo && Date.now() - salvo.em < VENCIDA ? salvo : null
  } catch (e) {
    return null
  }
}

async function ler(url, sinal) {
  const resposta = await fetch(url, { signal: sinal })
  if (!resposta.ok) throw new Error(`HTTP ${resposta.status}`)
  return resposta.json()
}

let timer
let vez = 0
function agendar(ms) {
  clearTimeout(timer)
  timer = setTimeout(buscar, ms)
}

async function buscar() {
  const minha = ++vez // trocou de cidade no meio: a resposta antiga não vale mais
  leitura.value = guardada()
  if (!lugar.value) return
  if (leitura.value && Date.now() - leitura.value.em < VALIDADE) return agendar(VALIDADE - (Date.now() - leitura.value.em))
  const [lat, lon] = lugar.value.split(',')
  const onde = `latitude=${lat}&longitude=${lon}&timezone=auto`
  const controle = new AbortController()
  const limite = setTimeout(() => controle.abort(), 15000)
  const [ar, tempo] = await Promise.allSettled([
    ler(`https://air-quality-api.open-meteo.com/v1/air-quality?${onde}&current=us_aqi`, controle.signal),
    ler(`https://api.open-meteo.com/v1/forecast?${onde}&current=uv_index&minutely_15=precipitation&forecast_minutely_15=5`, controle.signal),
  ])
  clearTimeout(limite)
  if (minha !== vez) return
  const falhou = ar.status === 'rejected' || tempo.status === 'rejected'
  if (ar.status === 'rejected' && tempo.status === 'rejected') {
    erro.value = 'Sem conexão com o Open‑Meteo. Tentando de novo em 5 minutos.'
    return agendar(NOVA_TENTATIVA)
  }
  const numero = (v) => (Number.isFinite(v) ? v : null)
  const d = tempo.value || {}
  // Cada valor é a soma dos 15 minutos anteriores: o primeiro já passou.
  const quartos = ((d.minutely_15 && d.minutely_15.precipitation) || []).slice(1, 5).map(numero)
  leitura.value = {
    em: Date.now(),
    ar: numero(ar.value && ar.value.current && ar.value.current.us_aqi),
    uv: numero(d.current && d.current.uv_index),
    chuva: quartos.length === 4 && !quartos.includes(null) ? quartos : null,
  }
  erro.value = ''
  if (falhou) return agendar(NOVA_TENTATIVA) // só metade: não guarda, para completar logo
  try { localStorage.setItem(chave(), JSON.stringify(leitura.value)) } catch (e) { /* sem espaço: só não guarda */ }
  agendar(VALIDADE)
}
onMounted(buscar)
onUnmounted(() => { vez++; clearTimeout(timer) })
watch(lugar, buscar)

const faixa = (valor, faixas) => faixas.find(([max]) => valor <= max) || faixas[faixas.length - 1]
const SEM_DADO = { valor: '–', nome: 'Sem dado', cor: '' }
// Faixas do índice de qualidade do ar dos EUA e do índice UV da OMS.
const ar = computed(() => {
  const v = leitura.value && leitura.value.ar
  if (v == null) return SEM_DADO
  const [, nome, cor] = faixa(v, [
    [50, 'Bom', '#30d158'], [100, 'Moderado', '#ffd60a'], [150, 'Ruim p/ sensíveis', '#ff9f0a'],
    [200, 'Ruim', '#ff6961'], [300, 'Muito ruim', '#da8fff'], [Infinity, 'Perigoso', '#ff375f'],
  ])
  return { valor: Math.round(v), nome, cor }
})
const uv = computed(() => {
  if (!leitura.value || leitura.value.uv == null) return SEM_DADO
  const valor = Math.round(leitura.value.uv)
  const [, nome, cor] = faixa(valor, [[2, 'Baixo', '#30d158'], [5, 'Moderado', '#ffd60a'], [7, 'Alto', '#ff9f0a'], [10, 'Muito alto', '#ff6961'], [Infinity, 'Extremo', '#da8fff']])
  return { valor, nome, cor }
})
const chuva = computed(() => {
  const quartos = leitura.value && leitura.value.chuva
  if (!quartos) return { ...SEM_DADO, quartos: [] }
  const total = quartos.reduce((soma, mm) => soma + mm, 0)
  const primeiro = quartos.findIndex((mm) => mm >= 0.1)
  if (primeiro < 0) return { valor: '0', nome: 'Sem chuva', cor: '#30d158', quartos }
  return { valor: new Intl.NumberFormat(props.format.locale, { maximumFractionDigits: 1 }).format(total), nome: primeiro ? `Em ${primeiro * 15} min` : 'Agora', cor: '#64d2ff', quartos }
})
const altura = (mm) => `${Math.min(100, Math.max(6, (mm / 2.5) * 100))}%` // 2,5 mm em 15 min já é chuva forte
</script>

<template>
  <div class="card">
    <template v-if="leitura">
      <div class="medida">
        <small>Ar (IQA)</small>
        <b>{{ ar.valor }}</b>
        <span :style="{ color: ar.cor }">{{ ar.nome }}</span>
      </div>
      <div class="medida">
        <small>UV</small>
        <b>{{ uv.valor }}</b>
        <span :style="{ color: uv.cor }">{{ uv.nome }}</span>
      </div>
      <div class="medida">
        <small>Chuva em 1 h</small>
        <b>{{ chuva.valor }}<i v-if="chuva.quartos.length"> mm</i></b>
        <span :style="{ color: chuva.cor }">{{ chuva.nome }}</span>
        <div v-if="size.rows > 1 && chuva.quartos.length" class="barras" aria-hidden="true">
          <i v-for="(mm, n) in chuva.quartos" :key="n" :style="{ height: altura(mm) }" />
        </div>
      </div>
    </template>
    <p v-else>{{ erro || (lugar ? 'Buscando o ar e a chuva…' : 'Escolha a cidade em Ajustes › Papéis de parede.') }}</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; gap: 8px; }
.medida { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; font-variant-numeric: tabular-nums; }
small { font-size: 11px; opacity: 0.7; white-space: nowrap; }
b { font-size: min(30cqh, 11cqw, 40px); font-weight: 300; line-height: 1.1; white-space: nowrap; }
b i { font-size: 12px; font-style: normal; opacity: 0.7; }
span { font-size: 12px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.barras { display: flex; align-items: flex-end; gap: 3px; height: 28px; margin-top: 4px; }
.barras i { flex: 1; border-radius: 2px; background: #64d2ff; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
