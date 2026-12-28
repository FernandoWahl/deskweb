// O que os widgets registram no armazenamento da página (docs/WIDGETS.md). As janelas do app no Windows têm todas a mesma
// origem, então os Ajustes leem e trocam direto. No Mac, o mesmo está em WidgetRecords.swift.
export type Records = Record<string, string>

const PREFIX = 'deskweb.registros.'
const own = () => Object.entries(localStorage).filter(([key]) => key.startsWith(PREFIX))

export const readRecords = (): Records => Object.fromEntries(own())

/** Sem espaço no meio da troca: volta ao que era e avisa. */
export function replaceRecords(records: Records) {
  const swap = (entries: [string, string][]) => {
    own().forEach(([key]) => localStorage.removeItem(key))
    entries.forEach(([key, value]) => localStorage.setItem(key, value))
  }
  const before = own()
  try {
    swap(Object.entries(records))
  } catch (error) {
    swap(before)
    throw error
  }
}
