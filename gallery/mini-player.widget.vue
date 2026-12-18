<widget>
{
  "name": "Mini player",
  "description": "Uma faixa fina com o que está tocando, o progresso e o botão de tocar e pausar",
  "icon": "music.note",
  "size": { "default": [4, 1], "min": [3, 1], "max": [8, 1] },
  "options": {
    "botoes": { "type": "toggle", "label": "Anterior e próxima", "default": true }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// context.nowPlaying (Ajustes › Monitoramento › Tocando agora); posição calculada a partir de elapsed e elapsedAt.
const agora = ref(Date.now())
let relogio
onMounted(() => { relogio = setInterval(() => { agora.value = Date.now() }, 1000) })
onUnmounted(() => clearInterval(relogio))

const np = computed(() => props.context?.nowPlaying)
const posicao = computed(() => {
  const n = np.value
  if (!n || n.elapsed == null) return null
  const desde = n.playing && n.elapsedAt ? Math.max(0, (agora.value - n.elapsedAt) / 1000) * (n.rate || 1) : 0
  const p = n.elapsed + desde
  return n.duration ? Math.min(p, n.duration) : p
})
const fracao = computed(() => (np.value?.duration && posicao.value != null ? posicao.value / np.value.duration : 0))
const falta = computed(() => {
  const n = np.value
  if (!n?.duration || posicao.value == null) return ''
  const s = Math.max(0, Math.floor(n.duration - posicao.value))
  const h = Math.floor(s / 3600)
  const m = Math.floor((s % 3600) / 60)
  const ss = String(s % 60).padStart(2, '0')
  return h ? `-${h}:${String(m).padStart(2, '0')}:${ss}` : `-${m}:${ss}`
})
const botoesExtras = computed(() => props.options.botoes !== false && props.size.cols >= 4)
const aviso = computed(() => {
  if (!props.context) return ''
  if (np.value === undefined) return 'Atualize o DeskWeb para ver o que está tocando (0.32 ou mais nova).'
  return 'Nada tocando agora'
})

function media(acao) {
  window.deskweb?.media?.(acao)
}
</script>

<template>
  <div class="card" :class="{ vazio: !np }">
    <template v-if="np">
      <div class="capa">
        <img v-if="np.artwork" :src="np.artwork" alt="" />
        <svg v-else viewBox="0 0 24 24" aria-hidden="true"><path d="M9 18V6l11-2v12M9 18a3 3 0 1 1-3-3 3 3 0 0 1 3 3Zm11-2a3 3 0 1 1-3-3 3 3 0 0 1 3 3Z" /></svg>
      </div>
      <div class="meio">
        <div class="texto">
          <b :title="np.title">{{ np.title || 'Sem título' }}</b>
          <span v-if="np.artist">{{ np.artist }}</span>
          <em v-if="falta">{{ falta }}</em>
        </div>
        <div class="linha"><i :style="{ width: `${fracao * 100}%` }" /></div>
      </div>
      <div class="controles">
        <button v-if="botoesExtras" class="botao" title="Anterior" @click.stop="media('previous')"><svg viewBox="0 0 24 24"><path d="M6 5h2v14H6zM9.5 12 19 5v14z" /></svg></button>
        <button class="botao principal" :title="np.playing ? 'Pausar' : 'Tocar'" @click.stop="media('toggle')">
          <svg viewBox="0 0 24 24"><path v-if="np.playing" d="M7 5h4v14H7zM13 5h4v14h-4z" /><path v-else d="M8 5v14l11-7z" /></svg>
        </button>
        <button v-if="botoesExtras" class="botao" title="Próxima" @click.stop="media('next')"><svg viewBox="0 0 24 24"><path d="M16 5h2v14h-2zM14.5 12 5 19V5z" /></svg></button>
      </div>
    </template>
    <p v-else class="aviso">{{ aviso }}</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; gap: 12px; padding: 10px 12px; }
.card.vazio { justify-content: center; }
.capa { flex: none; height: min(100%, 64px); aspect-ratio: 1; border-radius: 6px; overflow: hidden; background: rgba(255, 255, 255, 0.08); display: grid; place-items: center; }
.capa img { width: 100%; height: 100%; object-fit: cover; display: block; }
.capa svg { width: 50%; height: 50%; fill: none; stroke: rgba(255, 255, 255, 0.55); stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }
.meio { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 7px; }
.texto { display: flex; align-items: baseline; gap: 8px; min-width: 0; }
.texto b { font-size: 13px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex: 0 1 auto; }
.texto span { font-size: 12px; opacity: 0.65; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex: 0 2 auto; }
.texto em { margin-left: auto; flex: none; font-style: normal; font-size: 11px; opacity: 0.55; font-variant-numeric: tabular-nums; }
.linha { height: 3px; border-radius: 2px; background: rgba(255, 255, 255, 0.15); overflow: hidden; }
.linha i { display: block; height: 100%; background: #f4f4f5; transition: width 1s linear; }
.controles { flex: none; display: flex; align-items: center; gap: 4px; }
.botao { all: unset; cursor: pointer; display: grid; place-items: center; width: 26px; height: 26px; border-radius: 50%; color: #f4f4f5; opacity: 0.85; }
.botao:hover { opacity: 1; background: rgba(255, 255, 255, 0.1); }
.botao.principal { width: 30px; height: 30px; background: rgba(255, 255, 255, 0.14); }
.botao svg { width: 14px; height: 14px; fill: currentColor; }
.botao.principal svg { width: 16px; height: 16px; }
.aviso { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
