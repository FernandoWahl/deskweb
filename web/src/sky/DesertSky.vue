<script setup lang="ts">
// Céu do deserto, em duas partes como o SkyWeather: `sky` atrás da paisagem (poeira no ar, virga
// e a Via Láctea) e `air` na frente (tempestade de areia e areia correndo com vento forte).
import { computed } from 'vue'
import type { DesertWeather } from './desert'

const props = defineProps<{
  part: 'sky' | 'air'
  desert: DesertWeather
  /** 0 de dia, 1 com a noite fechada. */
  night: number
  paused: boolean
}>()

type RGB = [number, number, number]
const mix = (a: RGB, b: RGB, t: number): RGB => a.map((v, i) => Math.round(v + (b[i]! - v) * t)) as RGB
const rgba = (c: RGB, a: number) => `rgba(${c[0]}, ${c[1]}, ${c[2]}, ${a})`

const dustTop = computed(() => rgba(mix([214, 182, 132], [52, 40, 36], props.night), 0.22 * props.desert.dust))
const dustLow = computed(() => rgba(mix([226, 178, 112], [70, 50, 40], props.night), 0.62 * props.desert.dust))

/** Nuvens altas e finas com a chuva pendurada que some antes do chão. */
const VIRGA = [
  { left: 8, top: 9, width: 300, delay: 0 },
  { left: 46, top: 5, width: 380, delay: 40 },
  { left: 72, top: 14, width: 260, delay: 80 },
  { left: 28, top: 18, width: 220, delay: 120 },
]
const virga = computed(() => VIRGA.slice(0, 2 + Math.round(props.desert.virga * 2)))
const virgaColor = computed(() => mix([128, 126, 138], [48, 52, 72], props.night))

/** A Via Láctea fica forte no deserto sem poeira. */
const milkyWay = computed(() => Math.max(0, props.night - 0.6) * 2.5 * (1 - props.desert.dust))

const storm = computed(() => mix([200, 122, 60], [70, 40, 26], props.night))
const STREAKS = Array.from({ length: 16 }, (_, i) => ({
  top: 52 + ((i * 29) % 46),
  width: 60 + ((i * 47) % 160),
  duration: 0.9 + (i % 4) * 0.35,
  delay: (i * 0.53) % 2.2,
}))
/** Areia correndo rente ao chão: com vento forte, e muito mais na tempestade. */
const streaks = computed(() => {
  const d = props.desert
  const count = d.sandstorm ? 16 : d.sandLift > 0.55 ? Math.round((d.sandLift - 0.55) * 22) : 0
  return STREAKS.slice(0, count)
})
</script>

<template>
  <div v-if="part === 'sky'" class="desert-sky" :class="{ paused }" aria-hidden="true">
    <div v-if="milkyWay > 0" class="milky-way" :style="{ opacity: Math.min(0.5, milkyWay) }" />
    <div v-if="desert.dust > 0" class="layer" :style="{ background: `linear-gradient(180deg, ${dustTop} 0%, ${dustLow} 100%)` }" />
    <div
      v-for="(v, i) in desert.virga > 0 ? virga : []"
      :key="i"
      class="virga"
      :style="{ left: `${v.left}%`, top: `${v.top}%`, width: `${v.width}px`, animationDelay: `-${v.delay}s`, '--c': rgba(virgaColor, 0.85), '--r': rgba(virgaColor, 0.55) }"
    >
      <i class="virga-cloud" />
      <i class="virga-rain" />
    </div>
  </div>

  <div v-else class="desert-sky" :class="{ paused }" aria-hidden="true">
    <template v-if="desert.sandstorm">
      <div class="layer storm-tint" :style="{ background: `linear-gradient(180deg, ${rgba(storm, 0.35)} 0%, ${rgba(storm, 0.7)} 70%, ${rgba(storm, 0.8)} 100%)` }" />
      <div v-for="k in 3" :key="k" class="layer storm-dust" :class="`d${k}`" :style="{ '--c': rgba(mix(storm, [240, 200, 150], 0.25), 0.45) }" />
    </template>
    <i
      v-for="(s, k) in streaks"
      :key="k"
      class="sand-streak"
      :style="{ top: `${s.top}%`, width: `${s.width}px`, animationDuration: `${s.duration}s`, animationDelay: `-${s.delay}s`, background: `linear-gradient(90deg, transparent, ${rgba(mix([236, 208, 158], storm, night * 0.6), 0.6)}, transparent)` }"
    />
  </div>
</template>

<style scoped>
.desert-sky,
.layer {
  position: absolute;
  inset: 0;
  pointer-events: none;
}
.desert-sky {
  overflow: hidden;
}
.layer {
  transition: opacity 6s ease;
}
.milky-way {
  position: absolute;
  left: -20%;
  top: 8%;
  width: 140%;
  height: 26%;
  transform: rotate(-16deg);
  background:
    radial-gradient(ellipse 30% 60% at 35% 50%, rgba(255, 240, 225, 0.32), transparent 70%),
    radial-gradient(ellipse 22% 50% at 62% 45%, rgba(220, 225, 255, 0.28), transparent 70%),
    radial-gradient(ellipse 60% 40% at 50% 52%, rgba(200, 210, 255, 0.18), transparent 75%);
  filter: blur(8px);
  mix-blend-mode: screen;
}
.virga {
  position: absolute;
  height: 120px;
  animation: virga-drift 260s linear infinite;
}
.virga-cloud {
  position: absolute;
  left: 0;
  right: 0;
  top: 0;
  height: 34px;
  border-radius: 50%;
  background: radial-gradient(ellipse at 50% 45%, var(--c) 0%, var(--c) 35%, transparent 70%);
  filter: blur(3px);
}
.virga-rain {
  position: absolute;
  left: 12%;
  right: 12%;
  top: 20px;
  height: 110px;
  background: repeating-linear-gradient(100deg, var(--r) 0 2px, transparent 2px 7px);
  -webkit-mask-image: radial-gradient(ellipse 50% 100% at 50% 0%, #000 20%, rgba(0, 0, 0, 0.4) 55%, transparent 100%);
  mask-image: radial-gradient(ellipse 50% 100% at 50% 0%, #000 20%, rgba(0, 0, 0, 0.4) 55%, transparent 100%);
  filter: blur(1.2px);
  animation: virga-fall 3s linear infinite;
}
@keyframes virga-drift {
  from {
    transform: translateX(-30vw);
  }
  to {
    transform: translateX(30vw);
  }
}
@keyframes virga-fall {
  to {
    background-position: 0 18px;
  }
}
.storm-tint {
  animation: storm-in 8s ease-out both;
}
@keyframes storm-in {
  from {
    opacity: 0;
  }
}
/*
 * Poeira da tempestade: a camada tem 50vw a mais e desliza com `transform` (o padrão se repete a cada
 * 50vw). Animar `background-position` com `blur` redesenhava e borrava a tela inteira a cada quadro.
 */
.storm-dust {
  right: auto;
  width: calc(100% + 50vw);
  background:
    radial-gradient(ellipse 18% 30% at 20% 60%, var(--c), transparent 70%),
    radial-gradient(ellipse 25% 35% at 70% 40%, var(--c), transparent 70%),
    radial-gradient(ellipse 15% 25% at 45% 80%, var(--c), transparent 70%);
  background-size: 50vw 100%;
  background-repeat: repeat-x;
  animation: storm-blow 9s linear infinite;
  filter: blur(6px);
  will-change: transform;
}
.storm-dust.d2 {
  top: 20%;
  animation-duration: 6s;
  opacity: 0.8;
}
.storm-dust.d3 {
  top: 45%;
  animation-duration: 4s;
  opacity: 0.6;
}
@keyframes storm-blow {
  from {
    transform: translateX(-50vw);
  }
  to {
    transform: translateX(0);
  }
}
.sand-streak {
  position: absolute;
  left: 0;
  height: 1.5px;
  border-radius: 1px;
  animation: streak linear infinite;
}
@keyframes streak {
  from {
    transform: translateX(-30vw);
  }
  to {
    transform: translateX(120vw);
  }
}
.paused * {
  animation-play-state: paused !important;
}
@media (prefers-reduced-motion: reduce) {
  .desert-sky * {
    animation: none !important;
  }
}
:root.deskweb-reduce-motion .desert-sky * {
  animation: none !important;
}
</style>
