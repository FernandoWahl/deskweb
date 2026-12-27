<widget>
{
  "name": "Perfil",
  "description": "Mostra o perfil atual e troca com um clique, em todas as telas ou só nesta",
  "icon": "person.crop.rectangle.stack",
  "size": { "default": [2, 2], "min": [1, 1], "max": [3, 2] },
  "options": {
    "perfis": {"type": "text", "label": "Perfis para mostrar", "default": "", "placeholder": "Trabalho, Pessoal", "help": "Nomes separados por vírgula. Vazio mostra todos."}
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'context', 'format'])
const ESTE = 'perfil' // id deste widget: serve para saber se o perfil de destino também o tem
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

// O que o app conta sobre os perfis (docs/WIDGETS.md). undefined: DeskWeb anterior à 0.35.
const p = computed(() => props.context?.profiles)
const perfil = (id) => p.value.list.find((x) => x.id === id)
const icone = (id) => ICONES[perfil(id)?.symbol] || ICONES.star
const cor = (id) => CORES[perfil(id)?.color] || CORES.gray
const nome = (id) => perfil(id)?.name || 'Perfil apagado'
const hora = (ms) => props.format.time(new Date(ms))
const interativo = computed(() => !!props.context?.interactive)
const pedir = (acao, extra) => window.deskweb?.profile?.(acao, extra)

const lista = computed(() => {
  const nomes = String(props.options.perfis || '').split(',').map((n) => n.trim().toLowerCase()).filter(Boolean)
  const escolhidos = p.value.list.filter((x) => nomes.includes(x.name.toLowerCase()))
  return escolhidos.length ? escolhidos : p.value.list
})
const motivo = computed(() => {
  const { fixed, reason, automatic } = p.value
  if (fixed) return fixed === 'desk' ? 'fixo nesta mesa' : 'fixo nesta tela'
  if (reason.kind === 'rule') return `por regra até ${hora(reason.until)}`
  if (reason.kind === 'meeting') return `reunião até ${hora(reason.until)}`
  if (reason.kind === 'wifi') return `no Wi-Fi ${reason.ssid}`
  if (reason.kind === 'fallback') return 'fora das regras'
  return automatic ? 'escolhido por você' : ''
})
const curto = computed(() => (!p.value.fixed && p.value.reason.until ? `até ${hora(p.value.reason.until)}` : motivo.value))

const pequeno = computed(() => props.size.cols === 1 || props.size.rows === 1)
const largo = computed(() => props.size.cols > 2)
const onde = ref('all')
const lugares = computed(() => [['all', 'Todas as telas'], ['screen', 'Esta tela'], ...(p.value.desks ? [['desk', 'Esta mesa']] : [])])
const lugar = computed(() => (largo.value && lugares.value.some(([id]) => id === onde.value) ? onde.value : 'all'))

// Com mais perfis do que cabem, a lista rola: o atual fica à vista.
const rolagem = ref(null)
function mostrarAtual() {
  const atual = rolagem.value?.querySelector('[aria-pressed="true"]')
  if (atual) rolagem.value.scrollTop = atual.offsetTop - rolagem.value.offsetTop - (rolagem.value.clientHeight - atual.offsetHeight) / 2
}
onMounted(mostrarAtual)
watch(() => [p.value?.current, props.size.cols, interativo.value], mostrarAtual, { flush: 'post' })

// Perfil escolhido que não tem este widget aqui: pergunta antes de trocar.
const duvida = ref(null)
const mesmo = (id) => (lugar.value === 'all' ? id === p.value.active && !p.value.fixed : id === p.value.current && p.value.fixed === lugar.value)
function trocar(id, levar) {
  duvida.value = null
  pedir('switch', { id, where: lugar.value, widget: levar ? ESTE : '' })
}
function tocar(x) {
  if (mesmo(x.id)) return
  if (x.widgets?.includes(ESTE)) trocar(x.id)
  else duvida.value = x
}
</script>

<template>
<div v-if="!p" class="card"><strong>Perfil</strong><p class="antigo">Precisa do DeskWeb 0.35 ou mais novo.</p></div>
  <div v-else-if="pequeno" class="card" :class="size.cols === 1 ? 'mini' : 'larga'">
    <span class="disco grande" :style="{ background: cor(p.current) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(p.current)" /></svg></span>
    <div class="corta"><div class="nome corta">{{ nome(p.current) }}</div><p class="corta">{{ size.cols === 1 ? curto : motivo }}</p></div>
  </div>
  <div v-else-if="!interativo" class="card leitura">
    <header><strong>Perfil</strong></header>
    <div class="centro"><span class="disco" :style="{ background: cor(p.current) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(p.current)" /></svg></span><div class="nome corta">{{ nome(p.current) }}</div><p class="corta">{{ motivo }}</p></div>
  </div>
  <div v-else-if="duvida" class="card">
    <div class="titulo"><span class="disco" :style="{ background: cor(duvida.id) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(duvida.id)" /></svg></span><strong class="corta">Trocar para {{ duvida.name }}?</strong></div>
    <p v-if="duvida.widgets">Esse perfil não tem este widget. Sem ele, a volta é pelo menu do DeskWeb.</p>
    <p v-else>Esse perfil não mostra widgets nesta tela. A volta é pelo menu do DeskWeb.</p>
    <div class="opcoes">
      <button v-if="duvida.widgets" type="button" class="inteiro" @click="trocar(duvida.id, true)">Levar o widget e trocar</button>
      <button type="button" @click="trocar(duvida.id)">{{ duvida.widgets ? 'Só trocar' : 'Trocar' }}</button>
      <button type="button" @click="duvida = null">Cancelar</button>
    </div>
  </div>
  <div v-else class="card">
    <header><strong>Perfil</strong><span>{{ motivo }}</span></header>
    <div ref="rolagem" class="perfis" :class="{ blocos: largo }">
      <button v-for="x in lista" :key="x.id" type="button" :aria-pressed="x.id === p.current" @click="tocar(x)">
        <span class="disco" :style="{ background: cor(x.id) }"><svg viewBox="0 0 20 20" aria-hidden="true"><path :d="icone(x.id)" /></svg></span><span class="corta">{{ x.name }}</span>
        <svg v-if="!largo && x.id === p.current" class="visto" viewBox="0 0 16 16" aria-hidden="true"><path d="m3.5 8.5 3 3 6-6.5" /></svg>
      </button>
    </div>
    <div v-if="largo" class="onde" role="group" aria-label="Onde trocar">
      <button v-for="[id, texto] in lugares" :key="id" type="button" :aria-pressed="id === lugar" @click="onde = id">{{ texto }}</button>
    </div>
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
.nome { font-size: min(24px, 10cqw); line-height: 1.25; font-weight: 500; }
.larga { flex-direction: row; align-items: center; gap: 14px; }
.larga .disco { width: min(52px, 56cqh); height: min(52px, 56cqh); }
.mini { justify-content: space-between; padding: 12px 14px; }
.mini .disco { width: 34%; height: auto; aspect-ratio: 1; }
.mini .nome { font-size: min(15px, 15cqw); font-weight: 600; }
.mini p { font-size: 12px; line-height: 16px; }
.centro { flex: 1; min-height: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; }
.centro .disco { width: min(84px, 34cqh); height: min(84px, 34cqh); margin-bottom: 10px; }
.centro > .corta { max-width: 100%; }
.perfis { flex: 1; min-height: 0; margin-top: 8px; display: flex; flex-direction: column; gap: 4px; overflow-y: auto; scrollbar-width: none; }
.perfis button { flex: 1 0 34px; max-height: 48px; display: flex; align-items: center; gap: 10px; min-width: 0; padding: 0 10px 0 8px; border-radius: 12px; background: rgba(255, 255, 255, 0.07); font-weight: 500; font-size: 14px; text-align: left; line-height: 18px; }
.perfis button[aria-pressed='true'] { background: rgba(255, 255, 255, 0.24); font-weight: 600; }
.perfis .corta { flex: 1; }
.visto { width: 16px; height: 16px; stroke-width: 2; }
.perfis.blocos { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); grid-auto-rows: minmax(min(52px, 27cqh), 1fr); gap: 6px; }
.blocos .disco { width: min(26px, 13cqh); height: min(26px, 13cqh); }
.blocos button { max-height: none; flex-direction: column; justify-content: center; gap: min(4px, 1.2cqh); padding: 0 6px; font-size: 13px; line-height: 16px; }
.blocos .corta { flex: none; max-width: 100%; }
.onde { flex: none; display: flex; gap: 2px; margin-top: 8px; border-radius: 12px; background: rgba(0, 0, 0, 0.28); }
.onde button { flex: 1; min-width: 0; height: min(44px, 17cqh); padding: 0 2px; border-radius: 10px; background: transparent; font-size: min(12px, 3.6cqw); font-weight: 500; white-space: nowrap; }
.onde button[aria-pressed='true'] { background: rgba(255, 255, 255, 0.24); font-weight: 600; }
.titulo { display: flex; align-items: center; gap: 10px; margin-bottom: 8px; font-size: min(17px, 7cqw); line-height: 22px; }
.opcoes { display: grid; grid-template-columns: 1fr 1fr; gap: 6px; margin-top: auto; }
.opcoes button { height: min(44px, 17cqh); padding: 0 6px; border-radius: 12px; background: rgba(255, 255, 255, 0.16); white-space: nowrap; }
.inteiro { grid-column: 1 / -1; }
.antigo { margin-top: 6px; }
</style>
