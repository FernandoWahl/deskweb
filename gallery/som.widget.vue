<widget>
{
  "name": "Som",
  "description": "Volume da saída de som e se está no mudo (só mostra, não altera)",
  "icon": "speaker.wave.2",
  "open": "x-apple.systempreferences:com.apple.Sound-Settings.extension",
  "size": { "default": [1, 1], "min": [1, 1], "max": [2, 1] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const activity = computed(() => props.system && props.system.activity)
const volume = computed(() => (activity.value && activity.value.volume != null ? activity.value.volume : null))
const mudo = computed(() => !!(activity.value && activity.value.muted))
/** Ondas do alto-falante: 0 a 3, conforme o volume. */
const ondas = computed(() => (mudo.value || !volume.value ? 0 : volume.value < 34 ? 1 : volume.value < 67 ? 2 : 3))
</script>

<template>
  <div class="card" :class="{ mudo, largo: size.cols > 1 }">
    <template v-if="volume != null">
      <svg viewBox="0 0 24 24" aria-hidden="true">
        <path class="corpo" d="M4 9h3l5-4v14l-5-4H4z" />
        <path v-if="ondas >= 1" d="M15 9.5a3.5 3.5 0 0 1 0 5" />
        <path v-if="ondas >= 2" d="M17.5 7a7 7 0 0 1 0 10" />
        <path v-if="ondas >= 3" d="M20 4.5a10.5 10.5 0 0 1 0 15" />
        <path v-if="mudo" class="x" d="M16 9l5 6M21 9l-5 6" />
      </svg>
      <div class="info">
        <b>{{ mudo ? 'Mudo' : `${volume}%` }}</b>
        <div class="barra"><i :style="{ width: `${mudo ? 0 : volume}%` }" /></div>
      </div>
    </template>
    <p v-else class="vazio">Ligue Uso em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 6px; }
.card.largo { flex-direction: row; gap: 12px; }
svg { width: min(42cqh, 46px); height: min(42cqh, 46px); fill: none; stroke: currentColor; stroke-width: 1.7; stroke-linecap: round; stroke-linejoin: round; }
.corpo { fill: currentColor; }
.x { stroke: #ff6961; }
.mudo svg { opacity: 0.7; }
.info { display: flex; flex-direction: column; align-items: center; gap: 5px; width: 100%; }
.largo .info { align-items: stretch; flex: 1; }
.info b { font-size: min(22cqh, 20px); font-weight: 400; font-variant-numeric: tabular-nums; }
.mudo .info b { color: #ff6961; }
.barra { width: 100%; height: 4px; border-radius: 2px; background: rgba(255, 255, 255, 0.15); overflow: hidden; }
.barra i { display: block; height: 100%; background: #f4f4f5; transition: width 0.4s; }
.vazio { margin: 0; font-size: 11px; opacity: 0.7; text-align: center; }
</style>
