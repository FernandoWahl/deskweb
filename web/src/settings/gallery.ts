// Galeria de widgets e os arquivos da pessoa numa lista só (Catalog.swift). A leitura é desktop/src/gallery.rs.
import type { WidgetManifest } from '../compiler/manifest'
import { currentFormat } from '../i18n/format'
import { t } from '../i18n/messages'
import type { LibraryWidget } from './widgets'

export interface GalleryEntry {
  id: string
  name: string
  description: string
  category: string
  /** Lugar no menu: "computer.network" (ver GROUPS). */
  group?: string | null
  version: string
  file: string
  size: number[]
  network: boolean
  changes: string | null
  author: string | null
  github: string | null
  preview: string | null
  status: { installed: boolean; update: boolean; edited: boolean; version: string | null }
  /** Arquivo instalado na pasta da pessoa. */
  local: string | null
  busy: boolean
}

export interface GalleryView {
  items: GalleryEntry[]
  library: LibraryWidget[]
  loading: boolean
  bulk: { total: number; done: number; cancelled: boolean } | null
  import: ImportPreview | null
  fetched: number | null
  error: string | null
  folder: string
}

export interface ImportPreview {
  file: string
  /** Nome com que vai ser gravado. */
  target: string
  renamed: boolean
  sameName: boolean
  widget: { manifest?: WidgetManifest; error?: string }
}

export interface BulkResult {
  total: number
  installed: number
  failed: string[]
  stopped: string | null
}

export interface WidgetTemplate {
  id: string
  manifest: WidgetManifest
}

/** O que está na galeria, o arquivo local, ou os dois. Sem `entry`, é da pessoa. */
export interface CatalogItem {
  id: string
  entry?: GalleryEntry
  local?: LibraryWidget
}

/** Categorias e subcategorias (com ponto), na ordem do menu. As mesmas de `GalleryGroup`, em Gallery.swift. */
export const GROUPS: Record<string, string> = {
  computer: 'Computador',
  'computer.performance': 'Desempenho',
  'computer.network': 'Disco e rede',
  'computer.system': 'Sistema',
  'computer.deskweb': 'DeskWeb',
  development: 'Desenvolvimento',
  'development.github': 'GitHub',
  'development.gitlab': 'GitLab',
  'development.kanban': 'Kanban',
  'development.agents': 'Agentes de IA',
  time: 'Tempo e datas',
  'time.clocks': 'Relógios',
  'time.calendar': 'Calendário',
  weather: 'Clima e céu',
  'weather.forecast': 'Clima',
  'weather.sky': 'Sol e lua',
  productivity: 'Produtividade',
  health: 'Saúde',
  music: 'Música',
  information: 'Informação',
}

export const inGroup = (entry: GalleryEntry | undefined, id: string) => entry?.group === id || !!entry?.group?.startsWith(`${id}.`)
/** "Computador › Sistema". Subcategoria que esta versão não conhece fica só com a categoria. */
export const groupTitle = (entry: GalleryEntry) =>
  Object.keys(GROUPS).filter((id) => inGroup(entry, id)).map((id) => t(GROUPS[id]!)).join(' › ')

export const FILTERS = [
  { id: 'all', title: 'Todos', keeps: () => true },
  { id: 'installed', title: 'Instalados', keeps: (i: CatalogItem) => isInstalled(i) },
  { id: 'available', title: 'Disponíveis', keeps: (i: CatalogItem) => !isInstalled(i) },
  { id: 'mine', title: 'Seus', keeps: (i: CatalogItem) => !i.entry },
  { id: 'updates', title: 'Com atualização', keeps: (i: CatalogItem) => hasUpdate(i) },
] as const
export type FilterId = (typeof FILTERS)[number]['id']

/** Os da pessoa primeiro; depois a galeria, na ordem dela. */
export function catalog(view: GalleryView): CatalogItem[] {
  const fromGallery = new Set(view.items.map((entry) => entry.local))
  const mine = view.library.filter((widget) => !fromGallery.has(widget.file))
  return [
    ...mine.map((local) => ({ id: local.id, local })),
    ...view.items.map((entry) => ({ id: entry.id, entry, local: view.library.find((widget) => widget.file === entry.local) })),
  ]
}

export const isInstalled = (item: CatalogItem) => !!item.local || !!item.entry?.status.installed
export const hasUpdate = (item: CatalogItem) => !!item.entry?.status.update
export const nameOf = (item: CatalogItem) => item.entry?.name ?? t(item.local?.title ?? '')
export const usesNetwork = (item: CatalogItem) => item.entry?.network ?? item.local?.manifest?.network ?? false
export function summaryOf({ entry, local }: CatalogItem): string {
  return local?.error || entry?.description || t(local?.manifest?.description ?? '') || local?.file || ''
}

export function badgeOf(item: CatalogItem): { text: string; kind: string } {
  if (item.local?.error) return { text: 'Erro', kind: 'bad' }
  if (hasUpdate(item)) return { text: 'Atualização', kind: 'warn' }
  if (!item.entry) return { text: 'Seu', kind: 'mine' }
  return isInstalled(item) ? { text: 'Instalado', kind: 'on' } : { text: 'Não instalado', kind: '' }
}

export const listed = (names: string[]) => new Intl.ListFormat(currentFormat.value.locale, { type: 'conjunction' }).format(names)

/** "há 5 minutos" */
export function ago(time: number, now = Date.now()): string {
  const format = new Intl.RelativeTimeFormat(currentFormat.value.locale, { numeric: 'auto' })
  const minutes = Math.round((time - now) / 60_000)
  if (minutes > -60) return format.format(minutes, 'minute')
  if (minutes > -24 * 60) return format.format(Math.round(minutes / 60), 'hour')
  return format.format(Math.round(minutes / (24 * 60)), 'day')
}

/** Por que o "Baixar todos" acabou. */
export function bulkMessage({ total, installed, failed, stopped }: BulkResult): string {
  const counts = { installed, total }
  if (stopped) return t('O download parou com {installed} de {total} widgets: {reason}', { ...counts, reason: stopped })
  if (failed.length) return t('{installed} de {total} widgets baixados. Não foi possível baixar: {names}.', { ...counts, names: listed(failed) })
  if (installed < total) return t('Download cancelado: {installed} de {total} widgets baixados.', counts)
  return t('Todos os widgets da galeria estão neste computador. Ponha nas telas em Widgets.')
}
