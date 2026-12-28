<widget>
{
  "name": "Água",
  "description": "Quanto você bebeu hoje: o cartão enche até a sua meta",
  "icon": "drop",
  "size": { "default": [2, 2], "min": [1, 1], "max": [4, 3] },
  "options": {
    "meta": {"type": "number", "label": "Meta do dia", "unit": "ml", "default": 2000, "min": 250, "max": 10000, "step": 50, "group": "Meta"},
    "botao1": {"type": "number", "label": "Primeiro botão", "unit": "ml", "default": 200, "min": 10, "max": 2000, "step": 10, "group": "Botões"},
    "botao2": {"type": "number", "label": "Segundo botão", "unit": "ml", "default": 500, "min": 10, "max": 2000, "step": 10, "group": "Botões"}
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Os registros ficam no armazenamento da página do DeskWeb, e o começo da chave os põe no backup do app. A chave não muda
// entre versões do widget. Antes de gravar lê de novo: o mesmo widget pode estar em outra tela ou em outro perfil.
const chave = () => 'deskweb.registros.agua'
const agora = ref(new Date())
const semEspaco = ref(false)

function ler() {
  let bruto = null
  try {
    bruto = localStorage.getItem(chave())
    const salvo = JSON.parse(bruto || '{}')
    if (salvo && typeof salvo === 'object' && !Array.isArray(salvo)) return salvo
  } catch (e) { /* ilegível: guarda uma cópia abaixo, antes que o próximo clique grave por cima */ }
  try { if (bruto) localStorage.setItem(`${chave()}.danificado`, bruto) } catch (e) { /* sem espaço */ }
  return {}
}
const dados = ref(ler())

function mudar(altera) {
  const novo = ler()
  altera(novo)
  try {
    localStorage.setItem(chave(), JSON.stringify(novo))
    semEspaco.value = false
    dados.value = novo
  } catch (e) {
    semEspaco.value = true
  }
}

function atualizar() {
  agora.value = new Date()
  dados.value = ler()
}
let timer
onMounted(() => { timer = setInterval(atualizar, 5000) }) // vira o dia e acompanha as outras telas
onUnmounted(() => clearInterval(timer))

const diaAntes = (n) => new Date(agora.value.getFullYear(), agora.value.getMonth(), agora.value.getDate() - n)
const doDia = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const interativo = computed(() => !!(props.context && props.context.interactive))
const hora = (ms) => props.format.time(new Date(ms))
const numero = (n) => n.toLocaleString(props.format.locale)

// Cada dia guarda os cliques: [[momento em ms, quantidade], ...].
const lista = (origem, d) => (Array.isArray(origem[doDia(d)]) ? origem[doDia(d)] : []).filter((r) => Array.isArray(r) && Number.isFinite(r[1]))
const soma = (d) => lista(dados.value, d).reduce((total, [, n]) => total + n, 0)
const hoje = computed(() => lista(dados.value, agora.value))
const total = computed(() => soma(agora.value))
const ultimo = computed(() => (hoje.value.length ? hoje.value[hoje.value.length - 1][0] : null))

function somar(n) {
  agora.value = new Date()
  mudar((d) => { d[doDia(agora.value)] = [...lista(d, agora.value), [agora.value.getTime(), n]] })
}
function desfazer() {
  agora.value = new Date()
  mudar((d) => { d[doDia(agora.value)] = lista(d, agora.value).slice(0, -1) })
}

const forma = computed(() => (props.size.cols === 1 ? 'mini' : props.size.rows === 1 ? 'larga' : props.size.cols > 2 ? 'grafico' : 'cheia'))
const curta = computed(() => forma.value === 'grafico' && props.size.width < 420) // sem lugar para "seg", só "S"
const estreito = computed(() => forma.value === 'grafico' || props.size.width < 220)
const semana = computed(() => {
  const dias = [6, 5, 4, 3, 2, 1, 0].map((n) => ({ n, data: diaAntes(n), valor: soma(diaAntes(n)) }))
  const teto = Math.max(alvo.value, ...dias.map((d) => d.valor))
  return {
    linha: `${(alvo.value / teto) * 100}%`,
    dias: dias.map((d) => ({ ...d, altura: `${(d.valor / teto) * 100}%`, nome: d.data.toLocaleDateString(props.format.locale, { weekday: curta.value ? 'narrow' : 'short' }).replace('.', '') })),
  }
})

const alvo = computed(() => Math.max(1, props.options.meta))
const parte = computed(() => Math.floor((total.value / alvo.value) * 100))
const cheio = computed(() => `${Math.min(100, parte.value)}%`)
const lado = computed(() => (parte.value >= 100 ? 'Meta batida' : `${parte.value}%`))
const curto = computed(() => `de ${numero(alvo.value)} ml`)
const frase = computed(() => (ultimo.value ? (estreito.value ? curto.value : `${curto.value}, último às ${hora(ultimo.value)}`) : `Meta de ${numero(alvo.value)} ml`))
const tom = ''
const resumo = computed(() => {
  const n = semana.value.dias.filter((d) => d.valor >= alvo.value).length
  return `Meta batida em ${n} ${n === 1 ? 'dia' : 'dias'}`
})
</script>

<template>
  <div class="card" :class="forma">
    <div class="painel">
      <div class="nivel" aria-hidden="true" :style="{ height: cheio, visibility: total ? 'visible' : 'hidden' }">
        <svg viewBox="0 0 252 8" preserveAspectRatio="none"><path class="massa" d="M0 8V4Q31 0 63 4T126 4T189 4T252 4V8Z" /><path class="crista" d="M0 4Q31 0 63 4T126 4T189 4T252 4" /></svg>
      </div>
      <header><strong>Água</strong><span v-if="forma !== 'mini'" :class="tom">{{ lado }}</span></header>
      <div class="valor">{{ numero(total) }}<small>ml</small></div>
      <p :class="tom">{{ semEspaco ? 'Sem espaço para guardar' : forma === 'mini' || forma === 'larga' ? curto : frase }}</p>
      <template v-if="interativo && forma === 'mini'">
        <button type="button" class="tudo" :aria-label="`Somar ${options.botao1} ml`" @click="somar(options.botao1)" />
        <button type="button" class="desfazer" aria-label="Desfazer o último registro" title="Desfazer" :disabled="!hoje.length" @click="desfazer">
          <svg viewBox="0 0 18 18" aria-hidden="true"><path d="M6.5 3.5 3 7l3.5 3.5M3 7h7.5a4 4 0 0 1 0 8H7" /></svg>
        </button>
      </template>
      <div v-else-if="interativo" class="botoes">
        <button type="button" class="desfazer" aria-label="Desfazer o último registro" title="Desfazer" :disabled="!hoje.length" @click="desfazer">
          <svg viewBox="0 0 18 18" aria-hidden="true"><path d="M6.5 3.5 3 7l3.5 3.5M3 7h7.5a4 4 0 0 1 0 8H7" /></svg>
        </button>
        <button type="button" class="somar" @click="somar(options.botao1)">+{{ numero(options.botao1) }}<span class="ml"> ml</span></button>
        <button type="button" class="somar" @click="somar(options.botao2)">+{{ numero(options.botao2) }}<span class="ml"> ml</span></button>
      </div>
      <div v-else-if="forma === 'cheia'" class="dias" aria-hidden="true">
          <span v-for="d in semana.dias" :key="d.n" :class="{ hoje: !d.n }"><i><b :style="{ height: d.altura }" :class="{ vazio: !d.valor }" /></i>{{ d.nome }}</span>
        </div>
    </div>
    <section v-if="forma === 'grafico'" class="semana">
      <header><strong>Últimos 7 dias</strong></header>
      <p>{{ resumo }}</p>
      <div class="barras">
        <em aria-hidden="true" :style="{ bottom: `calc(18px + (100% - 18px) * ${parseFloat(semana.linha) / 100})` }" />
        <div class="dias" aria-hidden="true">
          <span v-for="d in semana.dias" :key="d.n" :class="{ hoje: !d.n }"><i><b :style="{ height: d.altura }" :class="{ vazio: !d.valor }" /></i>{{ d.nome }}</span>
        </div>
      </div>
    </section>
  </div>
</template>

<style>
.card { position: relative; display: flex; padding: 0; font-size: 13px; line-height: 18px; }
.painel { position: relative; flex: 1; min-width: 0; display: flex; flex-direction: column; padding: 14px 16px; overflow: hidden; }
.painel > * { position: relative; }
header { display: flex; justify-content: space-between; gap: 8px; white-space: nowrap; }
strong { font-weight: 600; overflow: hidden; text-overflow: ellipsis; }
header span, p { opacity: 0.9; font-variant-numeric: tabular-nums; }
p { margin: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.passou { color: #ff8a70; opacity: 1; }
.valor { display: flex; align-items: baseline; gap: 5px; margin-top: min(14px, 5cqh); font-size: min(46px, 19cqw); line-height: 1.1; font-weight: 300; font-variant-numeric: tabular-nums; white-space: nowrap; }
.valor small { font-size: 0.4em; opacity: 0.85; overflow: hidden; text-overflow: ellipsis; }
button { font: 600 13px/1 Inter, -apple-system, 'Segoe UI', sans-serif; color: #fff; border: 0; cursor: pointer; }
button:not(:disabled):hover { filter: brightness(1.2); }
button:disabled { opacity: 0.45; cursor: default; }
button:focus-visible { outline: 2px solid #60cdff; outline-offset: 2px; }
.botoes { display: flex; gap: 8px; margin-top: auto; }
.botoes button { height: 40px; border-radius: 12px; }
.somar { flex: 1 1 0; min-width: 0; padding: 0 4px; background: rgba(255, 255, 255, 0.14); white-space: nowrap; }
.desfazer { flex: none; display: grid; place-items: center; width: 40px; padding: 0; background: rgba(255, 255, 255, 0.1); }
.desfazer svg { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 1.7; stroke-linecap: round; stroke-linejoin: round; }
.dias { display: flex; gap: 6px; margin-top: auto; }
.dias span { flex: 1 1 0; min-width: 0; text-align: center; font-size: 11px; line-height: 14px; opacity: 0.9; }
.dias .hoje { font-weight: 600; opacity: 1; }
.dias i { display: flex; align-items: flex-end; height: 26px; margin-bottom: 4px; }
.dias b { width: 100%; min-height: 3px; border-radius: 3px; background: #8fd0ff; opacity: 0.6; }
.dias .hoje b { opacity: 1; }
.dias .vazio { min-height: 2px; background: rgba(255, 255, 255, 0.4); }
.grafico .painel { flex: 0 0 46%; padding-right: 12px; }
.grafico .valor { font-size: min(38px, 10cqw); }
.semana { flex: 1; min-width: 0; display: flex; flex-direction: column; padding: 14px 16px; }
.semana p { white-space: normal; font-size: 12px; line-height: 16px; }
.barras { position: relative; flex: 1; min-height: 0; margin-top: 12px; display: flex; }
.barras em { position: absolute; left: 0; right: 0; border-top: 1px dashed rgba(255, 255, 255, 0.7); }
.barras .dias { flex: 1; min-width: 0; gap: 2px; margin: 0; }
.barras .dias span { display: flex; flex-direction: column; }
.barras .dias i { flex: 1; height: auto; min-height: 0; justify-content: center; }
.barras .dias b { max-width: 16px; }
.larga .painel { justify-content: center; }
.larga header, .larga .valor, .larga p { padding-right: 42%; }
.larga header span { display: none; }
.larga .valor { margin-top: 2px; font-size: min(32px, 13cqw); }
.larga .valor small { display: none; }
.larga .botoes { position: absolute; right: 14px; top: 50%; margin: -20px 0 0; }
.larga .desfazer { width: 32px; }
.larga .somar ~ .somar { display: none; }
@container (max-width: 235px) { .larga .desfazer { display: none; } }
.larga .somar { padding: 0 14px; }
.mini .painel { padding: 10px 12px; }
.mini .valor { margin-top: 3px; font-size: min(28px, 24cqw); line-height: 1.3; }
.mini .valor small { display: none; }
.mini p { font-size: 12px; line-height: 16px; }
.mini .tudo { position: absolute; inset: 0; border-radius: 18px; background: transparent; }
.mini .tudo:hover { background: rgba(255, 255, 255, 0.08); }
.mini .desfazer { position: absolute; right: 6px; bottom: 6px; width: 28px; height: 28px; border-radius: 9px; background: rgba(255, 255, 255, 0.18); }
.mini .desfazer:disabled { display: none; }
.mini .desfazer svg { width: 15px; height: 15px; }
@container (max-height: 100px) {
  .mini p, .larga p { display: none; }
  .mini .desfazer { right: 5px; bottom: 5px; width: 22px; height: 22px; border-radius: 7px; }
}
@container (max-height: 190px) and (min-height: 121px) { .botoes button { height: 34px; } .dias i { height: 18px; } .barras .dias i { height: auto; } }
.nivel { position: absolute; left: 0; bottom: 0; width: 100%; background: rgba(10, 132, 255, 0.55); transition: height 0.5s ease; }
.nivel svg { position: absolute; left: 0; top: -7.5px; width: 100%; height: 8px; }
.massa { fill: rgba(10, 132, 255, 0.55); }
.crista { fill: none; stroke: #a9deff; stroke-width: 1.5; }
.cheia .dias b, .cheia .dias .vazio { background: #d6efff; }
.grafico .somar ~ .somar { display: none; }
@container (max-width: 235px) { .cheia .ml { display: none; } }
@media (prefers-reduced-motion: reduce) { .nivel { transition: none; } }
</style>
