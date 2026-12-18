// Rajadas de vento: o vento de fundo é constante, e de tempos em tempos vem uma rajada de alguns segundos.
// Uma só para a cena inteira, para o céu (chuva, riscos, folhas) e o chão (capim, árvores, moinho) se
// mexerem juntos.
import { onBeforeUnmount, ref, watch, type Ref } from 'vue'
import { useRecurring } from './recurring'

/**
 * Há rajadas: só com vento forte na previsão (rajadas acima de STRONG_GUSTS, o mesmo limite do "Vento forte").
 * Vento moderado deixa só o balanço de fundo, sem rajadas que o tempo não anuncia.
 */
export const gustyWind = (scene: { wind: number; strongWind: boolean }) => scene.strongWind

/** Segundos até a próxima rajada: mais seguidas com mais vento. */
export function gustInterval(wind: number, first: boolean, often: boolean, random = Math.random): number {
  if (often) return 3 + random() * 2
  if (first) return 2 + random() * 5
  return 8 + random() * (18 - wind * 8)
}

/** Duração de uma rajada, em segundos. */
export const gustLength = (wind: number, random = Math.random) => 2.5 + wind * 3 + random() * 1.5

/** Inclinação extra (graus) de capim, juncos e árvores durante a rajada. */
export const gustLean = (wind: number) => 3 + wind * 7

/** `manual`: cada mudança dispara uma rajada na hora (botão do Debug da Cena), com qualquer vento. */
export function useGust(active: () => boolean, wind: () => number, often: () => boolean, manual?: () => number): Ref<boolean> {
  const gust = ref(false)
  let end: number | undefined
  const blow = (seconds: number) => {
    gust.value = true
    window.clearTimeout(end)
    end = window.setTimeout(() => (gust.value = false), seconds * 1000)
  }
  useRecurring(active, (first) => gustInterval(wind(), first, often()), () => blow(gustLength(wind())))
  if (manual) watch(manual, () => blow(gustLength(Math.max(0.5, wind()))))
  onBeforeUnmount(() => window.clearTimeout(end))
  return gust
}
