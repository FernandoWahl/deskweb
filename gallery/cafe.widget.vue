<widget>
{
  "name": "Café",
  "description": "Quantos cafés você tomou hoje, o limite do dia e a hora do último",
  "icon": "cup.and.saucer",
  "size": { "default": [2, 2], "min": [1, 1], "max": [4, 3] },
  "options": {
    "limite": {"type": "number", "label": "Limite do dia", "unit": "cafés", "default": 4, "min": 1, "max": 12, "step": 1}
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Os registros ficam no armazenamento da página do DeskWeb, só neste computador e fora do backup do app. A chave não muda
// entre versões do widget. Antes de gravar lê de novo: o mesmo widget pode estar em outra tela ou em outro perfil.
const chave = () => 'deskweb.registros.cafe'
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
const duracao = (min) => (min < 60 ? `${min} min` : `${Math.floor(min / 60)} h ${String(min % 60).padStart(2, '0')}`)

const alvo = computed(() => Math.max(1, props.options.limite))
const excesso = computed(() => total.value - alvo.value)
const tom = computed(() => (excesso.value > 0 ? 'passou' : ''))
const lado = computed(() => `${total.value} de ${alvo.value}`)
const curto = computed(() => `de ${alvo.value}`)
const frase = computed(() => {
  if (excesso.value > 0) return `${excesso.value} acima do seu limite`
  if (!ultimo.value) return 'Nenhum café hoje'
  const min = Math.max(0, Math.floor((agora.value - ultimo.value) / 60000))
  if (estreito.value) return `Último às ${hora(ultimo.value)}`
  return `Último às ${hora(ultimo.value)}, ${min ? `há ${duracao(min)}` : 'agora'}`
})
const resumo = computed(() => {
  const n = semana.value.dias.filter((d) => d.valor > alvo.value).length
  return n ? `Acima do limite em ${n} ${n === 1 ? 'dia' : 'dias'}` : 'Dentro do limite'
})
// Uma xícara por café, até 12 no desenho; o texto traz a conta certa.
const xicaras = computed(() => {
  const n = Math.min(12, Math.max(alvo.value, total.value))
  return { colunas: n <= 4 ? 4 : Math.ceil(n / 2), itens: Array.from({ length: n }, (_, i) => (i >= total.value ? '' : i >= alvo.value ? 'tomada extra' : 'tomada')) }
})
</script>

<template>
  <div class="card" :class="forma">
    <div class="painel">
      <header><strong>Café</strong><span v-if="forma !== 'mini'" :class="tom">{{ lado }}</span></header>
      <div v-if="forma === 'cheia' || forma === 'grafico'" class="xicaras" aria-hidden="true" :style="{ gridTemplateColumns: `repeat(${xicaras.colunas}, minmax(0, 1fr))` }">
        <svg v-for="(x, i) in xicaras.itens" :key="i" viewBox="0 0 44 44" :class="x"><path class="copo" d="M8 15h22v11a8 8 0 0 1-8 8h-6a8 8 0 0 1-8-8z" /><path d="M30 18h3a4.5 4.5 0 0 1 0 9h-3M6 38.5h26M15 6v4M23 6v4" /></svg>
      </div>
      <div v-else class="valor" :class="tom">{{ total }}</div>
      <p :class="tom">{{ semEspaco ? 'Sem espaço para guardar' : forma === 'mini' || forma === 'larga' ? curto : frase }}</p>
      <template v-if="interativo && forma === 'mini'">
        <button type="button" class="tudo" :aria-label="`Somar 1 café`" @click="somar(1)" />
        <button type="button" class="desfazer" aria-label="Desfazer o último registro" title="Desfazer" :disabled="!hoje.length" @click="desfazer">
          <svg viewBox="0 0 18 18" aria-hidden="true"><path d="M6.5 3.5 3 7l3.5 3.5M3 7h7.5a4 4 0 0 1 0 8H7" /></svg>
        </button>
      </template>
      <div v-else-if="interativo" class="botoes">
        <button type="button" class="desfazer" aria-label="Desfazer o último registro" title="Desfazer" :disabled="!hoje.length" @click="desfazer">
          <svg viewBox="0 0 18 18" aria-hidden="true"><path d="M6.5 3.5 3 7l3.5 3.5M3 7h7.5a4 4 0 0 1 0 8H7" /></svg>
        </button>
        <button type="button" class="somar" @click="somar(1)">+1 café</button>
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
.dias b { width: 100%; min-height: 3px; border-radius: 3px; background: #ffb566; opacity: 0.6; }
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
.xicaras { display: grid; gap: 6px 8px; margin: min(14px, 5cqh) 0 min(10px, 4cqh); }
.xicaras svg { width: 100%; max-width: 44px; max-height: 20cqh; fill: none; stroke: rgba(255, 255, 255, 0.6); stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
.xicaras .tomada { stroke: #ffb566; }
.xicaras .extra { stroke: #ff8a70; }
.xicaras .tomada .copo { fill: #ffb566; }
.xicaras .extra .copo { fill: #ff8a70; }
</style>
