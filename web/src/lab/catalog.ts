// Catálogo do Lab (só em `npm run dev`): lista os papéis de parede e os widgets da Galeria,
// compila cada arquivo no navegador com o mesmo compilador do app e normaliza as opções do manifesto.
import { compileWidget } from '../compiler/compile'
import type { WidgetManifest } from '../compiler/manifest'
import { compileWallpaper } from '../compiler/wallpaper-compile'
import type { WallpaperManifest } from '../compiler/wallpaper-manifest'

export type LabKind = 'wallpaper' | 'widget'

/** Item do índice da Galeria (wallpapers/index.json ou gallery/index.json). */
export interface IndexEntry {
  id: string
  name: string
  file: string
  category?: string
}

export interface LabEntry {
  kind: LabKind
  id: string
  name: string
  file: string
  category: string
  /** Arquivo na pasta que ainda não está no index.json (em desenvolvimento). */
  unlisted: boolean
  load: () => Promise<string>
}

export type LabOptionType =
  | 'toggle' | 'text' | 'number' | 'range' | 'select' | 'multiselect' | 'city' | 'color' | 'date'

export interface LabOption {
  key: string
  type: LabOptionType
  label: string
  default: unknown
  group: string
  choices?: { value: string; label: string }[]
  min?: number
  max?: number
  step?: number
  unit?: string
  multiline?: boolean
  when?: Record<string, string | number | boolean>
}

export type LabCompiled =
  | { ok: true; kind: 'wallpaper'; manifest: WallpaperManifest; code: string; css: string; options: LabOption[] }
  | { ok: true; kind: 'widget'; manifest: WidgetManifest; code: string; css: string; options: LabOption[] }
  | { ok: false; kind: LabKind; message: string; line?: number }

const SUFFIX: Record<LabKind, RegExp> = {
  wallpaper: /\.wallpaper\.vue$/,
  widget: /\.widget\.vue$/,
}

function fileName(path: string): string {
  return path.slice(path.lastIndexOf('/') + 1)
}

/**
 * Junta o índice com os arquivos encontrados na pasta: primeiro os do índice (na ordem dele),
 * depois os arquivos que ainda não estão no índice. Item do índice sem arquivo fica de fora.
 */
export function listEntries(
  kind: LabKind,
  index: IndexEntry[],
  loaders: Record<string, () => Promise<string>>,
): LabEntry[] {
  const byFile = new Map(Object.entries(loaders).map(([path, load]) => [fileName(path), load]))
  const listed = new Set<string>()
  const entries: LabEntry[] = []
  for (const item of index) {
    const load = byFile.get(item.file)
    if (!load) continue
    listed.add(item.file)
    entries.push({ kind, id: item.id, name: item.name, file: item.file, category: item.category ?? '', unlisted: false, load })
  }
  for (const [file, load] of [...byFile].sort(([a], [b]) => a.localeCompare(b))) {
    if (listed.has(file) || !SUFFIX[kind].test(file)) continue
    const id = file.replace(SUFFIX[kind], '')
    entries.push({ kind, id, name: id, file, category: '', unlisted: true, load })
  }
  return entries
}

const SAMPLE_MEDIA = ['ceu-lago', 'ceu-mar', 'ceu-cidade'].map((id) => ({
  value: `https://raw.githubusercontent.com/FernandoWahl/deskweb/main/wallpapers/previews/${id}.png`,
  label: id,
}))

function wallpaperOptions(manifest: WallpaperManifest): LabOption[] {
  return Object.entries(manifest.options).map(([key, def]): LabOption => {
    const base = { key, label: def.label, group: def.group ?? 'Opções', when: def.when }
    switch (def.type) {
      case 'range':
        return { ...base, type: 'range', default: def.default, min: def.min, max: def.max, step: def.step, unit: def.unit }
      case 'number':
        return { ...base, type: 'number', default: def.default, min: def.min, max: def.max, step: def.step }
      case 'select':
      case 'multiselect':
        return { ...base, type: def.type, default: def.default, choices: def.choices }
      case 'city':
        return { ...base, type: 'city', default: def.default ?? null }
      // O Lab não lê arquivos do computador: as prévias da Galeria fazem o papel das fotos.
      case 'media':
        return { ...base, type: 'multiselect', default: def.default, choices: SAMPLE_MEDIA }
      default:
        return { ...base, type: def.type, default: def.default }
    }
  })
}

function widgetOptions(manifest: WidgetManifest): LabOption[] {
  return manifest.options.map((opt): LabOption => ({
    key: opt.key,
    type: opt.type === 'choice' ? 'select' : opt.type,
    label: opt.label,
    default: opt.default,
    group: opt.group ?? 'Opções',
    choices: opt.choices,
    min: opt.min,
    max: opt.max,
    step: opt.step,
    unit: opt.unit,
    multiline: opt.multiline,
  }))
}

/** Compila o fonte com o compilador do app e devolve as opções já normalizadas para o painel. */
export function compileEntry(kind: LabKind, source: string, file: string): LabCompiled {
  if (kind === 'wallpaper') {
    const result = compileWallpaper(source, file)
    if (!result.ok) return { ok: false, kind, message: result.message, line: result.line }
    return { ok: true, kind, manifest: result.manifest, code: result.code, css: result.css, options: wallpaperOptions(result.manifest) }
  }
  const result = compileWidget(source, file)
  if (!result.ok) return { ok: false, kind, message: result.message, line: result.line }
  return { ok: true, kind, manifest: result.manifest, code: result.code, css: result.css, options: widgetOptions(result.manifest) }
}

/** Valores iniciais: os padrões do manifesto, com os já escolhidos por cima (só chaves que ainda existem). */
export function initialValues(options: LabOption[], saved?: Record<string, unknown> | null): Record<string, unknown> {
  const values: Record<string, unknown> = {}
  for (const opt of options) {
    values[opt.key] = saved && opt.key in saved ? saved[opt.key] : opt.default
  }
  return values
}

/** A opção aparece só quando todas as condições de `when` batem com os valores atuais. */
export function isVisible(option: LabOption, values: Record<string, unknown>): boolean {
  if (!option.when) return true
  return Object.entries(option.when).every(([key, expected]) => values[key] === expected)
}

/** Agrupa as opções por `group`, na ordem em que cada grupo aparece pela primeira vez. */
export function groupOptions(options: LabOption[]): { group: string; options: LabOption[] }[] {
  const groups = new Map<string, LabOption[]>()
  for (const opt of options) {
    const list = groups.get(opt.group) ?? []
    list.push(opt)
    groups.set(opt.group, list)
  }
  return [...groups].map(([group, list]) => ({ group, options: list }))
}
