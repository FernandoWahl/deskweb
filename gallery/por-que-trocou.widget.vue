<widget>
{
  "name": "Por que trocou",
  "description": "O motivo da última troca de perfil, com um botão para voltar",
  "icon": "questionmark.circle",
  "size": { "default": [2, 2], "min": [2, 1], "max": [3, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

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

const mesmoDia = (a, b) => new Date(a).toDateString() === new Date(b).toDateString()
const quando = (ms) => (mesmoDia(ms, Date.now()) ? `às ${hora(ms)}` : `${new Date(ms).toLocaleDateString(props.format.locale, { weekday: 'short' }).replace('.', '')} ${hora(ms)}`)
const dias = (lista) => {
  const chave = [...lista].sort((a, b) => a - b).join('')
  const nomes = { 23456: 'Dias úteis', 1234567: 'Todos os dias', 17: 'Fim de semana' }
  if (nomes[chave]) return nomes[chave]
  const texto = [...lista].sort((a, b) => a - b).map((d) => ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'][d - 1]).join(', ')
  return texto.charAt(0).toUpperCase() + texto.slice(1)
}
const minutos = (m) => props.format.time(new Date(2026, 0, 5, 0, m))
/** A última troca, se foi ela que trouxe o perfil que está nesta tela. */
const ultima = computed(() => {
  const troca = p.value.history[p.value.history.length - 1]
  return !p.value.fixed && troca?.profile === p.value.current ? troca : undefined
})
const anterior = computed(() => (ultima.value && perfil(ultima.value.from) ? ultima.value.from : null))

const motivo = computed(() => {
  const { fixed, reason: r, automatic, chosenUntil } = p.value
  if (fixed) {
    const mesa = fixed === 'desk'
    return {
      icone: 'fixo', titulo: mesa ? 'Fixo nesta mesa' : 'Fixo nesta tela', texto: `As regras não mudam ${mesa ? 'esta mesa' : 'esta tela'}.`,
      botao: mesa ? 'Seguir o resto da tela' : 'Seguir as outras telas', acao: () => pedir('follow'),
    }
  }
  const voltar = anterior.value ? { botao: `Voltar para ${nome(anterior.value)}`, acao: () => pedir('switch', { id: anterior.value, where: 'all' }) } : {}
  if (r.kind === 'rule') {
    return { icone: 'relogio', titulo: 'Regra de horário', texto: `${dias(r.weekdays)}, das ${minutos(r.start)} às ${minutos(r.end)}.`, ...voltar }
  }
  if (r.kind === 'wifi') return { icone: 'wifi', titulo: `Wi-Fi ${r.ssid}`, texto: 'Vale enquanto você estiver nele.', ...voltar }
  if (r.kind === 'meeting') {
    const trocou = ultima.value?.kind === 'meeting' && anterior.value
    const texto = trocou ? `Depois volta para ${nome(anterior.value)}.` : props.context.calm ? 'Menos movimento até ela acabar.' : 'O perfil continua o mesmo.'
    return { icone: 'reuniao', titulo: `Reunião até ${hora(r.until)}`, texto, ...(trocou ? voltar : {}) }
  }
  if (r.kind === 'fallback') return { icone: 'relogio', titulo: 'Fora das regras', texto: 'Nenhuma regra vale agora.', ...voltar }
  if (!automatic) return { icone: 'voce', titulo: 'Você escolheu', texto: 'A troca automática está desligada.', ...(anterior.value ? voltar : { botao: 'Abrir Perfis', acao: () => pedir('settings') }) }
  return {
    icone: 'voce', titulo: 'Você trocou', texto: chosenUntil ? `Vale até a próxima regra, ${quando(chosenUntil)}.` : 'Vale até a próxima troca automática.',
    botao: 'Voltar à troca automática', acao: () => pedir('resume'),
  }
})
/** Hora da troca. Com o app aberto depois dela, a regra de horário ainda sabe quando começou. */
const desde = computed(() => {
  if (ultima.value) return quando(ultima.value.at)
  const r = p.value.reason
  return !p.value.fixed && r.kind === 'rule' ? quando(r.until - ((r.end - r.start + 1440) % 1440 || 1440) * 60000) : ''
})

const NOMES = { rule: ['relogio', 'regra de horário'], wifi: ['wifi', 'Wi-Fi'], fallback: ['relogio', 'fora das regras'], meeting: ['reuniao', 'reunião'], manual: ['voce', 'você trocou'] }
const historico = computed(() => p.value.history
  .map((troca, i, todas) => ({ ...troca, rotulo: todas[i - 1]?.kind === 'meeting' && troca.kind !== 'manual' ? ['reuniao', 'fim da reunião'] : NOMES[troca.kind] || NOMES.manual }))
  .filter((troca) => mesmoDia(troca.at, Date.now())).slice(-4))
const comHistorico = computed(() => !p.value.fixed && props.size.cols > 2 && props.size.rows > 1 && historico.value.length > 0)
</script>

<template>
<div v-if="!p" class="card"><strong>Por que trocou</strong><p class="antigo">Precisa do DeskWeb 0.35 ou mais novo.</p></div>
  <div v-else class="card" :class="{ larga: size.rows === 1 }">
    <header><strong>Por que trocou</strong><span>{{ comHistorico ? 'hoje' : desde }}</span></header>
    <ol v-if="comHistorico">
      <li v-for="troca in historico" :key="troca.at">
        <span class="hora">{{ hora(troca.at) }}</span><span class="disco" :style="{ background: cor(troca.profile) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(troca.profile)" /></svg></span><span class="quem corta">{{ nome(troca.profile) }}</span>
        <svg viewBox="0 0 20 20" aria-hidden="true"><path :d="MOTIVOS[troca.rotulo[0]]" /></svg><span class="rotulo">{{ troca.rotulo[1] }}</span>
      </li>
    </ol>
    <template v-else>
      <div v-if="size.rows > 1" class="passagem">
        <template v-if="anterior"><span class="disco medio" :style="{ background: cor(anterior) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(anterior)" /></svg></span><svg class="seta" viewBox="0 0 28 16" aria-hidden="true"><path d="M2 8h23M19 2.5 25 8l-6 5.5" /></svg></template>
        <span class="disco grande" :style="{ background: cor(p.current) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(p.current)" /></svg></span><span class="para corta">{{ nome(p.current) }}</span>
      </div>
      <div class="motivo"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="MOTIVOS[motivo.icone]" /></svg><span class="corta">{{ motivo.titulo }}</span></div>
      <p>{{ size.rows === 1 ? `${nome(p.current)}. ${motivo.texto}` : motivo.texto }}</p>
    </template>
    <button v-if="interativo && motivo.botao && size.rows > 1" type="button" class="acao" @click="motivo.acao()">{{ motivo.botao }}</button>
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
.passagem { display: flex; align-items: center; gap: 10px; min-width: 0; margin: min(12px, 4cqh) 0; }
.passagem .medio { width: min(40px, 16cqh); height: min(40px, 16cqh); }
.passagem .grande { width: min(52px, 21cqh); height: min(52px, 21cqh); }
.seta { width: 26px; height: 16px; }
.para { font-size: 16px; line-height: 20px; font-weight: 600; }
.motivo { display: flex; align-items: center; gap: 8px; min-width: 0; margin-bottom: 2px; font-size: min(17px, 7.2cqw); line-height: 22px; font-weight: 600; }
ol { flex: 1; min-height: 0; display: flex; flex-direction: column; justify-content: space-evenly; list-style: none; margin: 4px 0; padding: 0; overflow: hidden; }
li { display: flex; align-items: center; gap: 10px; min-width: 0; }
li:last-child .quem { font-weight: 600; }
.hora { min-width: 38px; font-variant-numeric: tabular-nums; opacity: 0.92; }
.quem { flex: 1; font-size: 14px; font-weight: 500; }
.rotulo { width: 104px; white-space: nowrap; opacity: 0.92; }
li svg { width: 16px; height: 16px; }
li .disco svg { width: 56%; height: 56%; }
.larga { justify-content: space-between; }
.larga .motivo { margin-top: auto; }
.larga p { display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; line-height: 17px; }
@container (max-height: 100px) { .larga p { -webkit-line-clamp: 1; } }
@container (max-width: 300px) { li { gap: 6px; } .rotulo { width: 92px; font-size: 12px; } }
.antigo { margin-top: 6px; }
</style>
