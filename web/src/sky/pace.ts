// Ritmo da cena. No WebKit, animar um elemento HTML (transform/opacity) sai de graça, mas qualquer animação ou
// transição DENTRO de um SVG redesenha a paisagem inteira a cada quadro da tela, mesmo que seja uma só. Aqui
// todas elas andam juntas, poucas vezes por segundo.
import { onBeforeUnmount, onMounted, type Ref } from 'vue'

/** Quadros por segundo da paisagem. O custo cresce em linha reta com este número. */
export const SCENE_FPS = 12
/** Intervalo para achar animações novas. Não ouça `animationstart`: ver `finished.ts`. */
const SCAN_MS = 1000
/** Depois de uma pausa longa (Mac dormindo, página oculta) a cena continua de onde estava. */
const MAX_STEP_MS = 250

const halted = new WeakSet<Animation>()
/** Parada de propósito (moinho sem vento): o ritmo não a faz andar até `resumePace`. */
export const haltPace = (animation: Animation) => void halted.add(animation)
export const resumePace = (animation: Animation) => void halted.delete(animation)

/** Só o que está dentro de um SVG: o próprio `<svg>` de fora é uma caixa HTML, animada de graça. */
export function isInsideSvg(target: Element | null | undefined): boolean {
  return !!target && 'ownerSVGElement' in target && target.ownerSVGElement != null
}

function targetOf(animation: Animation): Element | null {
  return (animation.effect as KeyframeEffect | null)?.target ?? null
}

interface Paced {
  end: number
  /** `animation-play-state: paused` no CSS, que o navegador ignora depois de um `pause()`. */
  held: boolean
}

export interface Pacer {
  scan: () => void
  tick: (elapsedMs: number) => void
  /** Devolve as animações ao navegador. */
  release: () => void
}

export function createPacer(root: Element): Pacer {
  const paced = new Map<Animation, Paced>()

  function heldByCss(animation: Animation): boolean {
    if (!('animationName' in animation)) return false
    const target = targetOf(animation)
    return !!target && getComputedStyle(target).animationPlayState.split(',').every((s) => s.trim() === 'paused')
  }

  function scan() {
    for (const animation of root.getAnimations?.({ subtree: true }) ?? []) {
      if (paced.has(animation) || animation.playState !== 'running' || !isInsideSvg(targetOf(animation))) continue
      const end = Number(animation.effect!.getComputedTiming().endTime)
      animation.pause()
      paced.set(animation, { end, held: false })
    }
    for (const [animation, state] of paced) {
      if (!targetOf(animation)?.isConnected) paced.delete(animation)
      else state.held = heldByCss(animation)
    }
  }

  function tick(elapsedMs: number) {
    const step = Math.min(elapsedMs, MAX_STEP_MS)
    for (const [animation, { end, held }] of paced) {
      // Cancelada pela página: mexer em `currentTime` a traria de volta.
      if (animation.playState === 'idle' || animation.playState === 'finished') {
        paced.delete(animation)
        continue
      }
      if (animation.playState === 'running') animation.pause() // alguém chamou `play()`
      if (held || halted.has(animation)) continue
      const next = Number(animation.currentTime ?? 0) + step * animation.playbackRate
      if (next >= end) {
        paced.delete(animation)
        animation.finish() // dispara o aviso de término
      } else animation.currentTime = next
    }
  }

  function release() {
    for (const animation of paced.keys()) if (animation.playState === 'paused' && !halted.has(animation)) animation.play()
    paced.clear()
  }

  return { scan, tick, release }
}

/** Liga o ritmo à cena enquanto o componente existir. */
export function useScenePace(root: Ref<Element | null>, fps = SCENE_FPS) {
  let pacer: Pacer | null = null
  let element: Element | null = null
  let ticking = 0
  let scanning = 0
  const scan = () => pacer?.scan()

  onMounted(() => {
    element = root.value
    if (!element || typeof element.getAnimations !== 'function') return
    pacer = createPacer(element)
    scan()
    element.addEventListener('transitionrun', onTransition)
    scanning = window.setInterval(scan, SCAN_MS)
    let last = performance.now()
    ticking = window.setInterval(() => {
      const now = performance.now()
      pacer?.tick(now - last)
      last = now
    }, 1000 / fps)
  })

  // Uma rajada inicia dezenas de transições no mesmo quadro: uma busca só basta.
  let queued = false
  function onTransition() {
    if (queued) return
    queued = true
    queueMicrotask(() => {
      queued = false
      scan()
    })
  }

  onBeforeUnmount(() => {
    window.clearInterval(ticking)
    window.clearInterval(scanning)
    element?.removeEventListener('transitionrun', onTransition)
    pacer?.release()
    pacer = null
  })
}

/**
 * Muda a velocidade de uma animação pela duração, sem ela pular de lugar. `playbackRate` diferente de 1 tira a
 * animação do caminho gratuito do WebKit, e a página inteira passa a ser refeita a cada quadro. `currentTime`
 * negativo também: por isso o atraso negativo do CSS vira tempo já andado.
 */
export function setLoopDuration(animation: Animation, durationMs: number) {
  const effect = animation.effect
  if (!effect) return
  const { duration, delay = 0 } = effect.getTiming()
  const current = Number(duration)
  if (!(current > 0) || !(durationMs > 0)) return
  if (Math.abs(current - durationMs) < 1 && delay === 0) return
  const active = Number(animation.currentTime ?? 0) - delay
  effect.updateTiming({ duration: durationMs, delay: 0 })
  animation.currentTime = (active * durationMs) / current
}
