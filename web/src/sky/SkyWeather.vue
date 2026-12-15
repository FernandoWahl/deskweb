<script setup lang="ts">
// Clima na cena, em duas partes: `sky` fica atrás da paisagem (céu acinzentado, nuvens, arco-íris)
// e `air` na frente (neblina, chuva, garoa, granizo, neve, raios, vento e o ar tremendo no calor).
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { makeClouds, puffsPath } from './clouds'
import { seeded } from './geometry'
import { useRecurring } from './recurring'
import type { WeatherScene } from './weather'

const props = defineProps<{
  part: 'sky' | 'air'
  scene: WeatherScene
  /** 0 de dia, 1 com a noite fechada. */
  night: number
  /** Sol: posição na tela e altura (para o arco-íris ficar do lado oposto). */
  sun: { x: number; altitude: number } | null
  width: number
  height: number
  paused: boolean
  often?: boolean
  /** Folhas voando nas rajadas: só onde há árvores (não no mar, nas dunas nem no glaciar). */
  leaves?: boolean
}>()

type RGB = [number, number, number]
const mix = (a: RGB, b: RGB, t: number): RGB => a.map((v, i) => Math.round(v + (b[i]! - v) * t)) as RGB
const rgba = (c: RGB, a: number) => `rgba(${c[0]}, ${c[1]}, ${c[2]}, ${a})`

const clamp01 = (v: number) => Math.min(1, Math.max(0, v))

/** Cor da faixa de céu fechado: branca de dia, azul-escura à noite, cinza com o céu carregado. */
const cloudColor = computed(() => mix(mix([255, 255, 255], [44, 52, 82], props.night), [118, 124, 138], props.scene.overcast * 0.7))

// ——— Nuvens: vetoriais, com base reta e três tons (sombra embaixo, corpo, brilho do lado do sol) ———
const MAX_CLOUDS = 18
const CLOUDS = makeClouds(seeded(2207), MAX_CLOUDS).map((c, i) => {
  const { box, puffs } = c.shape
  // Tons em degraus, de baixo para cima: o mesmo contorno deslocado para cima e recortado pela nuvem.
  const lift = Math.max(6, box.height * 0.16)
  return { ...c, id: i, silhouette: puffsPath(puffs), mid: puffsPath(puffs, 0, -lift * 0.5), body: puffsPath(puffs, 0, -lift), lift }
})
/**
 * Quantas nuvens: a cobertura dá a base e o céu carregado soma, porque do nublado à tempestade a cobertura
 * é quase a mesma (0,8 a 1) e só o `overcast` separa um do outro. Poucas nuvens: 3; nublado: 13; chuva: 16;
 * tempestade: 18.
 */
const cloudCount = computed(() => Math.min(MAX_CLOUDS, Math.round(props.scene.clouds * 10 + props.scene.overcast * 10)))
const clouds = computed(() => CLOUDS.slice(0, cloudCount.value).sort((a, b) => a.depth - b.depth))
/** Céu carregado: nuvens maiores e mais pesadas. */
const heavy = computed(() => 1 + props.scene.overcast * 0.55)
/** Uma por instância: os ids dos recortes do SVG não podem se repetir na página. */
const uid = `cl${Math.random().toString(36).slice(2, 8)}`

/** Hora dourada: sol baixo, perto do horizonte. */
const golden = computed(() => {
  const altitude = props.sun?.altitude
  if (altitude == null) return 0
  return clamp01(1 - Math.abs(altitude - 2) / 12)
})
/**
 * Tom da nuvem: dia, hora dourada, noite e céu carregado, nessa ordem de mistura. O cinza escurece com o céu
 * mais carregado (nublado cinza-claro, tempestade quase chumbo).
 */
function cloudTone(day: RGB, dusk: RGB, nightTone: RGB, grey: RGB): string {
  const overcast = props.scene.overcast
  const storm = clamp01((overcast - 0.4) / 0.4)
  const lead = mix(grey, mix(grey, [20, 24, 34], 0.62), storm)
  const c = mix(mix(mix(day, dusk, golden.value), nightTone, props.night), lead, Math.min(1, overcast * 1.1))
  return `rgb(${c[0]}, ${c[1]}, ${c[2]})`
}
const tones = computed(() => ({
  shade: cloudTone([184, 200, 224], [150, 96, 136], [28, 33, 56], [98, 104, 120]),
  mid: cloudTone([222, 231, 244], [230, 136, 140], [44, 52, 82], [132, 138, 152]),
  body: cloudTone([250, 252, 255], [255, 188, 150], [66, 77, 112], [168, 174, 186]),
}))
/** O sol de um lado acende esse lado das nuvens. */
const lightSide = computed(() => (props.sun ? (props.sun.x < props.width / 2 ? -1 : 1) : 0))
/**
 * Volta inteira na tela: mais rápida com vento. A duração da animação fica fixa (`CLOUD_BASE_LOOP`) e o vento
 * muda só a velocidade (`playbackRate`): trocar a duração de uma animação rodando faz o navegador recalcular
 * a posição, e as nuvens pulavam a cada atualização do clima.
 */
const CLOUD_BASE_LOOP = 480
const cloudLoop = computed(() => Math.round(420 / (0.4 + props.scene.wind * 3)))
const cloudRate = computed(() => CLOUD_BASE_LOOP / cloudLoop.value)
const cloudEls = ref<HTMLElement[]>([])
function applyCloudRate() {
  for (const el of cloudEls.value) {
    // `getAnimations` não existe em ambientes de teste antigos; aí fica a velocidade base.
    for (const animation of el.getAnimations?.() ?? []) animation.updatePlaybackRate(cloudRate.value)
  }
}
onMounted(applyCloudRate)
watch([cloudRate, () => clouds.value.length], () => nextTick(applyCloudRate))

// ——— Arco-íris: do lado oposto ao sol, mais alto com o sol mais baixo ———
const rainbow = computed(() => {
  if (!props.scene.rainbow || !props.sun) return null
  const radius = Math.min(props.width, props.height) * 0.62
  const x = props.width - props.sun.x
  const y = props.height - 140 + (Math.max(0, props.sun.altitude) / 42) * radius * 0.9
  return { x, y, size: radius * 2 }
})

// ——— Partículas: sorteadas uma vez, a intensidade decide quantas aparecem ———
const random = seeded(77)
const DROPS = Array.from({ length: 220 }, () => ({ left: random() * 110 - 5, delay: random(), speed: random(), length: random(), alpha: random() }))
const FLAKES = Array.from({ length: 130 }, () => ({ left: random() * 100, delay: random(), speed: random(), size: random(), sway: random() }))

// ——— Vento em rajadas: entre elas a chuva cai quase reta; numa rajada ela inclina, aparecem os riscos e as
// folhas, e depois tudo volta. Vento constante deixava a chuva sempre na mesma diagonal. ———
const gust = ref(false)
let gustEnd: number | undefined
const gusty = () => props.part === 'air' && !props.paused && (props.scene.strongWind || props.scene.wind > 0.3)
useRecurring(
  gusty,
  (first) => (props.often ? 3 + Math.random() * 2 : first ? 2 + Math.random() * 5 : 8 + Math.random() * (18 - props.scene.wind * 8)),
  () => {
    gust.value = true
    window.clearTimeout(gustEnd)
    gustEnd = window.setTimeout(() => (gust.value = false), (2.5 + props.scene.wind * 3 + Math.random() * 1.5) * 1000)
  },
)
onBeforeUnmount(() => window.clearTimeout(gustEnd))
/** Vento de fundo (sempre) e o que a rajada soma. */
const baseSlant = computed(() => props.scene.wind * 10) // graus
const slant = computed(() => baseSlant.value + (gust.value ? props.scene.wind * 20 : 0))
const showGust = computed(() => gust.value && (props.scene.strongWind || props.scene.wind > 0.45))
const showLeaves = computed(() => showGust.value && props.leaves !== false && props.night < 0.6 && props.scene.snow === 0)
const drops = computed(() => {
  const s = props.scene
  if (s.rain <= 0) return []
  // A chuva ocupa 130% da largura (sobra à esquerda para a inclinação), então vai 30% a mais de gotas.
  const count = Math.round(((s.drizzle ? 90 : 160) * s.rain + (s.hail ? 0 : 10)) * 1.3)
  const fall = s.drizzle ? [1.1, 0.6] : [0.45, 0.3]
  return DROPS.slice(0, count).map((d) => ({
    left: d.left,
    duration: fall[0]! + d.speed * fall[1]!,
    delay: d.delay * 2,
    length: s.drizzle ? 7 + d.length * 5 : 14 + d.length * 12,
    alpha: (s.drizzle ? 0.25 : 0.35) + d.alpha * 0.3,
  }))
})
const hail = computed(() => (props.scene.hail ? DROPS.slice(0, 50) : []))
const flakes = computed(() =>
  FLAKES.slice(0, Math.round(130 * props.scene.snow)).map((f) => ({
    left: f.left,
    size: 2 + f.size * 3.5,
    duration: 9 + f.speed * 8 - props.scene.wind * 3,
    delay: f.delay * 16,
    sway: 2.5 + f.sway * 3,
  })),
)
/** Deriva da neve: só o vento de fundo (a neve não acompanha a rajada, para os flocos não pularem). */
const travel = computed(() => Math.tan((baseSlant.value * Math.PI) / 180) * props.height * 1.2)

// ——— Raios ———
interface Flash {
  id: number
  bolt: string
}
const flash = ref<Flash | null>(null)
let flashes = 0
function bolt(): string {
  let x = props.width * (0.15 + Math.random() * 0.7)
  let y = 0
  let d = `M${x.toFixed(0)} 0`
  const bottom = props.height * (0.45 + Math.random() * 0.2)
  while (y < bottom) {
    y += 25 + Math.random() * 45
    x += (Math.random() - 0.5) * 70
    d += ` L${x.toFixed(0)} ${y.toFixed(0)}`
  }
  return d
}
useRecurring(
  () => props.part === 'air' && props.scene.lightning && !props.paused,
  (first) => (props.often ? 2 + Math.random() * 2 : first ? 3 + Math.random() * 6 : 5 + Math.random() * 12),
  () => {
    flash.value = { id: ++flashes, bolt: bolt() }
  },
)

// ——— Vento: riscos e folhas voando ———
const streaks = Array.from({ length: 12 }, (_, i) => ({ top: 8 + ((i * 37) % 70), width: 80 + ((i * 53) % 140), duration: 1.4 + (i % 4) * 0.5, delay: (i * 0.73) % 3 }))
const windLeaves = Array.from({ length: 9 }, (_, i) => ({ top: 45 + ((i * 29) % 45), duration: 4.5 + (i % 3) * 1.4, delay: (i * 1.1) % 6, color: ['#c98a3a', '#7c9a45', '#b5642e'][i % 3]! }))
</script>

<template>
  <!-- Atrás da paisagem -->
  <div v-if="part === 'sky'" class="weather" :class="{ paused }" aria-hidden="true">
    <div class="layer" :style="{ background: `linear-gradient(180deg, ${rgba(mix([96, 102, 116], [18, 22, 34], night), 0.9)} 0%, ${rgba(mix([150, 156, 168], [28, 32, 46], night), 0.65)} 100%)`, opacity: scene.overcast }" />
    <div
      v-if="rainbow"
      class="rainbow"
      :style="{ left: `${rainbow.x}px`, top: `${rainbow.y}px`, width: `${rainbow.size}px`, height: `${rainbow.size}px`, opacity: 0.5 * (1 - night) }"
    />
    <div class="layer sheet" :style="{ background: `linear-gradient(180deg, ${rgba(cloudColor, 0.85)} 0%, ${rgba(cloudColor, 0)} 55%)`, opacity: Math.max(0, scene.clouds - 0.7) * 3 }" />
    <div
      v-for="(c, i) in clouds"
      :key="i"
      ref="cloudEls"
      class="cloud"
      :style="{
        top: `${c.top}%`,
        opacity: 0.62 + c.depth * 0.38,
        '--rest': `${(c.offset * 100).toFixed(1)}vw`,
        animationDuration: `${(CLOUD_BASE_LOOP / c.speed).toFixed(1)}s`,
        animationDelay: `-${(c.offset * (CLOUD_BASE_LOOP / c.speed)).toFixed(1)}s`,
      }"
    >
      <svg
        :style="{ transform: `scale(${heavy})` }"
        :width="c.shape.box.width"
        :height="c.shape.box.height"
        :viewBox="`${c.shape.box.x} ${c.shape.box.y} ${c.shape.box.width} ${c.shape.box.height}`"
      >
        <defs>
          <clipPath :id="`${uid}-${c.id}`"><path :d="c.silhouette" /></clipPath>
          <clipPath :id="`${uid}-${c.id}-base`"><rect :x="c.shape.box.x" :y="c.shape.box.y" :width="c.shape.box.width" :height="c.shape.box.height" /></clipPath>
          <!-- Os degraus de cima param antes da base: a sombra fica numa faixa reta embaixo, como nas nuvens de verdade. -->
          <clipPath :id="`${uid}-${c.id}-mid`"><rect :x="c.shape.box.x" :y="c.shape.box.y" :width="c.shape.box.width" :height="c.shape.box.height - c.lift * 0.55" /></clipPath>
          <clipPath :id="`${uid}-${c.id}-top`"><rect :x="c.shape.box.x" :y="c.shape.box.y" :width="c.shape.box.width" :height="c.shape.box.height - c.lift * 1.1" /></clipPath>
        </defs>
        <g :clip-path="`url(#${uid}-${c.id}-base)`">
          <path :d="c.silhouette" :fill="tones.shade" />
          <g :clip-path="`url(#${uid}-${c.id})`">
            <g :clip-path="`url(#${uid}-${c.id}-mid)`">
              <path :d="c.mid" :fill="tones.mid" :transform="`translate(${lightSide * c.lift * 0.2} 0)`" />
            </g>
            <g :clip-path="`url(#${uid}-${c.id}-top)`">
              <path :d="c.body" :fill="tones.body" :transform="`translate(${lightSide * c.lift * 0.4} 0)`" />
            </g>
          </g>
        </g>
      </svg>
    </div>
  </div>

  <!-- Na frente da paisagem -->
  <div v-else class="weather" :class="{ paused }" aria-hidden="true">
    <template v-if="scene.fog > 0">
      <div class="layer" :style="{ background: rgba(mix([205, 210, 218], [40, 46, 64], night), 0.38 * scene.fog) }" />
      <div v-for="k in 3" :key="k" class="fog" :class="`fog${k}`" :style="{ opacity: scene.fog * 0.8, '--c': rgba(mix([230, 233, 238], [60, 66, 86], night), 0.7) }" />
    </template>

    <div v-if="scene.heat" class="heat" />
    <div v-if="scene.frost" class="layer frost" :style="{ opacity: 0.5 - night * 0.2 }" />

    <div class="rain" :style="{ transform: `skewX(${slant}deg)` }">
      <i
        v-for="(d, k) in drops"
        :key="`d${k}`"
        :style="{ left: `${d.left}%`, height: `${d.length}px`, opacity: d.alpha, animationDuration: `${d.duration}s`, animationDelay: `-${d.delay}s` }"
      />
      <b v-for="(d, k) in hail" :key="`h${k}`" :style="{ left: `${d.left}%`, animationDuration: `${0.6 + d.speed * 0.3}s`, animationDelay: `-${d.delay * 2}s` }" />
    </div>

    <span
      v-for="(f, k) in flakes"
      :key="`f${k}`"
      class="flake"
      :style="{ left: `${f.left}%`, width: `${f.size}px`, height: `${f.size}px`, animationDuration: `${f.duration}s, ${f.sway}s`, animationDelay: `-${f.delay}s, -${f.delay}s`, '--dx': `${travel * 0.4}px` }"
    />

    <div v-if="scene.strongWind || scene.wind > 0.45" class="layer gust" :class="{ on: showGust }">
      <i v-for="(s, k) in streaks" :key="`s${k}`" class="streak" :style="{ top: `${s.top}%`, width: `${s.width}px`, animationDuration: `${s.duration}s`, animationDelay: `-${s.delay}s` }" />
      <div class="layer gust-leaves" :class="{ on: showLeaves }">
        <i v-for="(l, k) in windLeaves" :key="`l${k}`" class="windleaf" :style="{ top: `${l.top}%`, background: l.color, animationDuration: `${l.duration}s`, animationDelay: `-${l.delay}s` }" />
      </div>
    </div>

    <template v-if="flash">
      <div :key="`f${flash.id}`" class="layer flash" @animationend="flash = null" />
      <svg :key="`b${flash.id}`" class="layer bolt" :viewBox="`0 0 ${width} ${height}`">
        <path :d="flash.bolt" fill="none" stroke="#f4f6ff" stroke-width="2.2" stroke-linejoin="round" />
        <path :d="flash.bolt" fill="none" stroke="#b9c6ff" stroke-width="8" stroke-opacity="0.35" stroke-linejoin="round" />
      </svg>
    </template>
  </div>
</template>

<style scoped>
.weather,
.layer {
  position: absolute;
  inset: 0;
  pointer-events: none;
}
.weather {
  overflow: hidden;
}
.layer {
  transition: opacity 4s ease;
}
.cloud {
  position: absolute;
  left: 0;
  /* A base reta fica no `top`: o desenho sobe a partir dela. */
  transform: translateX(var(--rest, 0));
  animation: drift linear infinite;
  will-change: transform;
}
.cloud > svg {
  display: block;
  transform-origin: left bottom;
  transition: transform 4s ease;
  position: absolute;
  bottom: 0;
  left: 0;
  overflow: visible;
}
@keyframes drift {
  from {
    transform: translateX(-560px);
  }
  to {
    transform: translateX(calc(100vw + 60px));
  }
}
.rainbow {
  position: absolute;
  transform: translate(-50%, -50%);
  border-radius: 50%;
  background: radial-gradient(
    closest-side,
    transparent 84%,
    rgba(150, 90, 220, 0.55) 85.5%,
    rgba(70, 120, 255, 0.55) 87%,
    rgba(80, 200, 120, 0.55) 88.5%,
    rgba(255, 230, 90, 0.55) 90%,
    rgba(255, 150, 60, 0.55) 91.5%,
    rgba(240, 70, 70, 0.5) 93%,
    transparent 94.5%
  );
  transition: opacity 6s ease;
}
.fog {
  position: absolute;
  left: -50%;
  width: 200%;
  height: 200px;
  background: radial-gradient(ellipse 30% 50% at 25% 50%, var(--c), transparent 70%), radial-gradient(ellipse 25% 45% at 70% 55%, var(--c), transparent 70%);
  animation: fog 90s ease-in-out infinite alternate;
}
.fog1 {
  bottom: 40px;
}
.fog2 {
  bottom: 140px;
  animation-duration: 130s;
  animation-direction: alternate-reverse;
}
.fog3 {
  bottom: 230px;
  height: 160px;
  animation-duration: 170s;
}
@keyframes fog {
  to {
    transform: translateX(22%);
  }
}
.heat {
  position: absolute;
  left: 0;
  right: 0;
  bottom: 250px;
  height: 90px;
  background: linear-gradient(180deg, transparent, rgba(255, 236, 200, 0.16) 50%, transparent);
  animation: haze 3.5s ease-in-out infinite alternate;
}
@keyframes haze {
  from {
    transform: scaleY(0.85) translateY(4px);
    opacity: 0.6;
  }
  to {
    transform: scaleY(1.15) translateY(-4px);
    opacity: 1;
  }
}
.frost {
  top: auto;
  height: 300px;
  background: linear-gradient(180deg, transparent 0%, rgba(225, 238, 255, 0.35) 45%, rgba(235, 244, 255, 0.2) 100%);
  mix-blend-mode: screen;
}
.rain {
  position: absolute;
  top: 0;
  bottom: 0;
  left: -30%;
  width: 130%;
  /* A inclinação vem do vento: entorta a camada toda, então a rajada muda o ângulo sem as gotas pularem. */
  transform-origin: top;
  transition: transform 2.2s ease-in-out;
}
.gust,
.gust-leaves {
  opacity: 0;
  transition: opacity 1.2s ease;
}
.gust.on,
.gust-leaves.on {
  opacity: 1;
}
.rain i {
  position: absolute;
  top: 0;
  width: 1.2px;
  border-radius: 1px;
  background: linear-gradient(180deg, rgba(220, 230, 255, 0), rgba(220, 230, 255, 0.95));
  animation: fall linear infinite;
}
.rain b {
  position: absolute;
  top: 0;
  width: 3px;
  height: 3px;
  border-radius: 50%;
  background: #eef3ff;
  animation: fall linear infinite;
}
@keyframes fall {
  from {
    transform: translateY(-40px);
  }
  to {
    transform: translateY(110vh);
  }
}
.flake {
  position: absolute;
  top: -10px;
  border-radius: 50%;
  background: #ffffff;
  opacity: 0.85;
  animation-name: snow, swing;
  animation-timing-function: linear, ease-in-out;
  animation-iteration-count: infinite, infinite;
  animation-direction: normal, alternate;
}
@keyframes snow {
  from {
    translate: 0 0;
  }
  to {
    translate: var(--dx) 110vh;
  }
}
@keyframes swing {
  from {
    transform: translateX(-14px);
  }
  to {
    transform: translateX(14px);
  }
}
.streak {
  position: absolute;
  left: 0;
  height: 1px;
  background: linear-gradient(90deg, transparent, rgba(255, 255, 255, 0.45), transparent);
  animation: gust linear infinite;
}
@keyframes gust {
  from {
    transform: translateX(-300px);
  }
  to {
    transform: translateX(calc(100vw + 300px));
  }
}
.windleaf {
  position: absolute;
  left: 0;
  width: 7px;
  height: 4px;
  border-radius: 70% 10%;
  animation: leaf linear infinite;
}
@keyframes leaf {
  0% {
    transform: translate(-40px, 0) rotate(0);
  }
  50% {
    transform: translate(50vw, -60px) rotate(400deg);
  }
  100% {
    transform: translate(calc(100vw + 40px), 30px) rotate(820deg);
  }
}
.flash {
  background: rgba(235, 240, 255, 0.9);
  animation: flash 0.7s ease-out forwards;
}
@keyframes flash {
  0% {
    opacity: 0;
  }
  8% {
    opacity: 0.55;
  }
  20% {
    opacity: 0.05;
  }
  30% {
    opacity: 0.4;
  }
  100% {
    opacity: 0;
  }
}
.bolt {
  animation: bolt 0.7s ease-out forwards;
}
@keyframes bolt {
  0%,
  35% {
    opacity: 1;
  }
  100% {
    opacity: 0;
  }
}
.paused,
.paused * {
  animation-play-state: paused !important;
}
@media (prefers-reduced-motion: reduce) {
  .cloud,
  .fog,
  .heat,
  .streak,
  .windleaf {
    animation: none;
  }
  .rain,
  .flake,
  .streak,
  .windleaf {
    display: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia): as mesmas regras. */
:root.deskweb-reduce-motion .cloud,
:root.deskweb-reduce-motion .fog,
:root.deskweb-reduce-motion .heat,
:root.deskweb-reduce-motion .streak,
:root.deskweb-reduce-motion .windleaf {
  animation: none;
}
:root.deskweb-reduce-motion .rain,
:root.deskweb-reduce-motion .flake,
:root.deskweb-reduce-motion .streak,
:root.deskweb-reduce-motion .windleaf {
  display: none;
}
</style>
