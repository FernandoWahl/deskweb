// Widgets nas telas e na biblioteca (desktop/src/widgets.rs).
import { onBeforeUnmount, onMounted } from 'vue'
import type { AccountService, WidgetManifest, WidgetOption } from '../compiler/manifest'
import type { WidgetGrid } from '../deskweb/types'
import type { Screen } from './app'

export type Values = Record<string, unknown>

export interface LibraryWidget {
  /** `user:<arquivo>` */
  id: string
  file: string
  title: string
  /** Ausente quando o arquivo tem erro. */
  manifest?: WidgetManifest
  error?: string
  /** Imagem da galeria, quando veio dela. */
  preview?: string | null
  /** Em quantas telas, de todos os perfis. */
  screens: number
}

export interface PlacedWidget {
  id: string
  widget: string
  x: number
  y: number
  w: number
  h: number
  /** Só nos atalhos: o nome, o caminho e se ele sumiu. */
  title?: string
  shortcut?: string
  missing?: boolean
}

export interface ScreenLayer {
  rows?: number
  cellMin?: number
  cellMax?: number
  iconColumns: number
  /** Nulo é a altura toda. */
  iconRows: number | null
}

/** Por que os widgets do perfil não aparecem numa tela. */
export type Blocked = { why: 'profile'; name: string } | { why: 'url' } | { why: 'empty' }

export interface WidgetsView {
  /** A biblioteca já foi lida. */
  loaded: boolean
  library: LibraryWidget[]
  screens: { screen: Screen; layer: ScreenLayer; grid: WidgetGrid; items: PlacedWidget[]; blocked: Blocked | null }[]
  desktopIcons: boolean
  editing: boolean
  enabled: boolean
}

export interface AccountName {
  id: string
  name: string
  service: AccountService
}

export interface WidgetOptionsView {
  manifest: WidgetManifest
  chosen: Values
  defaults: Values
  accounts: AccountName[]
  size: { w: number; h: number }
}

export const ROWS = Array.from({ length: 10 }, (_, i) => i + 3)
export const ICON_COLUMNS = [1, 2, 3, 4]
export const CELL = { min: 60, max: 240, step: 4, defaults: [80, 112] as const }

/** Seções na ordem em que o grupo aparece; o que não tem grupo fica junto, sem título. */
export function sections(options: WidgetOption[]): { title?: string; options: WidgetOption[] }[] {
  const groups = new Map<string | undefined, WidgetOption[]>()
  for (const option of options) groups.set(option.group, [...(groups.get(option.group) ?? []), option])
  return [...groups].map(([title, list]) => ({ title, options: list }))
}

export function isMissing(option: WidgetOption, value: unknown): boolean {
  return option.required === true && (typeof value !== 'string' || value.trim() === '')
}

/** Até 4 escolhas curtas viram botões lado a lado. */
export function fitsSegmented(choices: { label: string }[]): boolean {
  return choices.length >= 2 && choices.length <= 4 && choices.reduce((sum, c) => sum + c.label.length, 0) <= 32
}

const plain = (text: string) => text.normalize('NFD').replace(/\p{Mn}/gu, '').toLowerCase()

/** Todas as palavras da busca aparecem no texto, sem ligar para acento e maiúscula. */
export function matches(query: string, text: string): boolean {
  const target = plain(text)
  return plain(query).split(/\s+/).every((word) => target.includes(word))
}

/** Chama ao abrir, quando a janela volta a ser usada e a cada 2 s: a mesa também muda os widgets. */
export function useRefresh(refresh: () => Promise<unknown>) {
  const run = () => void refresh()
  let timer: ReturnType<typeof setInterval> | undefined
  onMounted(() => {
    run()
    window.addEventListener('focus', run)
    timer = setInterval(() => !document.hidden && run(), 2000)
  })
  onBeforeUnmount(() => {
    window.removeEventListener('focus', run)
    clearInterval(timer)
  })
}
