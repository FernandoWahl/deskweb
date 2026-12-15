// Aurora boreal do Glaciar: de vez em quando, com a noite fechada e o céu limpo, cortinas verdes e
// violeta dançam no céu por um ou dois minutos. No inverno ela vem mais vezes; a Rede deixa as cortinas
// mais vivas; o menu de debug chama uma na hora (e ela aparece até no crepúsculo, para dar para ver).
import { onBeforeUnmount, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import type { Season } from './life'
import { useRecurring } from './recurring'

export interface AuroraState {
  on: boolean
  /** Chamada pelo menu de debug. */
  forced: boolean
  /** Muda a cada aurora, para o desenho variar. */
  seed: number
}

const clamp01 = (n: number) => Math.min(1, Math.max(0, n))

/** Quanto da aurora se vê (0 a 1): só com o céu escuro e limpo; chamada no debug, aparece já no crepúsculo. */
export function auroraVisibility(night: number, cloudCover: number, forced: boolean): number {
  const dark = clamp01((night - 0.55) / 0.35)
  const clear = 1 - clamp01(cloudCover * 1.2)
  return Math.max(forced ? 0.75 : 0, dark) * clear
}

/** Brilho das cortinas pela Rede (0 a 1): de 0,55 com a rede parada até 1 com tráfego alto. */
export function auroraIntensity(traffic: number): number {
  return 0.55 + 0.45 * clamp01(traffic)
}

/** Segundos até a próxima aurora: rara de verdade, mais frequente no inverno, quase seguida com `often`. */
export function nextAuroraDelay(first: boolean, season: Season, often: boolean, random: () => number = Math.random): number {
  if (often) return 4 + random() * 4
  const base = first ? 20 + random() * 100 : 300 + random() * 600
  return season === 'winter' ? base * 0.6 : base
}

export function useAurora(opts: {
  active: () => boolean
  often: () => boolean
  season: () => Season
  rareEvent: () => RareEventTrigger | null | undefined
}) {
  const state = ref<AuroraState>({ on: false, forced: false, seed: 0 })
  let offTimer: number | undefined

  function show(seconds: number, forced: boolean) {
    window.clearTimeout(offTimer)
    state.value = { on: true, forced, seed: state.value.seed + 1 }
    offTimer = window.setTimeout(() => (state.value = { ...state.value, on: false }), seconds * 1000)
  }

  useRecurring(
    opts.active,
    (first) => nextAuroraDelay(first, opts.season(), opts.often()),
    () => show(80 + Math.random() * 70, false),
  )
  watch(
    () => opts.rareEvent()?.seq,
    () => {
      if (opts.rareEvent()?.kind === 'aurora') show(70, true)
    },
  )
  onBeforeUnmount(() => window.clearTimeout(offTimer))
  return state
}
