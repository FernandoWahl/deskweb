<script setup lang="ts">
// A ISS cruzando o céu: um ponto firme e brilhante que anda ~1° por segundo, de oeste para leste.
// Fora das passagens confere a cada 20 s; durante uma, a cada segundo, com transição linear entre as posições.
import { computed, onBeforeUnmount, shallowRef, watch } from 'vue'
import type { Location } from './astro'
import type { Arc } from './geometry'
import { demoIssLook, issBrightness, issLook, issVisible, makeSatrec, type IssLook, type OrbitElements } from './iss'
import { project, starArc } from './starfield'

const props = defineProps<{
  elements: OrbitElements | null
  /** Relógio da cena (simulação incluída). */
  now: () => Date
  location: Location
  arc: Arc
  sunAltitude: number
  /** Debug da Cena: passagem de mentira, sempre visível. */
  demo: boolean
  /** Modo interação: escreve "ISS" ao lado. */
  label: boolean
  paused: boolean
  /** 0–1: nuvens escondem. */
  veil: number
}>()

/** Passando agora: 'screen' quando aparece na tela; senão o lado do céu para onde olhar. */
export type IssWhere = 'screen' | 'north' | 'east' | 'south' | 'west' | null

const emit = defineEmits<{ visible: [IssWhere] }>()

const satrec = computed(() => makeSatrec(props.elements, props.now()))
const look = shallowRef<IssLook | null>(null)

function update() {
  const date = props.now()
  if (props.demo) look.value = demoIssLook(date)
  else look.value = satrec.value ? issLook(satrec.value, date, props.location) : null
}

const shown = computed(() => props.demo || issVisible(look.value, props.sunAltitude))
const point = computed(() => {
  if (!shown.value || !look.value) return null
  const p = project({ altitude: look.value.altitude, azimuth: look.value.azimuth }, props.location.lat, starArc(props.arc))
  return { ...p, alpha: issBrightness(look.value) * p.visible * props.veil }
})

let timer = 0
function schedule() {
  window.clearTimeout(timer)
  if (props.paused && !props.demo) return
  update()
  // Perto ou durante uma passagem, a cada segundo; longe, a cada 20 s.
  const near = props.demo || (look.value !== null && look.value.altitude > -5)
  timer = window.setTimeout(schedule, near ? 1000 : 20_000)
}
schedule()
watch(() => [props.elements, props.demo, props.paused, props.location.lat, props.location.lon], schedule)
const where = computed<IssWhere>(() => {
  if (!shown.value || !look.value) return null
  const p = point.value
  if (p && p.x > 0 && p.x < props.arc.cx * 2) return 'screen'
  const sides = ['north', 'east', 'south', 'west'] as const
  return sides[Math.round(look.value.azimuth / 90) % 4]!
})
watch(where, (v) => emit('visible', v), { immediate: true })
onBeforeUnmount(() => window.clearTimeout(timer))
</script>

<template>
  <div
    v-if="point"
    class="iss"
    aria-hidden="true"
    :style="{ left: `${point.x}px`, top: `${point.y}px`, opacity: point.alpha }"
  >
    <span class="dot" />
    <span v-if="label" class="tag">ISS</span>
  </div>
</template>

<style scoped>
.iss {
  position: absolute;
  pointer-events: none;
  transition:
    left 1s linear,
    top 1s linear,
    opacity 1s linear;
}
.dot {
  position: absolute;
  left: -2.5px;
  top: -2.5px;
  width: 5px;
  height: 5px;
  border-radius: 50%;
  background: #fffdf4;
  box-shadow:
    0 0 6px 2px rgba(255, 252, 235, 0.75),
    0 0 14px 4px rgba(255, 250, 230, 0.25);
}
.tag {
  position: absolute;
  left: 9px;
  top: -6px;
  font-size: 10px;
  letter-spacing: 0.12em;
  color: rgba(230, 236, 255, 0.6);
}
</style>
