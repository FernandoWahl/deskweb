<widget>
{
  "name": "Capa",
  "description": "A capa do que está tocando ocupando o widget; no modo interação, título e controles por cima",
  "icon": "photo",
  "size": { "default": [2, 2], "min": [1, 1], "max": [4, 4] },
  "options": {
    "titulo": { "type": "choice", "label": "Título", "default": "interacao", "choices": [
      { "value": "interacao", "label": "Só no modo interação" },
      { "value": "sempre", "label": "Sempre" },
      { "value": "nunca", "label": "Nunca" }
    ] },
    "pausa": { "type": "toggle", "label": "Apagar a capa na pausa", "default": true }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// A capa vem em context.nowPlaying.artwork (data URL, até 320 px). Fundo: a mesma capa borrada, que preenche
// as sobras quando a capa é de vídeo (16:9) num widget quadrado.
const np = computed(() => props.context?.nowPlaying)
const interacao = computed(() => !!props.context?.interactive)
const mostraTitulo = computed(() => {
  const modo = props.options.titulo
  return modo === 'sempre' || (modo !== 'nunca' && interacao.value)
})
const pequeno = computed(() => props.size.cols < 2 || props.size.rows < 2)
const apagada = computed(() => np.value && !np.value.playing && props.options.pausa !== false && !interacao.value)
const aviso = computed(() => {
  if (!props.context) return ''
  if (np.value === undefined) return 'Atualize o DeskWeb (0.32 ou mais nova).'
  return 'Nada tocando agora.'
})

function media(acao) {
  window.deskweb?.media?.(acao)
}
</script>

<template>
  <div class="card" :class="{ apagada, pequeno }">
    <template v-if="np">
      <template v-if="np.artwork">
        <img class="fundo" :src="np.artwork" alt="" />
        <img class="frente" :src="np.artwork" alt="" />
      </template>
      <div v-else class="sem-capa">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 18V6l11-2v12M9 18a3 3 0 1 1-3-3 3 3 0 0 1 3 3Zm11-2a3 3 0 1 1-3-3 3 3 0 0 1 3 3Z" /></svg>
      </div>
      <div v-if="mostraTitulo || interacao" class="sobre">
        <div v-if="mostraTitulo && !pequeno" class="texto">
          <b>{{ np.title || 'Sem título' }}</b>
          <span v-if="np.artist">{{ np.artist }}</span>
        </div>
        <div v-if="interacao" class="controles">
          <button v-if="!pequeno" class="botao" title="Anterior" @click.stop="media('previous')"><svg viewBox="0 0 24 24"><path d="M6 5h2v14H6zM9.5 12 19 5v14z" /></svg></button>
          <button class="botao principal" :title="np.playing ? 'Pausar' : 'Tocar'" @click.stop="media('toggle')">
            <svg viewBox="0 0 24 24"><path v-if="np.playing" d="M7 5h4v14H7zM13 5h4v14h-4z" /><path v-else d="M8 5v14l11-7z" /></svg>
          </button>
          <button v-if="!pequeno" class="botao" title="Próxima" @click.stop="media('next')"><svg viewBox="0 0 24 24"><path d="M16 5h2v14h-2zM14.5 12 5 19V5z" /></svg></button>
        </div>
      </div>
      <span v-if="!np.playing" class="pausa" aria-label="Em pausa"><svg viewBox="0 0 24 24"><path d="M7 5h4v14H7zM13 5h4v14h-4z" /></svg></span>
    </template>
    <p v-else class="aviso">{{ aviso }}</p>
  </div>
</template>

<style>
.card { position: relative; padding: 0; display: grid; place-items: center; }
.fundo { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; filter: blur(22px) saturate(1.4) brightness(0.7); transform: scale(1.3); }
.frente { position: relative; max-width: 100%; max-height: 100%; width: 100%; height: 100%; object-fit: contain; }
.apagada .fundo, .apagada .frente { filter: grayscale(0.6) brightness(0.55); transition: filter 0.6s; }
.apagada .fundo { filter: blur(22px) grayscale(0.6) brightness(0.4); }
.sem-capa { width: 100%; height: 100%; display: grid; place-items: center; background: linear-gradient(135deg, #3a3f5c, #1b1e2b); }
.sem-capa svg { width: 38%; height: 38%; fill: none; stroke: rgba(255, 255, 255, 0.5); stroke-width: 1.4; stroke-linecap: round; stroke-linejoin: round; }
.sobre { position: absolute; left: 0; right: 0; bottom: 0; padding: 28px 12px 10px; display: flex; flex-direction: column; gap: 6px; background: linear-gradient(transparent, rgba(0, 0, 0, 0.72)); }
.pequeno .sobre { top: 0; padding: 0; justify-content: center; align-items: center; background: rgba(0, 0, 0, 0.35); }
.texto { display: flex; flex-direction: column; gap: 1px; min-width: 0; }
.texto b, .texto span { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; text-shadow: 0 1px 4px rgba(0, 0, 0, 0.6); }
.texto b { font-size: 14px; font-weight: 600; }
.texto span { font-size: 12px; opacity: 0.8; }
.controles { display: flex; justify-content: center; align-items: center; gap: 16px; }
.botao { all: unset; cursor: pointer; display: grid; place-items: center; width: 28px; height: 28px; border-radius: 50%; color: #fff; }
.botao:hover { background: rgba(255, 255, 255, 0.15); }
.botao.principal { width: 34px; height: 34px; background: rgba(255, 255, 255, 0.2); }
.botao svg { width: 16px; height: 16px; fill: currentColor; }
.pausa { position: absolute; top: 8px; right: 8px; width: 22px; height: 22px; border-radius: 50%; background: rgba(0, 0, 0, 0.45); display: grid; place-items: center; }
.pausa svg { width: 11px; height: 11px; fill: #fff; }
.aviso { margin: 0; padding: 12px; font-size: 12px; opacity: 0.75; text-align: center; }
</style>
