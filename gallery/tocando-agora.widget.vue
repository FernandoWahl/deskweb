<widget>
{
  "name": "Tocando agora",
  "description": "Música ou vídeo tocando no computador, com capa, tempo e controles",
  "icon": "play.circle",
  "size": { "default": [3, 2], "min": [2, 1], "max": [5, 3] },
  "options": {
    "app": { "type": "toggle", "label": "Mostrar o app", "default": true },
    "tempo": { "type": "choice", "label": "Tempo", "default": "restante", "choices": [
      { "value": "restante", "label": "Quanto falta" },
      { "value": "total", "label": "Duração total" }
    ] }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// O que toca chega em context.nowPlaying (Ajustes › Monitoramento › Tocando agora). A posição não vem a cada
// segundo: calcula aqui a partir de elapsed, elapsedAt e rate. Os botões mandam deskweb.media(...) (modo interação).
const agora = ref(Date.now())
let relogio
onMounted(() => { relogio = setInterval(() => { agora.value = Date.now() }, 500) })
onUnmounted(() => clearInterval(relogio))

const np = computed(() => props.context?.nowPlaying)
const aviso = computed(() => {
  if (!props.context) return ''
  if (np.value === undefined) return 'Atualize o DeskWeb para ver o que está tocando (versão 0.32 ou mais nova).'
  if (np.value === null) return 'Nada tocando agora.'
  return ''
})
const dica = computed(() => np.value === null ? 'Precisa de Tocando agora ligado em Ajustes › Monitoramento.' : '')

const posicao = computed(() => {
  const n = np.value
  if (!n || n.elapsed == null) return null
  const desde = n.playing && n.elapsedAt ? Math.max(0, (agora.value - n.elapsedAt) / 1000) * (n.rate || 1) : 0
  const p = n.elapsed + desde
  return n.duration ? Math.min(p, n.duration) : p
})
const fracao = computed(() => (np.value?.duration && posicao.value != null ? posicao.value / np.value.duration : 0))

function tempo(segundos) {
  const s = Math.max(0, Math.floor(segundos))
  const h = Math.floor(s / 3600)
  const m = Math.floor((s % 3600) / 60)
  const ss = String(s % 60).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${ss}` : `${m}:${ss}`
}
const fim = computed(() => {
  const n = np.value
  if (!n?.duration) return n && n.elapsed != null ? 'ao vivo' : ''
  return props.options.tempo === 'total' ? tempo(n.duration) : `-${tempo(n.duration - (posicao.value || 0))}`
})

const subtitulo = computed(() => {
  const n = np.value
  if (!n) return ''
  const partes = [n.artist, n.kind === 'music' ? n.album : null].filter(Boolean)
  return partes.join(' — ')
})

const compacto = computed(() => props.size.rows < 2)

function media(acao, posicaoEmSegundos) {
  window.deskweb?.media?.(acao, posicaoEmSegundos)
}

/** Clique na barra: vai para aquele ponto. */
function pular(evento) {
  const n = np.value
  if (!n?.duration) return
  const caixa = evento.currentTarget.getBoundingClientRect()
  const f = Math.min(1, Math.max(0, (evento.clientX - caixa.left) / caixa.width))
  media('seek', f * n.duration)
}
</script>

<template>
  <div class="card" :class="{ compacto, vazio: !np }">
    <template v-if="np">
      <div class="topo">
        <div class="capa" :class="{ video: np.kind === 'video' }">
          <img v-if="np.artwork" :src="np.artwork" alt="" />
          <svg v-else viewBox="0 0 24 24" aria-hidden="true"><path d="M9 18V6l11-2v12M9 18a3 3 0 1 1-3-3 3 3 0 0 1 3 3Zm11-2a3 3 0 1 1-3-3 3 3 0 0 1 3 3Z" /></svg>
        </div>
        <div class="texto">
          <b :title="np.title">{{ np.title || 'Sem título' }}</b>
          <span v-if="subtitulo" :title="subtitulo">{{ subtitulo }}</span>
          <small v-if="options.app !== false && np.app && !compacto">{{ np.app.name }}</small>
        </div>
        <button v-if="compacto" class="botao principal" :title="np.playing ? 'Pausar' : 'Tocar'" @click.stop="media('toggle')">
          <svg viewBox="0 0 24 24"><path v-if="np.playing" d="M7 5h4v14H7zM13 5h4v14h-4z" /><path v-else d="M8 5v14l11-7z" /></svg>
        </button>
      </div>
      <div v-if="compacto" class="linha"><i :style="{ width: `${fracao * 100}%` }" /></div>
      <template v-else>
        <div class="progresso">
          <div class="barra" :class="{ ativa: !!np.duration }" @click.stop="pular"><i :style="{ width: `${fracao * 100}%` }" /></div>
          <div class="tempos"><span>{{ posicao != null ? tempo(posicao) : '' }}</span><span>{{ fim }}</span></div>
        </div>
        <div class="controles">
          <button class="botao" title="Anterior" @click.stop="media('previous')"><svg viewBox="0 0 24 24"><path d="M6 5h2v14H6zM9.5 12 19 5v14z" /></svg></button>
          <button class="botao principal" :title="np.playing ? 'Pausar' : 'Tocar'" @click.stop="media('toggle')">
            <svg viewBox="0 0 24 24"><path v-if="np.playing" d="M7 5h4v14H7zM13 5h4v14h-4z" /><path v-else d="M8 5v14l11-7z" /></svg>
          </button>
          <button class="botao" title="Próxima" @click.stop="media('next')"><svg viewBox="0 0 24 24"><path d="M16 5h2v14h-2zM14.5 12 5 19V5z" /></svg></button>
        </div>
      </template>
    </template>
    <template v-else>
      <p class="aviso">{{ aviso }}</p>
      <p v-if="dica && !compacto" class="dica">{{ dica }}</p>
    </template>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: space-between; gap: 8px; }
.card.compacto { padding: 10px 12px; gap: 6px; justify-content: center; }
.card.vazio { justify-content: center; align-items: center; text-align: center; gap: 4px; }
.topo { display: flex; align-items: center; gap: 12px; min-height: 0; flex: 1; }
.capa { flex: none; height: min(100%, 44cqh, 96px); aspect-ratio: 1; border-radius: 8px; overflow: hidden; background: rgba(255, 255, 255, 0.08); display: grid; place-items: center; box-shadow: 0 4px 14px rgba(0, 0, 0, 0.35); }
.compacto .capa { height: min(100%, 60cqh); border-radius: 6px; }
.capa.video { aspect-ratio: 16 / 9; }
.capa img { width: 100%; height: 100%; object-fit: cover; display: block; }
.capa svg { width: 46%; height: 46%; fill: none; stroke: rgba(255, 255, 255, 0.55); stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }
.texto { min-width: 0; flex: 1; display: flex; flex-direction: column; gap: 2px; }
.texto b, .texto span, .texto small { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.texto b { font-size: 15px; font-weight: 600; }
.texto span { font-size: 13px; opacity: 0.75; }
.texto small { font-size: 11px; opacity: 0.5; }
.compacto .texto b { font-size: 13px; }
.compacto .texto span { font-size: 11px; }
.progresso { display: flex; flex-direction: column; gap: 4px; }
.barra { height: 4px; border-radius: 2px; background: rgba(255, 255, 255, 0.15); overflow: hidden; }
.barra.ativa { cursor: pointer; padding: 4px 0; background-clip: content-box; margin: -4px 0; }
.barra i, .linha i { display: block; height: 100%; background: #f4f4f5; border-radius: 2px; transition: width 0.5s linear; }
.linha { height: 3px; border-radius: 2px; background: rgba(255, 255, 255, 0.15); overflow: hidden; }
.tempos { display: flex; justify-content: space-between; font-size: 10px; opacity: 0.6; font-variant-numeric: tabular-nums; }
.controles { display: flex; justify-content: center; align-items: center; gap: 18px; }
.botao { all: unset; cursor: pointer; display: grid; place-items: center; width: 28px; height: 28px; border-radius: 50%; color: #f4f4f5; opacity: 0.85; }
.botao:hover { opacity: 1; background: rgba(255, 255, 255, 0.1); }
.botao.principal { width: 34px; height: 34px; background: rgba(255, 255, 255, 0.14); }
.compacto .botao.principal { flex: none; width: 30px; height: 30px; }
.botao svg { width: 16px; height: 16px; fill: currentColor; }
.botao.principal svg { width: 18px; height: 18px; }
.aviso { margin: 0; font-size: 13px; opacity: 0.8; }
.dica { margin: 0; font-size: 11px; opacity: 0.55; }
</style>
