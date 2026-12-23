import { onBeforeUnmount, watch, type Ref } from 'vue'
import { haltPace, resumePace } from './pace'

/** Classe no `<html>` quando o app pede movimento reduzido (Ajustes › Energia). */
export const REDUCE_MOTION_CLASS = 'deskweb-reduce-motion'

export const reduceMotion = () =>
  document.documentElement.classList.contains(REDUCE_MOTION_CLASS) ||
  (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false)

/**
 * Animação contínua via Web Animations API cuja velocidade (`playbackRate`) muda sem jamais
 * resetar ou dar tranco no ângulo/posição (evita o salto causado por trocar `animation-duration` no CSS).
 */
export function useSmoothAnimation(
  target: Ref<Element | null>,
  keyframes: Keyframe[],
  baseDurationMs: number,
  rate: () => number,
) {
  let anim: Animation | null = null

  function syncRate(r: number) {
    const el = target.value
    const effective = reduceMotion() ? 0 : Math.max(0, r)
    if (el) el.setAttribute('data-rate', effective.toFixed(3))
    if (!anim) return
    if (effective <= 0) {
      haltPace(anim)
      if (anim.playState !== 'paused') anim.pause()
      return
    }
    resumePace(anim)
    if (typeof anim.updatePlaybackRate === 'function') anim.updatePlaybackRate(effective)
    else anim.playbackRate = effective
    if (anim.playState === 'paused') anim.play()
  }

  watch(
    target,
    (el) => {
      anim?.cancel()
      anim = null
      if (!el || typeof el.animate !== 'function') return
      anim = el.animate(keyframes, { duration: baseDurationMs, iterations: Infinity, easing: 'linear' })
      anim.finished?.catch(() => {})
      syncRate(rate())
    },
    { immediate: true, flush: 'sync' },
  )

  watch(rate, (r) => syncRate(r), { immediate: true, flush: 'sync' })

  onBeforeUnmount(() => {
    anim?.cancel()
    anim = null
  })
}

/**
 * Dispara `fire` de tempos em tempos enquanto `active()` for verdadeiro.
 * `nextDelay(first)` diz quantos segundos esperar. Com "reduzir movimento" no macOS, nunca dispara.
 * Com a página oculta, pula a vez.
 */
export function useRecurring(active: () => boolean, nextDelay: (first: boolean) => number, fire: () => void) {
  let timer: number | undefined
  const schedule = (first: boolean) => {
    window.clearTimeout(timer)
    timer = window.setTimeout(() => {
      if (active() && !document.hidden) fire()
      schedule(false)
    }, nextDelay(first) * 1000)
  }
  watch(
    () => active() && !reduceMotion(),
    (on) => (on ? schedule(true) : window.clearTimeout(timer)),
    { immediate: true },
  )
  onBeforeUnmount(() => window.clearTimeout(timer))
}
