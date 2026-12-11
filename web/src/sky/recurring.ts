import { onBeforeUnmount, watch } from 'vue'

const reduceMotion = () => window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false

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
