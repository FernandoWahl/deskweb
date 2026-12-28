<widget>
{
  "name": "Pausas",
  "description": "Há quanto tempo você não levanta, no horário que escolher",
  "icon": "figure.walk",
  "size": { "default": [2, 2], "min": [1, 1], "max": [3, 2] },
  "options": {
    "avisar": {"type": "number", "label": "Destacar depois de", "unit": "min", "default": 60, "min": 10, "max": 240, "step": 5, "group": "Aviso"},
    "inicio": {"type": "text", "label": "Começar às", "default": "09:00", "format": "time", "placeholder": "09:00", "group": "Horário"},
    "fim": {"type": "text", "label": "Parar às", "default": "18:00", "format": "time", "placeholder": "18:00", "group": "Horário"}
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
const chave = () => 'deskweb.registros.pausas'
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
const duracao = (min) => (min < 60 ? `${min} min` : `${Math.floor(min / 60)} h ${String(min % 60).padStart(2, '0')}`)

// Cada dia guarda os momentos em que a pessoa levantou, em ms.
const lista = (origem, d) => (Array.isArray(origem[doDia(d)]) ? origem[doDia(d)] : []).filter(Number.isFinite)
const hoje = computed(() => lista(dados.value, agora.value))
const as = (texto, padrao) => {
  const m = /^(\d{1,2}):(\d{2})$/.exec(texto || '')
  const d = agora.value
  return new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, m ? Number(m[1]) * 60 + Number(m[2]) : padrao).getTime()
}
const inicio = computed(() => as(props.options.inicio, 540))
const fim = computed(() => as(props.options.fim, 1080))
const fora = computed(() => agora.value < inicio.value || agora.value >= fim.value)
const desde = computed(() => Math.max(inicio.value, hoje.value.length ? hoje.value[hoje.value.length - 1] : 0))
const minutos = computed(() => Math.max(0, Math.floor((agora.value - desde.value) / 60000)))
const parte = computed(() => (fora.value ? 0 : Math.min(1, minutos.value / Math.max(1, props.options.avisar))))
const passou = computed(() => parte.value >= 1)
const frase = computed(() => {
  if (semEspaco.value) return 'Sem espaço para guardar'
  if (fora.value) return `Das ${hora(inicio.value)} às ${hora(fim.value)}`
  return passou.value ? 'Hora de levantar' : `${props.size.rows === 1 || props.size.width < 220 ? '' : 'sem levantar, '}desde ${hora(desde.value)}`
})

function levantar() {
  agora.value = new Date()
  mudar((d) => { d[doDia(agora.value)] = [...lista(d, agora.value), agora.value.getTime()] })
}
function desfazer() {
  agora.value = new Date()
  mudar((d) => { d[doDia(agora.value)] = lista(d, agora.value).slice(0, -1) })
}
</script>

<template>
  <div class="card" :class="{ mini: size.cols === 1, larga: size.cols > 1 && size.rows === 1 }">
    <header><strong>Pausas</strong><span v-if="size.cols > 1 && size.rows > 1">{{ hoje.length }} hoje</span></header>
    <div class="valor" :class="{ passou, fora }">{{ fora ? 'Fora do horário' : duracao(minutos) }}</div>
    <p :class="{ passou }">{{ frase }}</p>
    <div class="barra" aria-hidden="true"><i :class="{ cheia: passou }" :style="{ width: `${parte * 100}%` }" /></div>
    <button v-if="interativo && size.cols === 1" type="button" class="tudo" aria-label="Levantei agora" @click="levantar" />
    <div v-else-if="interativo && size.rows > 1" class="botoes">
        <button type="button" class="desfazer" aria-label="Desfazer o último registro" title="Desfazer" :disabled="!hoje.length" @click="desfazer">
          <svg viewBox="0 0 18 18" aria-hidden="true"><path d="M6.5 3.5 3 7l3.5 3.5M3 7h7.5a4 4 0 0 1 0 8H7" /></svg>
        </button>
        <button type="button" class="somar" @click="levantar">{{ size.width < 220 ? 'Levantei' : 'Levantei agora' }}</button>
    </div>
    <button v-else-if="interativo" type="button" class="somar" @click="levantar">Levantei</button>
  </div>
</template>

<style>
.card { position: relative; display: flex; flex-direction: column; font-size: 13px; line-height: 18px; }
header { display: flex; justify-content: space-between; gap: 8px; }
strong { font-weight: 600; }
header span, p { opacity: 0.9; }
p { margin: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.valor { margin-top: min(14px, 5cqh); font-size: min(46px, 17cqw); line-height: 1.1; font-weight: 300; font-variant-numeric: tabular-nums; }
.fora { font-size: 20px; }
.passou { color: #ff8a70; opacity: 1; }
.barra { flex: none; height: 6px; margin-top: min(12px, 5cqh); border-radius: 3px; background: rgba(255, 255, 255, 0.2); }
.barra i { display: block; height: 100%; border-radius: 3px; background: #ffb566; }
.barra .cheia { background: #ff8a70; }
button { font: 600 13px/1 Inter, -apple-system, 'Segoe UI', sans-serif; color: #fff; border: 0; cursor: pointer; }
button:not(:disabled):hover { filter: brightness(1.2); }
button:disabled { opacity: 0.45; cursor: default; }
button:focus-visible { outline: 2px solid #60cdff; outline-offset: 2px; }
.botoes { display: flex; gap: 8px; margin-top: auto; }
.somar, .desfazer { height: 40px; border-radius: 12px; }
.somar { flex: 1; padding: 0 14px; background: rgba(255, 255, 255, 0.14); white-space: nowrap; }
.desfazer { flex: none; display: grid; place-items: center; width: 40px; padding: 0; background: rgba(255, 255, 255, 0.1); }
.desfazer svg { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 1.7; stroke-linecap: round; stroke-linejoin: round; }
.larga { justify-content: center; }
.larga .valor { margin-top: 2px; font-size: min(30px, 12cqw); white-space: nowrap; }
.larga .fora { font-size: min(17px, 7cqw); }
.larga .barra { display: none; }
.larga .somar { position: absolute; right: 14px; top: 50%; margin-top: -20px; }
.larga header { justify-content: flex-start; }
.larga .valor, .larga p { padding-right: 92px; }
.mini { padding: 10px 12px; }
.mini .valor { margin-top: 3px; font-size: min(24px, 20cqw); line-height: 1.4; white-space: nowrap; }
.mini .fora { font-size: 13px; line-height: 17px; white-space: normal; }
.mini p { display: none; }
.mini .barra { height: 4px; margin-top: auto; }
.tudo { position: absolute; inset: 0; border-radius: 18px; background: transparent; }
.tudo:hover { background: rgba(255, 255, 255, 0.08); }
@container (max-height: 100px) { .larga p { display: none; } }
@container (max-height: 190px) and (min-height: 121px) { .somar, .desfazer { height: 34px; } }
</style>
