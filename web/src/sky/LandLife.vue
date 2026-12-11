<script setup lang="ts">
// O que vive dentro da paisagem (no SVG 1440×340), em três alturas: `back` logo depois da camada do fundo,
// `mid` depois da do meio e `front` por cima de tudo. Objetos parados ficam no chão de cada camada;
// quem anda (ovelhas, caravana, cervo, barco, patos) passa de vez em quando.
// O SVG estica na largura da tela: `scale(sx 1)` desfaz isso para os bichos não ficarem largos.
import { computed, ref } from 'vue'
import { mixHex } from './scene'
import { LAYER_POINTS, type Landscape } from './landscapes'
import { groundY, makeFlowers, makeTufts, walkFrames, type Moments, type Season } from './life'
import { useRecurring } from './recurring'

const props = defineProps<{
  landscape: Landscape
  part: 'back' | 'mid' | 'front'
  /** Caminhos das três camadas, quando a paisagem é de silhuetas. */
  layers: readonly [string, string, string] | null
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  /** 0 a 1. */
  wind: number
  /** Neve no chão (clima) ou picos nevados (inverno). */
  snowy: boolean
  /** Largura da tela: desfaz o esticado do SVG. */
  width: number
  paused: boolean
  often?: boolean
}>()

const sx = computed(() => 1440 / Math.max(1, props.width))
const is = (landscape: Landscape, part: typeof props.part) => props.landscape === landscape && props.part === part
const day = computed(() => props.moments.day)
const dark = computed(() => Math.min(1, props.night * 1.4))
const uid = Math.random().toString(36).slice(2, 8)
/** Mais claro que a camada da frente, para a cabana e o farol aparecerem de dia. */
const lighter = computed(() => mixHex(props.colors[2], props.colors[0], 0.55))

// ——— Quem anda ———
interface Walk {
  id: number
  frames: { x: number; y: number }[]
  duration: number
  /** Indo para a esquerda: o desenho vira. */
  flip: boolean
}

const played = new WeakSet<Element>()
function play(el: unknown, walk: Walk, done: () => void) {
  if (!(el instanceof Element) || played.has(el)) return
  played.add(el)
  const last = walk.frames.length - 1
  const frames = walk.frames.map((p, i) => ({
    transform: `translate(${p.x}px, ${p.y}px)`,
    opacity: i === 0 || i === last ? 0 : 1,
    offset: i / last,
  }))
  const animation = el.animate(frames, { duration: walk.duration * 1000, easing: 'linear', fill: 'forwards' })
  animation.onfinish = done
}

function useWalker(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Walk, 'id'>) {
  const walk = ref<Walk | null>(null)
  let count = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? 3 + Math.random() * 3 : delay(first)),
    () => {
      if (!walk.value) walk.value = { ...make(), id: ++count }
    },
  )
  return walk
}

const between = (min: number, max: number) => min + Math.random() * (max - min)
const route = (landscape: Landscape, layer: 0 | 1 | 2, length: number, margin = 60) => {
  const toRight = Math.random() < 0.5
  const start = between(margin, 1440 - margin - length)
  const [from, to] = toRight ? [start, start + length] : [start + length, start]
  return { frames: walkFrames(landscape, layer, from, to), flip: !toRight }
}
const flat = (y: number, length: number, margin = 40) => {
  const toRight = Math.random() < 0.5
  const start = between(margin, 1440 - margin - length)
  const [from, to] = toRight ? [start, start + length] : [start + length, start]
  return { frames: [0, 0.5, 1].map((t) => ({ x: from + (to - from) * t, y })), flip: !toRight }
}

// Ovelhas de dia nas colinas.
const sheep = useWalker(
  () => is('hills', 'front') && day.value,
  (first) => (first ? between(20, 60) : between(60, 160)),
  () => ({ ...route('hills', 2, 180), duration: 55 }),
)
// Caravana nas dunas, de vez em quando.
const caravan = useWalker(
  () => is('dunes', 'mid') && props.night < 0.8,
  (first) => (first ? between(30, 90) : between(120, 300)),
  () => ({ ...route('dunes', 1, 460), duration: 90 }),
)
// Cervo ao amanhecer, entre as fileiras de pinheiros.
const deer = useWalker(
  () => is('forest', 'mid') && props.moments.dawn,
  (first) => (first ? between(10, 40) : between(60, 180)),
  () => ({ ...flat(185, 260), duration: 32 }),
)
// Barco à vela no mar.
const boat = useWalker(
  () => is('sea', 'back') && props.night < 0.85,
  (first) => (first ? between(20, 80) : between(100, 260)),
  () => ({ ...flat(178, 900, 120), duration: 110 }),
)
// Patos no lago de dia.
const ducks = useWalker(
  () => is('lake', 'mid') && day.value,
  (first) => (first ? between(5, 25) : between(40, 120)),
  () => ({ ...flat(268, 700), duration: 140 }),
)

// ——— Eventos rápidos ———
interface Spot {
  id: number
  x: number
  y: number
}
function useSpot(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Spot, 'id'>) {
  const spot = ref<Spot | null>(null)
  let count = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? 3 + Math.random() * 3 : delay(first)),
    () => {
      if (!spot.value) spot.value = { ...make(), id: ++count }
    },
  )
  return spot
}
// Baleia saltando: bem rara.
const whale = useSpot(
  () => is('sea', 'mid') && props.night < 0.85,
  (first) => (first ? between(120, 400) : between(300, 900)),
  () => ({ x: between(500, 1300), y: 226 }),
)
// Peixe pulando no lago.
const fish = useSpot(
  () => is('lake', 'front'),
  (first) => (first ? between(15, 50) : between(30, 90)),
  () => ({ x: between(200, 1240), y: between(240, 300) }),
)

// ——— Campo ———
const tufts = makeTufts()
const flowers = computed(() => (props.landscape === 'field' ? makeFlowers(props.season) : []))
const frontFlowers = computed(() => flowers.value.filter((f) => f.y > (groundY('field', 2, f.x) ?? 0)))
const midFlowers = computed(() => flowers.value.filter((f) => f.y <= (groundY('field', 2, f.x) ?? 0)))
const grassColors = computed(() => [mixHex(props.colors[2], props.colors[1], 0.5), mixHex(props.colors[2], '#6f8f4a', 0.25 * (1 - props.night))])
const swayAngle = computed(() => 2 + props.wind * 9)

// ——— Dunas: areia soprada nas cristas ———
const sandSpots = [
  { x: 520, layer: 1 as const },
  { x: 640, layer: 2 as const },
  { x: 1300, layer: 0 as const },
].map((s, i) => ({ ...s, y: groundY('dunes', s.layer, s.x) ?? 150, grains: Array.from({ length: 7 }, (_, k) => ({ dy: (k % 3) * 1.5, delay: (k * 0.7 + i) % 4 })) }))

// ——— Mapas de lugar ———
const cabin = { x: 470, y: groundY('mountains', 2, 470)! }
const windmill = { x: 360, y: groundY('hills', 2, 360)! }
const lighthouse = { x: 112, y: 100 }
const mist = (points: readonly (readonly [number, number])[] | undefined, dy: number) =>
  (points ?? []).filter((_, i, all) => i > 0 && i < all.length - 1).map(([x, y]) => ({ x, y: y + dy }))
const mountainMist = mist(LAYER_POINTS.mountains?.[1]?.filter((_, i) => i % 2 === 0), -4)
const forestMist = [180, 520, 860, 1200].map((x) => ({ x, y: 196 }))
const mistAmount = computed(() => (props.moments.dawn ? 1 : 0))
const owl = { x: 288, y: 176 }

// Faróis na avenida (cidade, à noite).
const cars = Array.from({ length: 7 }, (_, i) => ({ lane: i % 2, delay: i * 3.7, duration: 14 + (i % 3) * 5 }))
</script>

<template>
  <!-- Montanhas -->
  <template v-if="is('mountains', 'back') && layers && (snowy || season === 'winter')">
    <defs>
      <linearGradient :id="`caps-${uid}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#f4f7ff" stop-opacity="0.92" />
        <stop offset="0.1" stop-color="#f4f7ff" stop-opacity="0.75" />
        <stop offset="0.16" stop-color="#f4f7ff" stop-opacity="0" />
      </linearGradient>
    </defs>
    <path :d="layers[0]" :fill="`url(#caps-${uid})`" :opacity="1 - night * 0.55" />
  </template>
  <g v-if="is('mountains', 'mid')" class="mist" :style="{ opacity: mistAmount * 0.6 }">
    <ellipse v-for="(m, i) in mountainMist" :key="i" :cx="m.x" :cy="m.y + 18" rx="170" ry="20" :fill="`url(#mist-${uid})`" />
    <defs>
      <radialGradient :id="`mist-${uid}`">
        <stop offset="0" stop-color="#ffffff" stop-opacity="0.7" />
        <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
      </radialGradient>
    </defs>
  </g>
  <g v-if="is('mountains', 'front')" :transform="`translate(${cabin.x} ${cabin.y + 2}) scale(${sx} 1)`">
    <circle cx="0" cy="-6" r="14" fill="#ffd98a" :opacity="dark * 0.18" />
    <rect x="-9" y="-10" width="18" height="10" :fill="lighter" />
    <path d="M-11 -10 L0 -18 L11 -10 Z" :fill="lighter" />
    <rect x="4" y="-18" width="3" height="5" :fill="lighter" />
    <rect x="-3" y="-7" width="5" height="4" fill="#ffd98a" :opacity="dark" />
  </g>

  <!-- Colinas: moinho e ovelhas -->
  <g v-if="is('hills', 'front')" :transform="`translate(${windmill.x} ${windmill.y + 3}) scale(${sx} 1)`" :fill="lighter">
    <path d="M-5 0 L-2.5 -46 L2.5 -46 L5 0 Z" />
    <g transform="translate(0 -46)">
      <g class="spin" :style="{ animationDuration: `${(10 / (0.4 + wind * 3)).toFixed(1)}s` }">
        <rect v-for="a in [0, 90, 180, 270]" :key="a" x="-1.4" y="-25" width="2.8" height="25" rx="1" :transform="`rotate(${a})`" />
        <rect v-for="a in [0, 90, 180, 270]" :key="`s${a}`" x="1.4" y="-23" width="4" height="16" :transform="`rotate(${a})`" opacity="0.8" />
      </g>
      <circle r="2.6" />
    </g>
  </g>
  <g v-if="sheep" :key="sheep.id" :ref="(el) => play(el, sheep!, () => (sheep = null))" opacity="0">
    <g :transform="`scale(${sx * (sheep.flip ? -1 : 1)} 1)`">
      <g v-for="(dx, i) in [0, -20, -34]" :key="i" :transform="`translate(${dx} ${i === 1 ? 1 : 0})`">
        <line x1="-4" y1="-3" x2="-4" y2="0" stroke="#3a3a3a" stroke-width="1.2" />
        <line x1="4" y1="-3" x2="4" y2="0" stroke="#3a3a3a" stroke-width="1.2" />
        <ellipse cx="0" cy="-6" rx="7" ry="4.5" fill="#eeebe3" :opacity="1 - night * 0.6" />
        <ellipse cx="7" cy="-7" rx="2.6" ry="2" fill="#3a3a3a" />
      </g>
    </g>
  </g>

  <!-- Dunas: caravana e areia -->
  <g v-if="caravan" :key="caravan.id" :ref="(el) => play(el, caravan!, () => (caravan = null))" opacity="0" :fill="colors[2]">
    <g :transform="`scale(${sx * (caravan.flip ? -1 : 1)} 1)`">
      <g v-for="dx in [0, -30, -60]" :key="dx" :transform="`translate(${dx} 1)`">
        <path d="M-12 0 L-11 -9 Q-13 -14 -8 -15 Q-5 -21 -1 -15 Q2 -20 5 -15 L8 -14 Q10 -21 13 -20 L15 -17 L12 -16 L11 -9 L10 0 L8 0 L8.5 -9 L-7 -9 L-8 0 Z" />
      </g>
      <g transform="translate(18 1)">
        <rect x="-1.6" y="-11" width="3.2" height="11" />
        <circle cy="-13" r="2" />
      </g>
    </g>
  </g>
  <g v-if="landscape === 'dunes' && part === 'front'" :opacity="(1 - night) * (0.35 + wind * 0.5)">
    <g v-for="(s, i) in sandSpots" :key="i" :transform="`translate(${s.x} ${s.y})`">
      <circle
        v-for="(g, k) in s.grains"
        :key="k"
        class="grain"
        :cy="g.dy"
        r="1"
        fill="#f6dfae"
        :style="{ animationDelay: `-${g.delay}s`, animationDuration: `${(4 - wind * 2).toFixed(1)}s` }"
      />
    </g>
  </g>

  <!-- Mar: farol, barco e baleia -->
  <g v-if="is('sea', 'back')" :transform="`translate(${lighthouse.x} ${lighthouse.y + 2}) scale(${sx} 1)`">
    <defs>
      <linearGradient :id="`beam-${uid}`" x1="0" y1="0" x2="1" y2="0">
        <stop offset="0" stop-color="#fff6d0" stop-opacity="0.9" />
        <stop offset="1" stop-color="#fff6d0" stop-opacity="0" />
      </linearGradient>
    </defs>
    <path v-if="night > 0.3" class="beam" d="M0 -33 L300 -52 L300 -16 Z" :fill="`url(#beam-${uid})`" :opacity="dark * 0.45" />
    <path d="M-5 0 L-3 -30 L3 -30 L5 0 Z" :fill="lighter" />
    <rect x="-4.5" y="-21" width="9" height="3" fill="#c0473f" :opacity="1 - night * 0.7" />
    <rect x="-4.5" y="-11" width="9" height="3" fill="#c0473f" :opacity="1 - night * 0.7" />
    <rect x="-3" y="-36" width="6" height="6" :fill="night > 0.3 ? '#fff3c0' : lighter" />
    <circle cx="0" cy="-33" r="9" fill="#fff3c0" :opacity="dark * 0.4" />
  </g>
  <g v-if="boat" :key="boat.id" :ref="(el) => play(el, boat!, () => (boat = null))" opacity="0">
    <g :transform="`scale(${sx * (boat.flip ? -1 : 1)} 1)`">
      <path d="M-14 0 L14 0 L10 5 L-10 5 Z" :fill="colors[2]" />
      <line x1="0" y1="0" x2="0" y2="-30" :stroke="colors[2]" stroke-width="1.2" />
      <path d="M1.5 -2 L1.5 -30 L14 -2 Z" fill="#f3efe4" :opacity="1 - night * 0.75" />
      <path d="M-1.5 -4 L-1.5 -25 L-12 -4 Z" fill="#f3efe4" :opacity="0.85 - night * 0.65" />
    </g>
  </g>
  <g v-if="whale" :key="whale.id" :transform="`translate(${whale.x} ${whale.y})`">
    <g :transform="`scale(${sx} 1)`">
      <path class="whale" d="M-30 0 Q-10 -16 16 -7 Q26 -4 30 3 L22 2 Q0 8 -30 0 Z M-30 0 L-40 -9 L-36 0 L-41 7 Z" :fill="colors[0]" @animationend="whale = null" />
      <g class="splash" :fill="night > 0.5 ? '#9fb0d8' : '#ffffff'">
        <circle v-for="k in 7" :key="k" :cx="(k - 4) * 6" :cy="-2 - (k % 3) * 3" r="1.6" />
      </g>
    </g>
  </g>

  <!-- Cidade: faróis na avenida -->
  <g v-if="is('city', 'front') && night > 0.4" :opacity="Math.min(1, (night - 0.4) * 2)">
    <g v-for="(c, i) in cars" :key="i" class="car" :class="{ back: c.lane }" :style="{ animationDuration: `${c.duration}s`, animationDelay: `-${c.delay}s` }">
      <template v-if="c.lane === 0">
        <rect x="0" y="331" width="2.4" height="1.6" fill="#fff4cf" />
        <rect x="4" y="331" width="2.4" height="1.6" fill="#fff4cf" />
      </template>
      <template v-else>
        <rect x="0" y="336" width="2.2" height="1.4" fill="#ff4d4d" />
        <rect x="4" y="336" width="2.2" height="1.4" fill="#ff4d4d" />
      </template>
    </g>
  </g>

  <!-- Floresta: neblina, cervo e coruja -->
  <g v-if="is('forest', 'mid')" class="mist" :style="{ opacity: mistAmount * 0.55 }">
    <defs>
      <radialGradient :id="`fmist-${uid}`">
        <stop offset="0" stop-color="#ffffff" stop-opacity="0.75" />
        <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
      </radialGradient>
    </defs>
    <ellipse v-for="(m, i) in forestMist" :key="i" :cx="m.x" :cy="m.y" rx="230" ry="18" :fill="`url(#fmist-${uid})`" />
  </g>
  <g v-if="deer" :key="deer.id" :ref="(el) => play(el, deer!, () => (deer = null))" opacity="0" :fill="colors[2]" :stroke="colors[2]">
    <g :transform="`scale(${sx * (deer.flip ? -1 : 1) * 0.9} 0.9)`">
      <ellipse cx="0" cy="-12" rx="9" ry="4" stroke="none" />
      <path d="M7 -14 L10 -20 L13 -20 L12.5 -17 L9 -12 Z" stroke="none" />
      <path d="M11 -20 L10 -25 M11 -21 L14 -25 M10 -23 L8 -25" fill="none" stroke-width="0.9" />
      <path d="M-6 -9 L-7 0 M-3 -9 L-3 0 M4 -9 L4.5 0 M7 -9 L8 0" fill="none" stroke-width="1.3" />
    </g>
  </g>
  <g v-if="is('forest', 'front') && night > 0.5" :transform="`translate(${owl.x} ${owl.y}) scale(${sx} 1)`" :opacity="(night - 0.5) * 2">
    <g class="owl">
      <circle cx="-2.6" cy="0" r="1.5" fill="#ffd34d" />
      <circle cx="2.6" cy="0" r="1.5" fill="#ffd34d" />
    </g>
  </g>

  <!-- Lago: patos e peixe -->
  <g v-if="ducks" :key="ducks.id" :ref="(el) => play(el, ducks!, () => (ducks = null))" opacity="0">
    <g :transform="`scale(${sx * (ducks.flip ? -1 : 1)} 1)`">
      <g v-for="(dx, i) in [0, -18, -32]" :key="i" :transform="`translate(${dx} ${i})`">
        <path d="M-12 1 L-30 1" stroke="#ffffff" stroke-opacity="0.18" stroke-width="0.8" />
        <ellipse cx="0" cy="-2" rx="6" ry="3" :fill="mixHex(colors[2], '#5a4a32', 0.4)" />
        <circle cx="5" cy="-6" r="2.2" :fill="i === 0 ? '#2f5d3a' : mixHex(colors[2], '#5a4a32', 0.4)" />
        <path d="M7 -6 L9.5 -5.4 L7 -4.8 Z" fill="#e0a040" />
      </g>
    </g>
  </g>
  <g v-if="fish" :key="fish.id" :transform="`translate(${fish.x} ${fish.y})`">
    <g :transform="`scale(${sx} 1)`">
      <ellipse class="fish" cx="0" cy="0" rx="4" ry="1.6" :fill="mixHex(colors[0], '#c8d4e0', 0.5)" />
      <ellipse v-for="k in 2" :key="k" class="ring" :class="`ring${k}`" cx="0" cy="1" rx="10" ry="2.2" fill="none" stroke="#ffffff" stroke-width="0.8" />
      <ellipse v-for="k in 2" :key="`b${k}`" class="ring" :class="`ring${k + 2}`" cx="28" cy="1" rx="10" ry="2.2" fill="none" stroke="#ffffff" stroke-width="0.8" @animationend="k === 2 && (fish = null)" />
    </g>
  </g>

  <!-- Campo: flores e capim -->
  <g v-if="is('field', 'mid')" :opacity="1 - night * 0.7">
    <circle v-for="(f, i) in midFlowers" :key="i" :cx="f.x" :cy="f.y" :r="f.r" :fill="f.color" :transform="`translate(${f.x} 0) scale(${sx} 1) translate(${-f.x} 0)`" />
  </g>
  <g v-if="is('field', 'front')">
    <g
      v-for="(t, i) in tufts"
      :key="i"
      :transform="`translate(${t.x} ${t.y}) scale(${sx} 1)`"
      :fill="t.shade > 0.5 ? grassColors[0] : grassColors[1]"
    >
      <g class="sway" :style="{ '--a': `${swayAngle}deg`, animationDuration: `${t.sway}s`, animationDelay: `-${t.delay}s` }">
        <path
          v-for="(b, k) in t.blades"
          :key="k"
          :d="`M${b.lean * 0.3 - 1.3} 0 Q${b.lean * 0.4} ${-b.h * 0.6} ${b.lean} ${-b.h} Q${b.lean * 0.4 + 0.6} ${-b.h * 0.5} ${b.lean * 0.3 + 1.3} 0 Z`"
        />
      </g>
    </g>
    <g :opacity="1 - night * 0.7">
      <circle v-for="(f, i) in frontFlowers" :key="i" :cx="f.x" :cy="f.y" :r="f.r" :fill="f.color" :transform="`translate(${f.x} 0) scale(${sx} 1) translate(${-f.x} 0)`" />
    </g>
  </g>
</template>

<style scoped>
.spin {
  animation: spin linear infinite;
}
@keyframes spin {
  to {
    transform: rotate(360deg);
  }
}
.mist {
  transition: opacity 20s linear;
}
.mist ellipse {
  animation: drift 40s ease-in-out infinite alternate;
}
@keyframes drift {
  to {
    transform: translateX(60px);
  }
}
.grain {
  animation: blow linear infinite;
  opacity: 0;
}
@keyframes blow {
  0% {
    transform: translate(0, 0);
    opacity: 0;
  }
  15% {
    opacity: 1;
  }
  100% {
    transform: translate(46px, -8px);
    opacity: 0;
  }
}
.beam {
  transform-box: view-box;
  transform-origin: 0 -34px;
  animation: sweep 8s linear infinite;
}
@keyframes sweep {
  0% {
    transform: scaleX(1);
  }
  25% {
    transform: scaleX(0.04);
    opacity: 0.9;
  }
  50% {
    transform: scaleX(-1);
  }
  75% {
    transform: scaleX(0.04);
    opacity: 0.05;
  }
  100% {
    transform: scaleX(1);
  }
}
.whale {
  transform-box: fill-box;
  transform-origin: center;
  animation: breach 3.2s ease-in-out forwards;
}
@keyframes breach {
  0% {
    transform: translate(-30px, 34px) rotate(-35deg);
  }
  45% {
    transform: translate(0, -16px) rotate(-8deg);
  }
  100% {
    transform: translate(34px, 40px) rotate(40deg);
  }
}
.splash {
  opacity: 0;
  animation: splash 3.2s ease-out forwards;
}
@keyframes splash {
  0%,
  10% {
    opacity: 0;
    transform: translateY(6px);
  }
  20% {
    opacity: 0.9;
  }
  45% {
    opacity: 0;
    transform: translateY(-8px);
  }
  80% {
    opacity: 0;
  }
  88% {
    opacity: 0.9;
    transform: translate(34px, -6px);
  }
  100% {
    opacity: 0;
    transform: translate(34px, -12px);
  }
}
.car {
  animation: drive linear infinite;
}
.car.back {
  animation-name: drive-back;
}
@keyframes drive {
  from {
    transform: translateX(-20px);
  }
  to {
    transform: translateX(1460px);
  }
}
@keyframes drive-back {
  from {
    transform: translateX(1460px);
  }
  to {
    transform: translateX(-20px);
  }
}
.owl {
  transform-box: fill-box;
  transform-origin: center;
  animation: owl 7s infinite;
}
@keyframes owl {
  0%,
  92%,
  100% {
    transform: scaleY(1);
  }
  95% {
    transform: scaleY(0.1);
  }
}
.fish {
  transform-box: fill-box;
  transform-origin: center;
  animation: jump 1.1s ease-in-out forwards;
}
@keyframes jump {
  0% {
    transform: translate(0, 4px) rotate(-60deg);
    opacity: 0;
  }
  10% {
    opacity: 1;
  }
  50% {
    transform: translate(14px, -20px) rotate(0deg);
  }
  90% {
    opacity: 1;
  }
  100% {
    transform: translate(28px, 4px) rotate(60deg);
    opacity: 0;
  }
}
.ring {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: ring 2.4s ease-out forwards;
}
.ring2 {
  animation-delay: 0.3s;
}
.ring3 {
  animation-delay: 1s;
}
.ring4 {
  animation-delay: 1.3s;
}
@keyframes ring {
  0% {
    transform: scale(0.2);
    opacity: 0.7;
  }
  100% {
    transform: scale(1.8);
    opacity: 0;
  }
}
.sway {
  animation: sway ease-in-out infinite alternate;
}
@keyframes sway {
  from {
    transform: rotate(calc(var(--a) * -0.4));
  }
  to {
    transform: rotate(var(--a));
  }
}
@media (prefers-reduced-motion: reduce) {
  .spin,
  .mist ellipse,
  .grain,
  .beam,
  .car,
  .owl,
  .sway {
    animation: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia): as mesmas regras. */
:root.deskweb-reduce-motion .spin,
:root.deskweb-reduce-motion .mist ellipse,
:root.deskweb-reduce-motion .grain,
:root.deskweb-reduce-motion .beam,
:root.deskweb-reduce-motion .car,
:root.deskweb-reduce-motion .owl,
:root.deskweb-reduce-motion .sway {
  animation: none;
}
</style>
