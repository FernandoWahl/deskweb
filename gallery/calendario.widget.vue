<widget>
{
  "name": "Calendário do mês",
  "description": "O mês inteiro com o dia de hoje marcado",
  "icon": "calendar",
  "open": "app:com.apple.iCal",
  "size": { "default": [2, 2], "min": [2, 2], "max": [3, 3] },
  "options": {
    "cor": { "type": "color", "label": "Cor do dia de hoje", "default": "#0a84ff" },
    "semana": { "type": "toggle", "label": "Mostrar o número da semana", "default": false }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const hoje = ref(new Date())
let timer
onMounted(() => { timer = setInterval(() => { hoje.value = new Date() }, 5 * 60 * 1000) })
onUnmounted(() => clearInterval(timer))

// Primeiro dia da semana de Ajustes › Idioma e formatos (1 = domingo, como no macOS).
const inicio = computed(() => ((props.format.firstWeekday || 1) - 1) % 7)
const titulo = computed(() => {
  const texto = new Intl.DateTimeFormat(props.format.locale, { month: 'long', year: 'numeric' }).format(hoje.value)
  return texto.charAt(0).toLocaleUpperCase(props.format.locale) + texto.slice(1) // "Dezembro de 2026", sem "De"
})
const cabecalho = computed(() => {
  const nomes = []
  for (let i = 0; i < 7; i++) {
    const d = new Date(2023, 0, 1 + ((inicio.value + i) % 7)) // 1/1/2023 foi domingo
    nomes.push(new Intl.DateTimeFormat(props.format.locale, { weekday: 'narrow' }).format(d))
  }
  return nomes
})
function semanaISO(d) {
  const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()))
  const dia = t.getUTCDay() || 7
  t.setUTCDate(t.getUTCDate() + 4 - dia)
  return Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / 86400000 + 1) / 7)
}
const semanas = computed(() => {
  const ano = hoje.value.getFullYear()
  const mes = hoje.value.getMonth()
  const primeiro = new Date(ano, mes, 1)
  const vazios = (primeiro.getDay() - inicio.value + 7) % 7
  const total = new Date(ano, mes + 1, 0).getDate()
  const celulas = [...Array(vazios).fill(null), ...Array.from({ length: total }, (_, i) => i + 1)]
  while (celulas.length % 7) celulas.push(null)
  const linhas = []
  for (let i = 0; i < celulas.length; i += 7) {
    const algum = celulas.slice(i, i + 7).find((d) => d)
    linhas.push({ numero: semanaISO(new Date(ano, mes, algum)), dias: celulas.slice(i, i + 7) })
  }
  return linhas
})
const fimDeSemana = (indice) => [0, 6].includes((inicio.value + indice) % 7)
</script>

<template>
  <div class="card" :style="{ '--hoje': options.cor }">
    <header>{{ titulo }}</header>
    <table>
      <thead><tr><th v-if="options.semana" class="sem" /><th v-for="(n, i) in cabecalho" :key="i" :class="{ fds: fimDeSemana(i) }">{{ n }}</th></tr></thead>
      <tbody>
        <tr v-for="s in semanas" :key="s.numero">
          <td v-if="options.semana" class="sem">{{ s.numero }}</td>
          <td v-for="(d, i) in s.dias" :key="i" :class="{ hoje: d === hoje.getDate(), fds: fimDeSemana(i) }"><span v-if="d">{{ d }}</span></td>
        </tr>
      </tbody>
    </table>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 6px; }
header { font-size: 13px; font-weight: 600; }
table { flex: 1; width: 100%; border-collapse: collapse; table-layout: fixed; font-size: min(5.2cqh, 12px); font-variant-numeric: tabular-nums; }
th { font-weight: 500; opacity: 0.55; padding-bottom: 2px; text-transform: uppercase; }
td { text-align: center; padding: 0; }
td span { display: inline-flex; align-items: center; justify-content: center; width: 2.1em; height: 2.1em; border-radius: 50%; }
.fds { opacity: 0.6; }
td.hoje { opacity: 1; }
td.hoje span { background: var(--hoje); font-weight: 700; color: #fff; }
.sem { width: 1.8em; font-size: 0.85em; opacity: 0.4; }
</style>
