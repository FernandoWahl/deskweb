<widget>
{
  "name": "Próxima troca",
  "description": "Qual perfil vem depois, a que horas, e o dia inteiro numa faixa",
  "icon": "calendar.badge.clock",
  "size": { "default": [2, 2], "min": [2, 1], "max": [3, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'context', 'format'])
const ICONES = {
  star: 'm10 3 2.1 4.4 4.8.6-3.5 3.3.9 4.8-4.3-2.4-4.3 2.4.9-4.8L3.1 8l4.8-.6z',
  briefcase: 'M4.8 6.5h10.4A1.8 1.8 0 0 1 17 8.3v6.4a1.8 1.8 0 0 1-1.8 1.8H4.8A1.8 1.8 0 0 1 3 14.7V8.3a1.8 1.8 0 0 1 1.8-1.8zM7.5 6.5V5A1.5 1.5 0 0 1 9 3.5h2A1.5 1.5 0 0 1 12.5 5v1.5M3 11h14',
  house: 'M3 9.5 10 3.5l7 6M5 8.5v8h10v-8M8.5 16.5V12h3v4.5',
  moon: 'M16.5 11.8A7 7 0 1 1 8.2 3.5a5.6 5.6 0 0 0 8.3 8.3z',
  book: 'M10 5.2C8.2 4 5.8 3.7 3 4v11.5c2.8-.3 5.2 0 7 1.2 1.8-1.2 4.2-1.5 7-1.2V4c-2.8-.3-5.2 0-7 1.2zm0 0v11.5',
  gamecontroller: 'M6 6.5h8a3.5 3.5 0 0 1 3.4 2.7l.8 3.6a2 2 0 0 1-3.5 1.7l-1.7-2H7l-1.7 2a2 2 0 0 1-3.5-1.7l.8-3.6A3.5 3.5 0 0 1 6 6.5zm.5 2V11M5.25 9.75h2.5M13.5 9.75h.01',
  airplane: 'M17 3 9 11M17 3l-5 14-3-6-6-3z',
  heart: 'M10 16.5S3 12.5 3 7.8a3.8 3.8 0 0 1 7-2.1 3.8 3.8 0 0 1 7 2.1c0 4.7-7 8.7-7 8.7z',
}
const CORES = { blue: '#0a78d6', green: '#2e8b45', orange: '#d9730d', red: '#d13438', purple: '#8a4fc8', pink: '#cf4390', teal: '#218a8a', gray: '#737373' }
const MOTIVOS = {
  relogio: 'M10 3a7 7 0 1 0 0 14 7 7 0 0 0 0-14zm0 3v4l2.8 1.8',
  wifi: 'M2.8 8a10.5 10.5 0 0 1 14.4 0M5.5 11a6.5 6.5 0 0 1 9 0M8.2 13.8a2.6 2.6 0 0 1 3.6 0M10 16.3h.01',
  reuniao: 'M5 4.5h10a2 2 0 0 1 2 2V15a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6.5a2 2 0 0 1 2-2zM3 8.5h14M7 2.8v3M13 2.8v3',
  voce: 'M5 3.5 15.5 9l-4.6 1.4L9 15z',
  fixo: 'M7 3h6l-.8 5 2.8 3H5l2.8-3zM10 11v6',
}

// O que o app conta sobre os perfis (docs/WIDGETS.md). undefined: DeskWeb anterior à 0.35.
const p = computed(() => props.context?.profiles)
const perfil = (id) => p.value.list.find((x) => x.id === id)
const icone = (id) => ICONES[perfil(id)?.symbol] || ICONES.star
const cor = (id) => CORES[perfil(id)?.color] || CORES.gray
const nome = (id) => perfil(id)?.name || 'Perfil apagado'
const hora = (ms) => props.format.time(new Date(ms))
const interativo = computed(() => !!props.context?.interactive)
const pedir = (acao, extra) => window.deskweb?.profile?.(acao, extra)

const agora = ref(Date.now())
let timer
onMounted(() => { timer = setInterval(() => { agora.value = Date.now() }, 10000) })
onUnmounted(() => clearInterval(timer))

const meiaNoite = (dias) => { const d = new Date(agora.value); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + dias).getTime() }
const dia = (ms) => (ms < meiaNoite(1) ? 'hoje' : ms < meiaNoite(2) ? 'amanhã' : new Date(ms).toLocaleDateString(props.format.locale, { weekday: 'short' }).replace('.', ''))
const falta = (ms) => {
  const min = Math.max(1, Math.ceil((ms - agora.value) / 60000))
  if (min < 60) return `em ${min} min`
  return ms < meiaNoite(1) ? `em ${Math.floor(min / 60)} h${min % 60 ? ` ${String(min % 60).padStart(2, '0')}` : ''}` : dia(ms)
}

const trocas = computed(() => p.value.next.map((t, i, todas) => {
  const antes = i ? todas[i - 1].kind : p.value.reason.kind
  const [curto, texto] = t.kind === 'meeting' ? ['reunião', 'Começa uma reunião'] : antes === 'meeting' ? ['fim da reunião', 'Termina a reunião']
    : t.kind === 'rule' ? ['horário', 'Começa a regra de horário'] : ['fim da regra', 'Termina a regra de horário']
  return { ...t, curto, texto }
}).filter((t) => t.at > agora.value))
const proxima = computed(() => trocas.value[0])

/** Sem hora para mostrar: o motivo, no lugar da próxima troca. */
const aviso = computed(() => {
  const { fixed, reason, automatic, current } = p.value
  if (fixed) return { icone: 'fixo', titulo: fixed === 'desk' ? 'Perfil fixo nesta mesa' : 'Perfil fixo nesta tela', texto: 'As regras de horário e Wi-Fi seguem valendo no resto.' }
  if (proxima.value) return null
  if (reason.kind === 'wifi') return { icone: 'wifi', titulo: `Ao sair do Wi-Fi ${reason.ssid}`, texto: `Enquanto você estiver nele, o perfil fica em ${nome(current)}.` }
  if (automatic) return { icone: 'relogio', titulo: 'Nenhuma troca marcada', texto: 'As regras não mudam o perfil nos próximos dias.' }
  return { icone: 'relogio', titulo: 'Nenhuma troca marcada', texto: 'Crie regras de horário ou de Wi-Fi nos Ajustes.', abrir: true }
})

const faixa = computed(() => {
  const [inicio, fim] = [meiaNoite(0), meiaNoite(1)]
  const dentro = p.value.day.filter((t) => t.at < fim)
  return dentro.map((t, i) => {
    const horas = ((dentro[i + 1]?.at ?? fim) - Math.max(inicio, t.at)) / 3600000
    return { ...t, horas }
  }).filter((t) => t.horas > 0)
})
const passou = computed(() => ((agora.value - meiaNoite(0)) / (meiaNoite(1) - meiaNoite(0))) * 100)
const narracao = computed(() => `Perfis de hoje: ${faixa.value.map((t) => `${nome(t.profile)} desde ${hora(t.at)}`).join(', ')}`)
const largo = computed(() => props.size.cols > 2)
</script>

<template>
<div v-if="!p" class="card"><strong>Próxima troca</strong><p class="antigo">Precisa do DeskWeb 0.35 ou mais novo.</p></div>
  <div v-else-if="aviso" class="card" :class="{ larga: size.rows === 1 }">
    <header v-if="size.rows > 1"><strong>Próxima troca</strong></header>
    <svg class="sinal" viewBox="0 0 20 20" aria-hidden="true"><path :d="MOTIVOS[aviso.icone]" /></svg>
    <div class="miolo"><div class="titulo">{{ aviso.titulo }}</div><p v-if="size.rows > 1">{{ aviso.texto }}</p></div>
    <button v-if="aviso.abrir && interativo && size.rows > 1" type="button" class="acao" @click="pedir('settings')">Abrir Perfis</button>
  </div>
  <div v-else-if="size.rows === 1" class="card larga">
    <span class="disco grande" :style="{ background: cor(proxima.profile) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(proxima.profile)" /></svg></span>
    <div class="miolo"><strong>Próxima troca</strong><div class="valor">{{ hora(proxima.at) }}</div><p class="corta">{{ nome(proxima.profile) }}, {{ falta(proxima.at) }}</p></div>
  </div>
  <div v-else class="card">
    <header><strong>{{ largo ? 'Próximas trocas' : 'Próxima troca' }}</strong><span>{{ largo ? `agora: ${nome(p.current)}` : falta(proxima.at) }}</span></header>
    <template v-if="!largo">
      <div class="valor">{{ hora(proxima.at) }}</div>
      <div class="quem"><span class="disco" :style="{ background: cor(proxima.profile) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(proxima.profile)" /></svg></span><span class="corta">{{ nome(proxima.profile) }}</span></div>
      <p class="corta">{{ proxima.texto }}</p>
    </template>
    <div class="dia" role="img" :aria-label="narracao">
      <div class="faixa"><i v-for="t in faixa" :key="t.at" :style="{ flexGrow: t.horas, background: cor(t.profile) }"><svg v-if="largo && t.horas >= 3" viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(t.profile)" /></svg></i></div>
      <b :style="{ left: `${passou}%` }" />
      <div class="horas" aria-hidden="true"><span v-for="h in [0, 6, 12, 18, 24]" :key="h">{{ h }}h</span></div>
    </div>
    <ol v-if="largo">
      <li v-for="t in trocas.slice(0, 3)" :key="t.at"><span class="disco" :style="{ background: cor(t.profile) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(t.profile)" /></svg></span><span class="nome corta">{{ nome(t.profile) }}</span><span class="porque">{{ t.curto }}</span><span class="hora">{{ dia(t.at) }}, {{ hora(t.at) }}</span></li>
    </ol>
  </div>
</template>

<style>
.card { position: relative; display: flex; flex-direction: column; font-size: 13px; line-height: 18px; }
header { display: flex; flex: none; justify-content: space-between; gap: 8px; white-space: nowrap; }
strong { font-weight: 600; }
header span { min-width: 0; overflow: hidden; text-overflow: ellipsis; }
header span, p { opacity: 0.92; }
p { margin: 0; }
svg { display: block; flex: none; width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }
.disco { flex: none; display: grid; place-items: center; width: 26px; height: 26px; border-radius: 50%; color: #fff; }
.disco svg { width: 56%; height: 56%; }
.disco.medio { width: 40px; height: 40px; }
.disco.grande { width: 52px; height: 52px; }
.corta { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
button { font: 600 13px/1 Inter, -apple-system, 'Segoe UI', sans-serif; color: #fff; border: 0; cursor: pointer; }
button:hover { filter: brightness(1.2); }
button:focus-visible { outline: 2px solid #60cdff; outline-offset: 2px; }
.acao { flex: none; width: 100%; height: min(44px, 18cqh); margin-top: auto; padding: 0 6px; border-radius: 12px; background: rgba(255, 255, 255, 0.16); font-size: min(13px, 7.4cqw); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.valor { margin-top: min(10px, 4cqh); font-size: min(46px, 18cqh); line-height: 1.15; font-weight: 300; font-variant-numeric: tabular-nums; white-space: nowrap; }
.quem { display: flex; align-items: center; gap: 8px; min-width: 0; margin: 4px 0; font-size: 15px; font-weight: 500; }
.dia { position: relative; flex: none; margin-top: auto; }
.faixa { display: flex; gap: 2px; height: min(18px, 8cqh); border-radius: 6px; overflow: hidden; }
.faixa i { flex: 1 1 0; min-width: 0; display: grid; place-items: center; overflow: hidden; }
.faixa svg { width: 15px; height: 15px; }
.dia b { position: absolute; top: -4px; width: 3px; height: calc(min(18px, 8cqh) + 8px); margin-left: -1.5px; border-radius: 2px; background: #fff; box-shadow: 0 0 0 1.5px rgba(14, 16, 22, 0.7); }
.horas { display: flex; justify-content: space-between; margin-top: 6px; font-size: 11px; line-height: 14px; font-variant-numeric: tabular-nums; opacity: 0.92; }
header + .dia { margin-top: min(14px, 5cqh); }
header + .dia .faixa { height: min(26px, 11cqh); }
header + .dia b { height: calc(min(26px, 11cqh) + 8px); }
ol { flex: 1; min-height: 0; display: flex; flex-direction: column; justify-content: space-evenly; list-style: none; margin: 6px 0 0; padding: 0; overflow: hidden; }
li { display: flex; align-items: center; gap: 10px; min-width: 0; }
.nome { flex: 1; font-size: 14px; font-weight: 500; }
.porque { white-space: nowrap; opacity: 0.92; }
.hora { min-width: 104px; text-align: right; white-space: nowrap; font-variant-numeric: tabular-nums; }
li:first-child .nome, li:first-child .hora { font-weight: 600; }
.sinal { width: min(40px, 17cqh); height: min(40px, 17cqh); margin: min(16px, 6cqh) 0 min(12px, 4cqh); stroke-width: 1.3; }
.titulo { font-size: min(17px, 7cqw); line-height: 22px; font-weight: 600; }
.miolo { min-width: 0; }
.miolo p { margin-top: 2px; }
.larga { flex-direction: row; align-items: center; gap: 14px; }
.larga .grande { width: min(52px, 56cqh); height: min(52px, 56cqh); }
.larga .valor { margin: 0; font-size: min(24px, 26cqh); font-weight: 400; }
.larga .sinal { width: 34px; height: 34px; margin: 0; }
@container (max-width: 300px) { .porque { display: none; } }
.antigo { margin-top: 6px; }
</style>
