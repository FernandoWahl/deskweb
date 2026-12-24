import type { WallpaperOptionDef } from '../compiler/wallpaper-manifest'
import type { OptionValues } from './app'

export interface Field {
  key: string
  def: WallpaperOptionDef
}

/** Opções visíveis (respeitando `when`), agrupadas na ordem em que cada grupo aparece no manifesto. */
export function groupsOf(options: Record<string, WallpaperOptionDef>, values: OptionValues): { name: string; fields: Field[] }[] {
  const groups = new Map<string, Field[]>()
  for (const [key, def] of Object.entries(options)) {
    if (!Object.entries(def.when ?? {}).every(([other, expected]) => values[other] === expected)) continue
    const name = def.group ?? ''
    groups.set(name, [...(groups.get(name) ?? []), { key, def }])
  }
  return [...groups].map(([name, fields]) => ({ name, fields }))
}

/** Marca ou desmarca uma escolha, mantendo a ordem do manifesto. */
export function toggled(all: { value: string }[], chosen: string[], value: string): string[] {
  return all.map((c) => c.value).filter((v) => (v === value ? !chosen.includes(v) : chosen.includes(v)))
}
