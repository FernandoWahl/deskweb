import type { Component } from 'vue'
import type { WallpaperPageDefinition } from '../deskweb/types'
import { t } from '../i18n/messages'
import { instantiateWallpaper, type WallpaperDefinition } from './runtime'

/**
 * Transforma o papel de parede que vem do app em componente, reaproveitando o último enquanto id, código e CSS
 * forem os mesmos. O app manda o contexto inteiro de novo a cada `deskweb:change` (clima, agentes, Mesa,
 * agenda...): sem isso, cada aviso criava um componente novo e o host remontava a cena do zero (nuvens
 * voltando ao começo, bichos e eventos recomeçando). As opções seguem pelas props, sem remontar.
 */
export function createWallpaperResolver(instantiate: (code: string) => Component = instantiateWallpaper) {
  let lastKey: string | null = null
  let last: WallpaperDefinition | null = null

  return (def: WallpaperPageDefinition | null | undefined): WallpaperDefinition | null => {
    if (!def) {
      lastKey = null
      last = null
      return null
    }
    const key = JSON.stringify([def.id, def.name, def.code ?? null, def.css ?? '', def.error ?? null])
    if (key === lastKey && last) return last
    lastKey = key
    last = build(def, instantiate)
    return last
  }
}

function build(def: WallpaperPageDefinition, instantiate: (code: string) => Component): WallpaperDefinition {
  if (def.error || !def.code) {
    return { id: def.id, title: def.name, component: null, css: def.css ?? '', error: def.error ?? t('sem componente') }
  }
  try {
    return { id: def.id, title: def.name, component: instantiate(def.code), css: def.css ?? '' }
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error)
    return { id: def.id, title: def.name, component: null, css: def.css ?? '', error: message }
  }
}
