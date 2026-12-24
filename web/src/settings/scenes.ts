// Papéis de parede do app, da galeria e da pessoa numa lista só (Catalog.swift). A leitura é desktop/src/scenes.rs.
import type { WallpaperManifest } from '../compiler/wallpaper-manifest'
import { t } from '../i18n/messages'
import type { GalleryEntry } from './gallery'

export type SceneEntry = Omit<GalleryEntry, 'size'> & { interactive: boolean; capabilities: string[]; lockScreen: boolean }

export interface Scene {
  id: string
  /** Vem com o app: funciona sem baixar. */
  bundled?: boolean
  /** Id para pôr em uso; falta no que não foi baixado e no que não compilou. */
  use?: string
  manifest?: WallpaperManifest
  /** Arquivo na pasta da pessoa. */
  file?: string
  error?: string
  entry?: SceneEntry
}

export interface ScenesView {
  items: Scene[]
  loading: boolean
  fetched: number | null
  error: string | null
  automatic: boolean
}

export const CATEGORIES: Record<string, string> = { sky: 'Céu ao vivo', clock: 'Relógios', system: 'Painéis', ambient: 'Ambiente' }

export const FILTERS = [
  { id: 'all', title: 'Todos', keeps: () => true },
  { id: 'installed', title: 'Instalados', keeps: (s: Scene) => isInstalled(s) },
  { id: 'available', title: 'Disponíveis', keeps: (s: Scene) => !isInstalled(s) },
  { id: 'mine', title: 'Seus', keeps: (s: Scene) => isMine(s) },
  { id: 'updates', title: 'Com atualização', keeps: (s: Scene) => hasUpdate(s) },
] as const
export type FilterId = (typeof FILTERS)[number]['id']

export const isInstalled = (s: Scene) => !!s.use || !!s.file
export const isMine = (s: Scene) => !s.entry && !s.bundled
export const hasUpdate = (s: Scene) => !!s.entry?.status.update
/** Baixado da galeria: dá para tirar da pasta. */
export const isDownloaded = (s: Scene) => !!s.file && !!s.entry?.local

/** O texto do que vem com o app já fala do Windows; o da galeria pode falar do Mac. */
const text = (s: Scene, key: 'name' | 'description') => (s.bundled && s.manifest ? t(s.manifest[key]) : s.entry?.[key] || t(s.manifest?.[key] ?? ''))
export const nameOf = (s: Scene) => text(s, 'name') || s.id
export const summaryOf = (s: Scene) => s.error || text(s, 'description') || s.file || ''
export const categoryOf = (s: Scene) => s.entry?.category ?? s.manifest?.category ?? ''
export const previewOf = (s: Scene) => (s.bundled ? `previews/${s.id}.png` : s.entry?.preview)

export function badgeOf(s: Scene, active: boolean): { text: string; kind: string } {
  if (s.error) return { text: 'Erro', kind: 'bad' }
  if (active) return { text: 'Em uso', kind: 'on' }
  if (hasUpdate(s)) return { text: 'Atualização', kind: 'warn' }
  if (isMine(s)) return { text: 'Seu', kind: 'mine' }
  return isInstalled(s) ? { text: 'Instalado', kind: '' } : { text: 'Não instalado', kind: '' }
}
