// Lab › Comparar: o mesmo papel de parede em duas metades, cada uma num iframe do próprio Lab (`embed=1`),
// para cada lado ter o seu tamanho de tela. O lado B é o Debug da Cena do lado A com clima e hora trocados.
import { patchSearch } from '../sky/debug'

export interface CompareB {
  /** Clima do lado B (`''`: o mesmo do A). */
  climate: string
  /** Hora do lado B, `HH:MM` (`''`: a mesma do A). */
  time: string
}

/** Query do Debug da Cena do lado B. A hora vai no dia que o A usa (ou hoje). */
export function compareSearch(aSearch: string, b: CompareB, today = new Date()): string {
  const patch: Record<string, string | null> = {}
  if (b.climate) patch.weather = b.climate
  if (/^\d{2}:\d{2}$/.test(b.time)) {
    const at = new URLSearchParams(aSearch).get('at')
    const day = at && /^\d{4}-\d{2}-\d{2}/.test(at) ? at.slice(0, 10) : isoDay(today)
    patch.at = `${day}T${b.time}`
  }
  return patchSearch(aSearch, patch)
}

const isoDay = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`

/** Endereço de um lado: a URL do Lab sem o painel, com a query do Debug da Cena desse lado. */
export function frameSrc(labSearch: string, sky: string): string {
  const params = new URLSearchParams(labSearch)
  params.delete('cmp')
  params.set('embed', '1')
  if (sky) params.set('sky', sky)
  else params.delete('sky')
  return `lab.html?${params}`
}
