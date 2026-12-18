<widget>
{
  "name": "Vinil",
  "description": "A capa num disco que gira enquanto toca; arraste a agulha para pular",
  "icon": "opticaldisc",
  "size": { "default": [2, 2], "min": [2, 2], "max": [4, 4] },
  "options": {
    "velocidade": { "type": "choice", "label": "Rotação", "default": "33", "choices": [
      { "value": "33", "label": "33⅓ rpm" },
      { "value": "45", "label": "45 rpm" }
    ] },
    "titulo": { "type": "toggle", "label": "Mostrar o título", "default": true }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// context.nowPlaying (Ajustes › Monitoramento › Tocando agora). No modo interação: clique no disco toca ou pausa,
// e arrastar a agulha vai para outro ponto (deskweb.media('seek', segundos) ao soltar).
const agora = ref(Date.now())
let relogio
onMounted(() => { relogio = setInterval(() => { agora.value = Date.now() }, 1000) })
onUnmounted(() => {
  clearInterval(relogio)
  pararArrasto()
})

const np = computed(() => props.context?.nowPlaying)
const interacao = computed(() => !!props.context?.interactive)
const posicao = computed(() => {
  const n = np.value
  if (!n || n.elapsed == null) return null
  const desde = n.playing && n.elapsedAt ? Math.max(0, (agora.value - n.elapsedAt) / 1000) * (n.rate || 1) : 0
  const p = n.elapsed + desde
  return n.duration ? Math.min(p, n.duration) : p
})
const fracao = computed(() => (np.value?.duration && posicao.value != null ? posicao.value / np.value.duration : 0))

// Geometria em % do palco quadrado: eixo do braço no canto, disco à esquerda.
const EIXO = { x: 88, y: 12 }
const INICIO = 12 // graus: agulha na borda do disco
const FIM = 32 // graus: agulha perto do selo
const DESCANSO = -4 // graus: fora do disco
const arrasto = ref(null) // fração enquanto arrasta

const angulo = computed(() => {
  if (arrasto.value != null) return INICIO + arrasto.value * (FIM - INICIO)
  if (!np.value || (!np.value.playing && !fracao.value)) return DESCANSO
  return INICIO + fracao.value * (FIM - INICIO)
})
const segundos = computed(() => (60 / (props.options.velocidade === '45' ? 45 : 100 / 3)).toFixed(2))

const palco = ref(null)
function fracaoDoPonteiro(evento) {
  const caixa = palco.value.getBoundingClientRect()
  const dx = evento.clientX - (caixa.left + (EIXO.x / 100) * caixa.width)
  const dy = evento.clientY - (caixa.top + (EIXO.y / 100) * caixa.height)
  const graus = (Math.atan2(-dx, dy) * 180) / Math.PI
  return Math.min(1, Math.max(0, (graus - INICIO) / (FIM - INICIO)))
}
function mover(evento) {
  arrasto.value = fracaoDoPonteiro(evento)
}
function soltar() {
  const f = arrasto.value
  pararArrasto()
  if (f != null && np.value?.duration) window.deskweb?.media?.('seek', f * np.value.duration)
}
function pararArrasto() {
  if (typeof window === 'undefined') return
  window.removeEventListener('pointermove', mover)
  window.removeEventListener('pointerup', soltar)
  setTimeout(() => { arrasto.value = null }, 400) // espera o novo estado chegar, sem a agulha voltar e pular
}
function pegar(evento) {
  if (!interacao.value || !np.value?.duration) return
  arrasto.value = fracaoDoPonteiro(evento)
  window.addEventListener('pointermove', mover)
  window.addEventListener('pointerup', soltar)
}
function alternar() {
  if (interacao.value) window.deskweb?.media?.('toggle')
}

function tempo(s) {
  const t = Math.max(0, Math.floor(s))
  return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, '0')}`
}
const rotuloArrasto = computed(() => (arrasto.value != null && np.value?.duration ? tempo(arrasto.value * np.value.duration) : ''))
const aviso = computed(() => {
  if (!props.context) return ''
  if (np.value === undefined) return 'Atualize o DeskWeb (0.32 ou mais nova).'
  return 'Nada tocando agora.'
})
</script>

<template>
  <div class="card">
    <div ref="palco" class="palco" :class="{ tocando: np && np.playing, interacao }">
      <div class="disco" :style="{ animationDuration: `${segundos}s` }" @click.stop="alternar">
        <div class="selo">
          <img v-if="np && np.artwork" :src="np.artwork" alt="" />
        </div>
      </div>
      <div class="braco" :style="{ transform: `rotate(${angulo}deg)` }" :class="{ arrastando: arrasto != null }" @pointerdown.stop.prevent="pegar">
        <span class="cabeca" />
      </div>
      <span class="eixo" />
      <div v-if="np && options.titulo !== false" class="titulo">
        <b>{{ np.title || 'Sem título' }}</b>
        <span v-if="np.artist">{{ np.artist }}</span>
      </div>
      <span v-if="rotuloArrasto" class="rotulo">{{ rotuloArrasto }}</span>
      <p v-if="!np" class="aviso">{{ aviso }}</p>
    </div>
  </div>
</template>

<style>
.card { display: grid; place-items: center; padding: 8px; }
.palco { position: relative; width: min(100cqw, 100cqh); aspect-ratio: 1; }
.disco {
  position: absolute; left: 2%; top: 15%; width: 80%; aspect-ratio: 1; border-radius: 50%;
  background:
    radial-gradient(circle, transparent 36%, rgba(255, 255, 255, 0.05) 37%, transparent 38%, transparent 52%, rgba(255, 255, 255, 0.05) 53%, transparent 54%, transparent 70%, rgba(255, 255, 255, 0.05) 71%, transparent 72%),
    repeating-radial-gradient(circle, #121214 0 1.2%, #1b1b1f 1.2% 2%),
    #111;
  box-shadow: 0 6px 18px rgba(0, 0, 0, 0.5), inset 0 0 0 1px rgba(255, 255, 255, 0.06);
  animation: girar 1.8s linear infinite paused;
}
.disco::after { content: ''; position: absolute; inset: 0; border-radius: 50%; background: conic-gradient(from 30deg, transparent 0 12%, rgba(255, 255, 255, 0.09) 18%, transparent 24% 62%, rgba(255, 255, 255, 0.06) 68%, transparent 74%); }
.tocando .disco { animation-play-state: running; }
.interacao .disco { cursor: pointer; }
.selo { position: absolute; left: 31%; top: 31%; width: 38%; height: 38%; border-radius: 50%; overflow: hidden; background: linear-gradient(135deg, #c0533a, #7a2c4f); box-shadow: 0 0 0 2px rgba(0, 0, 0, 0.4); }
.selo img { width: 100%; height: 100%; object-fit: cover; display: block; }
.selo::after { content: ''; position: absolute; left: 46%; top: 46%; width: 8%; height: 8%; border-radius: 50%; background: #0c0c0e; }
.braco { position: absolute; left: calc(88% - 1.2%); top: 12%; width: 2.4%; height: 62%; border-radius: 2px; transform-origin: 50% 0; background: linear-gradient(90deg, #9a9aa2, #e6e6ea 50%, #8a8a92); box-shadow: 2px 3px 6px rgba(0, 0, 0, 0.45); transition: transform 1.2s ease; }
.braco.arrastando { transition: none; }
.interacao .braco { cursor: grab; }
.braco.arrastando { cursor: grabbing; }
.cabeca { position: absolute; left: -90%; bottom: -4%; width: 280%; height: 11%; border-radius: 2px; background: #2a2a2e; box-shadow: 0 0 0 1px rgba(255, 255, 255, 0.15); }
.eixo { position: absolute; left: calc(88% - 5%); top: calc(12% - 5%); width: 10%; height: 10%; border-radius: 50%; background: radial-gradient(circle, #d8d8dc 30%, #6c6c74 32%, #3a3a40 70%); box-shadow: 0 2px 6px rgba(0, 0, 0, 0.5); }
.titulo { position: absolute; left: 2%; top: 0; width: 74%; display: flex; flex-direction: column; line-height: 1.2; }
.titulo b, .titulo span { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.titulo b { font-size: min(6cqh, 13px); font-weight: 600; }
.titulo span { font-size: min(5cqh, 11px); opacity: 0.65; }
.rotulo { position: absolute; right: 2%; bottom: 2%; padding: 2px 6px; border-radius: 6px; background: rgba(0, 0, 0, 0.6); font-size: 11px; font-variant-numeric: tabular-nums; }
.aviso { position: absolute; left: 4%; right: 4%; top: 0; margin: 0; font-size: 11px; opacity: 0.75; }
@keyframes girar { to { transform: rotate(360deg); } }
</style>
