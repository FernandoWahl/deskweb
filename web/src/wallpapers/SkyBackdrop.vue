<script setup lang="ts">
// Base reutilizável de céu ao vivo para papéis de parede da Galeria (*.wallpaper.vue).
// Desenha céu, estrelas, meteoros, sol, lua astronômica, clima, OVNI, cabeçalho e faixa inferior,
// e expõe os slots #back, #mid, #front (dentro do SVG 1440×340) + #air (acima do SVG) com todo o estado calculado.
import { computed, onBeforeUnmount, ref, shallowRef, watch } from 'vue'
import type { DeskContext, SystemSnapshot, WeatherSnapshot } from '../deskweb/types'
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { computeSky, phaseName, sunDayPath, type Location } from '../sky/astro'
import { createClock, type Simulation } from '../sky/clock'
import type { RareEventTrigger } from '../sky/debug'
import { arcFor, makeStars } from '../sky/geometry'
import { BOX } from '../sky/landscapes'
import { agentActivity, momentsFor, networkTrafficLevel, seasonFor, type CityAgentState, type Season } from '../sky/life'
import MoonDisc from '../sky/MoonDisc.vue'
import { useScenePace } from '../sky/pace'
import { moonVisibility } from '../sky/moonlight'
import { moonPlacement, sunPlacement, tracePath } from '../sky/skypath'
import { blendFor, mixHex, resolveColors } from '../sky/scene'
import ShootingStars from '../sky/ShootingStars.vue'
import SkyUfo from '../sky/SkyUfo.vue'
import SkyWeather from '../sky/SkyWeather.vue'
import { contextNote, formatClock, formatDate, momentLabel } from '../sky/text'
import { classifyWeather, weatherSummary } from '../sky/weather'

const props = withDefaults(
  defineProps<{
    location?: Location
    options?: Record<string, unknown>
    system?: SystemSnapshot | null
    context?: DeskContext | null
    weather?: { snapshot: WeatherSnapshot; forced?: boolean } | null
    simulation?: Simulation
    /** 3 caminhos SVG (back, mid, front) no viewBox 1440×340; null se o papel desenhar o próprio fundo. */
    layers?: readonly [string, string, string] | null
    /** Permite que o papel ajuste a paleta das 3 camadas conforme estação/clima. */
    tintColors?: (base: readonly [string, string, string], state: { night: number; season: Season }) => readonly [string, string, string]
    interactive?: boolean
    rareEvent?: RareEventTrigger | null
  }>(),
  {
    location: () => ({ lat: -23.55, lon: -46.63, city: 'São Paulo' }),
    options: () => ({}),
    system: null,
    context: null,
    weather: null,
    simulation: () => ({ start: null, speed: 1 }),
    layers: null,
    tintColors: undefined,
    interactive: false,
    rareEvent: null,
  },
)

const emit = defineEmits<{ tap: [point: { x: number; y: number }] }>()

const SKY_INTERVAL = 10_000
let clock = createClock(props.simulation)
const now = ref(clock())
const sky = shallowRef(computeSky(now.value, props.location))
const size = ref({ width: window.innerWidth, height: window.innerHeight })

const sceneEl = ref<HTMLElement | null>(null)
useScenePace(sceneEl)

let lastSky = Date.now()
let timer = 0
function startTimer() {
  window.clearInterval(timer)
  const fast = props.simulation.speed > 1
  timer = window.setInterval(() => {
    now.value = clock()
    if (fast || Date.now() - lastSky >= SKY_INTERVAL) {
      sky.value = computeSky(now.value, props.location)
      lastSky = Date.now()
    }
  }, fast ? 200 : 1000)
}
startTimer()

watch(
  () => [props.simulation.start?.getTime() ?? null, props.simulation.speed],
  () => {
    clock = createClock(props.simulation)
    now.value = clock()
    sky.value = computeSky(now.value, props.location)
    lastSky = Date.now()
    startTimer()
  },
)
watch(
  () => [props.location.lat, props.location.lon],
  () => {
    sky.value = computeSky(now.value, props.location)
    lastSky = Date.now()
  },
)

const onResize = () => (size.value = { width: window.innerWidth, height: window.innerHeight })
window.addEventListener('resize', onResize)
onBeforeUnmount(() => {
  window.clearInterval(timer)
  window.removeEventListener('resize', onResize)
})

const optBool = (key: string, fallback: boolean) => (typeof props.options[key] === 'boolean' ? (props.options[key] as boolean) : fallback)
const optNum = (key: string, fallback: number) => (typeof props.options[key] === 'number' ? (props.options[key] as number) : fallback)

const showClock = computed(() => optBool('clock', true))
const showDate = computed(() => optBool('date', true))
const showPlace = computed(() => optBool('place', true))
const showInfo = computed(() => optBool('info', true))
const infoBottom = computed(() => optNum('infoBottom', 90))
const showSunPath = computed(() => optBool('sunPath', true))
const weatherEffectsOn = computed(() => optBool('weatherEffects', true))
const weatherInfoOn = computed(() => optBool('weatherInfo', true))
const contextLabel = computed(() => {
  if (!optBool('context', false) || !props.context) return null
  const screen = props.context.screen.name
  const space = props.context.space
  if (!space) return screen
  if (space.fullscreen) return t('{screen} · tela cheia', { screen })
  if (space.index == null) return screen
  return space.count
    ? t('{screen} · Mesa {n} de {count}', { screen, n: space.index, count: space.count })
    : t('{screen} · Mesa {n}', { screen, n: space.index })
})

const paused = computed(() => props.system?.power?.lowPowerMode === true)
const stars = makeStars()
const blend = computed(() => blendFor(sky.value.sunAltitude, sky.value.morning))
const colors = computed(() => resolveColors(blend.value))
const arc = computed(() => arcFor(size.value.width, size.value.height))
const sunPlace = computed(() => sunPlacement(sky.value, props.location.lat, arc.value))
const sunPoint = computed(() => sunPlace.value.point)
/** Caminho pontilhado do dia de hoje (recalcula uma vez por dia, ou ao trocar de lugar ou de tamanho). */
const dayKey = computed(() => now.value.toDateString())
const sunTrail = computed(() => {
  void dayKey.value
  return tracePath(sunDayPath(now.value, props.location), props.location.lat, arc.value)
})
const moonPlace = computed(() => moonPlacement(sky.value, props.location.lat, arc.value))
const moonPoint = computed(() => moonPlace.value.point)

const weatherScene = computed(() =>
  props.weather
    ? classifyWeather(props.weather.snapshot, { sunAltitude: sky.value.sunAltitude, hour: now.value.getHours() }, !!props.weather.forced)
    : null,
)
const effects = computed(() => (weatherEffectsOn.value ? weatherScene.value : null))
const cloudCover = computed(() => effects.value?.clouds ?? 0)
const veil = computed(() => 1 - cloudCover.value * 0.85)
// Lua: com o brilho todo à noite (halo); de dia, se estiver no céu, pálida e sem o lado escuro.
const moonSeen = computed(() => moonVisibility(sky.value.sunAltitude, sky.value.moonIllumination))
const moonOpacity = computed(() => moonSeen.value.night * veil.value * moonPlace.value.visible)
const moonDiscOpacity = computed(() => moonSeen.value.disc * veil.value * moonPlace.value.visible)
const nightLevel = computed(() => colors.value.stars)
const night = computed(() => nightLevel.value > 0.9 && cloudCover.value < 0.5)
const season = computed<Season>(() => seasonFor(now.value, props.location.lat))
const moments = computed(() => momentsFor(sky.value.sunAltitude, sky.value.morning))
const wind = computed(() => effects.value?.wind ?? 0.15)
const snowy = computed(() => !!effects.value?.snow)
const puddles = computed(() => !!effects.value && (effects.value.rain > 0 || effects.value.rainbow))
const cpu = computed(() => props.system?.cpu?.usage ?? null)
const traffic = computed(() => {
  const net = props.system?.network
  return net ? networkTrafficLevel(net.download + net.upload) : 0.25
})
const agentState = computed<CityAgentState>(() => agentActivity(props.context?.agents))
const sunX = computed(() => (sunPoint.value && sky.value.sunAltitude > -2 ? (sunPoint.value.x / Math.max(1, size.value.width)) * BOX.width : null))

const landColors = computed<readonly [string, string, string]>(() => {
  const dim = (effects.value?.overcast ?? 0) * 0.35 * (1 - nightLevel.value)
  const base = (
    dim > 0 ? colors.value.mountains.map((c) => mixHex(c, '#4b525e', dim)) : colors.value.mountains
  ) as [string, string, string]
  return props.tintColors ? props.tintColors(base, { night: nightLevel.value, season: season.value }) : base
})

const slotState = computed(() => ({
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  snowy: snowy.value,
  fog: effects.value?.fog ?? 0,
  storm: effects.value?.climate === 'storm',
  cloudCover: cloudCover.value,
  puddles: puddles.value,
  sunX: sunX.value,
  width: size.value.width,
  height: size.value.height,
  paused: paused.value,
  cpu: cpu.value,
  traffic: traffic.value,
  agentState: agentState.value,
  hour: now.value.getHours(),
  rareEvent: props.rareEvent,
}))

const time = computed(() => fmt().timeParts(now.value))
const date = computed(() => formatDate(now.value))
const place = computed(() => [props.location.city, momentLabel(sky.value, now.value)].filter(Boolean).join(' · '))
const note = computed(() => contextNote(sky.value, now.value))
const moonText = computed(() => `${t(phaseName(sky.value.moonPhaseAngle))} · ${Math.round(sky.value.moonIllumination * 100)}%`)
const weatherText = computed(() => (weatherInfoOn.value && weatherScene.value ? weatherSummary(weatherScene.value) : null))
const at = (p: { x: number; y: number }) => ({ left: `${p.x}px`, top: `${p.y}px` })

function onLandClick(event: MouseEvent) {
  if (!props.interactive) return
  const box = (event.currentTarget as SVGSVGElement).getBoundingClientRect()
  const w = box.width || size.value.width || BOX.width
  const h = box.height || BOX.height
  emit('tap', {
    x: ((event.clientX - box.left) / w) * BOX.width,
    y: ((event.clientY - box.top) / h) * BOX.height,
  })
}
</script>

<template>
  <main ref="sceneEl" class="sky-backdrop">
    <div class="sky-layer" :style="{ background: blend.base.sky }" />
    <div class="sky-layer" :style="{ background: blend.top.sky, opacity: blend.weight }" />
    <div v-if="colors.stars * veil > 0.01" class="stars" :class="{ paused }" :style="{ opacity: colors.stars * veil }" aria-hidden="true">
      <span
        v-for="(star, i) in stars"
        :key="i"
        class="star"
        :class="{ flicker: star.flicker }"
        :style="{
          left: `${star.x}%`,
          top: `${star.y}%`,
          width: `${star.size}px`,
          height: `${star.size}px`,
          opacity: star.opacity,
          animationDelay: star.flicker ? `${star.flickerDelay}s` : `${star.delay}s`,
          animationDuration: star.flicker ? `${star.flickerDuration}s` : undefined,
        }"
      />
    </div>

    <ShootingStars :active="night" :width="size.width" :height="size.height" :paused="paused" :rare-event="rareEvent" />
    <SkyUfo :active="night" :width="size.width" :height="size.height" :paused="paused" :rare-event="rareEvent" />

    <svg v-if="showSunPath" class="arc" :viewBox="`0 0 ${size.width} ${size.height}`" aria-hidden="true">
      <path :d="sunTrail" fill="none" stroke="rgba(255,255,255,0.08)" stroke-width="1" stroke-dasharray="3 6" />
    </svg>

    <template v-if="sunPoint">
      <div
        class="body"
        aria-hidden="true"
        :style="{ ...at(sunPoint), opacity: veil * sunPlace.visible, width: '420px', height: '420px', background: `radial-gradient(circle, ${colors.glow} 0%, rgba(0,0,0,0) 65%)` }"
      />
      <div
        class="body"
        aria-hidden="true"
        :style="{ ...at(sunPoint), opacity: Math.max(0.15, veil) * sunPlace.visible, width: '76px', height: '76px', background: colors.sun, boxShadow: `0 0 60px 12px ${colors.halo}` }"
      />
    </template>

    <template v-if="moonPoint && moonDiscOpacity > 0">
      <div
        v-if="moonOpacity > 0"
        class="body"
        aria-hidden="true"
        :style="{ ...at(moonPoint), opacity: moonOpacity, width: '300px', height: '300px', background: 'radial-gradient(circle, rgba(220,228,255,0.16) 0%, rgba(220,228,255,0) 65%)' }"
      />
      <MoonDisc
        class="body"
        :style="{ ...at(moonPoint), opacity: moonDiscOpacity, transform: `translate(-50%, -50%) scale(${moonPlace.scale})` }"
        :size="64"
        :illumination="sky.moonIllumination"
        :phase-angle="sky.moonPhaseAngle"
        :latitude="location.lat"
        :tilt="moonPlace.tilt"
        :warm="moonPlace.warm"
        shadow="#0d1430"
        :dark-side="moonSeen.night"
        :glow="moonSeen.night > 0.5"
      />
    </template>

    <SkyWeather
      v-if="effects"
      part="sky"
      :scene="effects"
      :night="nightLevel"
      :sun="sunPoint ? { x: sunPoint.x, altitude: sky.sunAltitude } : null"
      :width="size.width"
      :height="size.height"
      :paused="paused"
    />

    <svg
      class="land"
      :class="{ paused, touchable: interactive }"
      aria-hidden="true"
      :viewBox="`0 0 ${BOX.width} ${BOX.height}`"
      preserveAspectRatio="none"
      @click="onLandClick"
    >
      <path v-if="layers" :d="layers[0]" :fill="landColors[0]" />
      <slot name="back" v-bind="slotState" />
      <path v-if="layers" :d="layers[1]" :fill="landColors[1]" />
      <slot name="mid" v-bind="slotState" />
      <path v-if="layers" :d="layers[2]" :fill="landColors[2]" />
      <slot name="front" v-bind="slotState" />
    </svg>

    <slot name="air" v-bind="slotState" />

    <SkyWeather
      v-if="effects"
      part="air"
      :scene="effects"
      :night="nightLevel"
      :sun="sunPoint ? { x: sunPoint.x, altitude: sky.sunAltitude } : null"
      :width="size.width"
      :height="size.height"
      :paused="paused"
    />

    <header v-if="showClock || showDate || showPlace || contextLabel" class="head">
      <p v-if="showClock" class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></p>
      <p v-if="showDate" class="date">{{ date }}</p>
      <p v-if="showPlace" class="place">{{ place }}</p>
      <span v-if="contextLabel" class="chip">{{ contextLabel }}</span>
    </header>

    <footer v-if="showInfo" class="foot" :style="{ bottom: `${infoBottom}px` }">
      <div class="item">
        <span class="label">{{ t('Nascer do sol') }}</span>
        <span class="value">{{ formatClock(sky.sunrise) }}</span>
      </div>
      <div class="item">
        <span class="label">{{ t('Pôr do sol') }}</span>
        <span class="value">{{ formatClock(sky.sunset) }}</span>
      </div>
      <div class="item">
        <span class="label">{{ t('Lua') }}</span>
        <span class="value moon-line">
          <MoonDisc :size="14" :illumination="sky.moonIllumination" :phase-angle="sky.moonPhaseAngle" :latitude="location.lat" shadow="rgba(13,20,48,0.85)" />
          {{ moonText }}
        </span>
      </div>
      <div v-if="weatherText" class="item">
        <span class="label">{{ t('Tempo') }}</span>
        <span class="value">{{ weatherText }}</span>
      </div>
      <div v-if="note" class="item note">
        <span class="value">{{ note }}</span>
      </div>
    </footer>
  </main>
</template>

<style scoped>
.sky-backdrop {
  position: relative;
  width: 100vw;
  height: 100vh;
  overflow: hidden;
  user-select: none;
  color: rgba(255, 255, 255, 0.94);
  font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Display', Inter, sans-serif;
}
.sky-layer,
.stars,
.arc {
  position: absolute;
  inset: 0;
  pointer-events: none;
}
.star {
  position: absolute;
  border-radius: 50%;
  background: #fff;
}
.star.twinkle {
  animation: sb-twinkle 4s ease-in-out infinite;
}
.star.flicker {
  animation: sb-twinkle 2.4s ease-in-out infinite;
}
@keyframes sb-twinkle {
  50% { opacity: 0.2; }
}
.body {
  position: absolute;
  transform: translate(-50%, -50%);
  border-radius: 50%;
  pointer-events: none;
}
.land {
  position: absolute;
  left: 0;
  right: 0;
  bottom: 0;
  width: 100%;
  height: 340px;
  pointer-events: none;
}
.land.touchable {
  pointer-events: auto;
  cursor: pointer;
}
.head {
  position: absolute;
  top: 56px;
  left: 50%;
  transform: translateX(-50%);
  text-align: center;
  pointer-events: none;
  text-shadow: 0 2px 18px rgba(0, 0, 0, 0.35);
}
.time {
  margin: 0;
  font-size: 76px;
  font-weight: 200;
  letter-spacing: -2px;
  line-height: 1;
}
.period {
  font-size: 24px;
  margin-left: 6px;
  opacity: 0.7;
}
.date {
  margin: 8px 0 0;
  font-size: 16px;
  opacity: 0.85;
}
.place {
  margin: 6px 0 0;
  font-size: 13px;
  opacity: 0.72;
}
.chip {
  display: inline-block;
  margin-top: 8px;
  padding: 3px 10px;
  border-radius: 99px;
  background: rgba(0, 0, 0, 0.28);
  font-size: 11px;
  opacity: 0.85;
}
.foot {
  position: absolute;
  left: 50%;
  transform: translateX(-50%);
  display: flex;
  gap: 28px;
  align-items: center;
  padding: 10px 20px;
  border-radius: 16px;
  background: rgba(10, 14, 26, 0.34);
  backdrop-filter: blur(12px);
  pointer-events: none;
}
.item {
  display: flex;
  flex-direction: column;
  gap: 2px;
}
.label {
  font-size: 10px;
  text-transform: uppercase;
  letter-spacing: 0.06em;
  opacity: 0.62;
}
.value {
  font-size: 13px;
  font-weight: 500;
}
.moon-line {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.paused * {
  animation-play-state: paused !important;
}
</style>
