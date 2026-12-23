import type { ObjectDirective } from 'vue'

type Done = (animationName: string) => void
const handlers = new WeakMap<Element, Done>()

/**
 * `v-finished="() => (bird = null)"`: chama quando uma animação CSS do próprio elemento termina.
 *
 * Use no lugar do evento `animationend`. No WebKit, um único ouvinte de `animationstart`, `animationend` ou
 * `animationiteration`, mesmo já removido, acorda a página a cada recomeço de TODAS as animações: com chuva
 * (200 gotas), de 0,1% para 15% de CPU. O `finish` da própria animação não tem esse custo.
 */
export const vFinished: ObjectDirective<Element, Done> = {
  mounted(el, { value }) {
    handlers.set(el, value)
    for (const animation of el.getAnimations?.() ?? []) {
      animation.addEventListener('finish', () => handlers.get(el)?.((animation as CSSAnimation).animationName ?? ''))
    }
  },
  updated(el, { value }) {
    handlers.set(el, value)
  },
  beforeUnmount(el) {
    handlers.delete(el)
  },
}
