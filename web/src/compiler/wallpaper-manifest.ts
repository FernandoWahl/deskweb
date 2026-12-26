// Validação do bloco <wallpaper> (JSON) dentro de um arquivo .wallpaper.vue.
// Espelha manifest.ts dos widgets, adicionando capabilities, interactive e os novos tipos de options
// (range, multiselect, city, color) + group e when para gerar os Ajustes dinamicamente.
import { ManifestError } from './manifest'

export const WALLPAPER_CATEGORIES = ['sky', 'clock', 'system', 'ambient'] as const
export type WallpaperCategory = (typeof WALLPAPER_CATEGORIES)[number]

export const WALLPAPER_CAPABILITIES = ['location', 'weather', 'system', 'agents', 'network', 'media'] as const
export type WallpaperCapability = (typeof WALLPAPER_CAPABILITIES)[number]

export interface WallpaperOptionChoice {
  value: string
  label: string
}

export interface WallpaperOptionBase {
  label: string
  help?: string
  group?: string
  /** Exibe a opção nos Ajustes apenas quando todas as chaves abaixo baterem com os valores atuais. */
  when?: Record<string, string | number | boolean>
}

export type WallpaperOptionDef =
  | (WallpaperOptionBase & { type: 'toggle'; default: boolean })
  | (WallpaperOptionBase & { type: 'text'; default: string; placeholder?: string })
  | (WallpaperOptionBase & { type: 'number'; default: number; min?: number; max?: number; step?: number })
  | (WallpaperOptionBase & { type: 'range'; default: number; min: number; max: number; step?: number; unit?: string })
  | (WallpaperOptionBase & { type: 'select'; default: string; choices: WallpaperOptionChoice[] })
  | (WallpaperOptionBase & { type: 'multiselect'; default: string[]; choices: WallpaperOptionChoice[] })
  | (WallpaperOptionBase & { type: 'city'; default?: { city: string; lat: number; lon: number } })
  | (WallpaperOptionBase & { type: 'color'; default: string })
  /** Fotos, vídeos e pastas do computador. Nos Ajustes, caminhos; a página recebe endereços que ela pode abrir. */
  | (WallpaperOptionBase & { type: 'media'; default: string[] })

export interface WallpaperManifest {
  name: string
  description: string
  category: WallpaperCategory
  version: string
  icon: string
  author?: string
  github?: string
  network: boolean
  interactive: boolean
  capabilities: WallpaperCapability[]
  options: Record<string, WallpaperOptionDef>
  defaults: Record<string, unknown>
  /** Serve para a tela de bloqueio (foto parada); `options` troca opções nela (ex.: sem relógio). */
  lockScreen?: WallpaperLockScreen
}

export interface WallpaperLockScreen {
  options: Record<string, string | number | boolean>
}

function parseLockScreen(raw: unknown, options: Record<string, WallpaperOptionDef>): WallpaperLockScreen | undefined {
  if (raw === undefined || raw === false) return undefined
  if (raw === true) return { options: {} }
  if (!isRecord(raw)) throw new ManifestError('"lockScreen" precisa ser um objeto')
  const out: Record<string, string | number | boolean> = {}
  if (raw.options !== undefined) {
    if (!isRecord(raw.options)) throw new ManifestError('"lockScreen.options" precisa ser um objeto')
    for (const [k, v] of Object.entries(raw.options)) {
      if (!options[k]) throw new ManifestError(`lockScreen.options.${k}: opção não declarada em "options"`)
      if (typeof v !== 'string' && typeof v !== 'number' && typeof v !== 'boolean') {
        throw new ManifestError(`lockScreen.options.${k} precisa ser texto, número ou booleano`)
      }
      out[k] = v
    }
  }
  return { options: out }
}

const OPTION_KEY = /^[a-zA-Z0-9_-]{1,40}$/
const HEX_COLOR = /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/

function isRecord(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v)
}

function parseChoices(raw: unknown, key: string): WallpaperOptionChoice[] {
  if (!Array.isArray(raw) || raw.length === 0) {
    throw new ManifestError(`opção "${key}": choices precisa ser uma lista com pelo menos um item`)
  }
  return raw.map((item, i) => {
    if (typeof item === 'string') return { value: item, label: item }
    if (isRecord(item) && typeof item.value === 'string' && typeof item.label === 'string') {
      return { value: item.value, label: item.label }
    }
    throw new ManifestError(`opção "${key}": item ${i + 1} de choices inválido`)
  })
}

function parseWhen(raw: unknown, key: string): Record<string, string | number | boolean> | undefined {
  if (raw === undefined) return undefined
  if (!isRecord(raw)) throw new ManifestError(`opção "${key}": when precisa ser um objeto`)
  const out: Record<string, string | number | boolean> = {}
  for (const [k, v] of Object.entries(raw)) {
    if (typeof v !== 'string' && typeof v !== 'number' && typeof v !== 'boolean') {
      throw new ManifestError(`opção "${key}": when.${k} precisa ser texto, número ou booleano`)
    }
    out[k] = v
  }
  return out
}

function parseOption(key: string, raw: unknown): { def: WallpaperOptionDef; fallback: unknown } {
  if (!OPTION_KEY.test(key)) throw new ManifestError(`nome de opção inválido: "${key}"`)
  if (!isRecord(raw)) throw new ManifestError(`opção "${key}" precisa ser um objeto`)
  if (typeof raw.label !== 'string' || !raw.label.trim()) {
    throw new ManifestError(`opção "${key}" precisa de um label`)
  }
  const base: WallpaperOptionBase = {
    label: raw.label.trim(),
    ...(typeof raw.help === 'string' && raw.help.trim() ? { help: raw.help.trim() } : {}),
    ...(typeof raw.group === 'string' && raw.group.trim() ? { group: raw.group.trim() } : {}),
    ...(parseWhen(raw.when, key) ? { when: parseWhen(raw.when, key) } : {}),
  }

  switch (raw.type) {
    case 'toggle': {
      const def = typeof raw.default === 'boolean' ? raw.default : false
      return { def: { ...base, type: 'toggle', default: def }, fallback: def }
    }
    case 'text': {
      const def = typeof raw.default === 'string' ? raw.default : ''
      const placeholder = typeof raw.placeholder === 'string' ? raw.placeholder : undefined
      return { def: { ...base, type: 'text', default: def, ...(placeholder ? { placeholder } : {}) }, fallback: def }
    }
    case 'number': {
      const def = typeof raw.default === 'number' && Number.isFinite(raw.default) ? raw.default : 0
      const min = typeof raw.min === 'number' && Number.isFinite(raw.min) ? raw.min : undefined
      const max = typeof raw.max === 'number' && Number.isFinite(raw.max) ? raw.max : undefined
      const step = typeof raw.step === 'number' && Number.isFinite(raw.step) && raw.step > 0 ? raw.step : undefined
      return {
        def: { ...base, type: 'number', default: def, ...(min !== undefined ? { min } : {}), ...(max !== undefined ? { max } : {}), ...(step !== undefined ? { step } : {}) },
        fallback: def,
      }
    }
    case 'range': {
      if (typeof raw.min !== 'number' || typeof raw.max !== 'number' || raw.max <= raw.min) {
        throw new ManifestError(`opção "${key}": range precisa de min e max (max > min)`)
      }
      const def = typeof raw.default === 'number' && Number.isFinite(raw.default) ? Math.min(raw.max, Math.max(raw.min, raw.default)) : raw.min
      const step = typeof raw.step === 'number' && Number.isFinite(raw.step) && raw.step > 0 ? raw.step : undefined
      const unit = typeof raw.unit === 'string' && raw.unit.trim() ? raw.unit.trim() : undefined
      return {
        def: { ...base, type: 'range', default: def, min: raw.min, max: raw.max, ...(step !== undefined ? { step } : {}), ...(unit ? { unit } : {}) },
        fallback: def,
      }
    }
    case 'select': {
      const choices = parseChoices(raw.choices, key)
      const def = typeof raw.default === 'string' && choices.some((c) => c.value === raw.default) ? raw.default : choices[0]!.value
      return { def: { ...base, type: 'select', default: def, choices }, fallback: def }
    }
    // Sem padrão: um caminho do computador de quem fez não serve para mais ninguém.
    case 'media':
      return { def: { ...base, type: 'media', default: [] }, fallback: [] }
    case 'multiselect': {
      const choices = parseChoices(raw.choices, key)
      const valid = new Set(choices.map((c) => c.value))
      const def = Array.isArray(raw.default)
        ? raw.default.filter((v): v is string => typeof v === 'string' && valid.has(v))
        : choices.map((c) => c.value)
      return { def: { ...base, type: 'multiselect', default: def, choices }, fallback: def }
    }
    case 'city': {
      let def: { city: string; lat: number; lon: number } | undefined
      if (isRecord(raw.default) && typeof raw.default.city === 'string' && typeof raw.default.lat === 'number' && typeof raw.default.lon === 'number') {
        def = { city: raw.default.city, lat: raw.default.lat, lon: raw.default.lon }
      }
      return { def: { ...base, type: 'city', ...(def ? { default: def } : {}) }, fallback: def ?? null }
    }
    case 'color': {
      const def = typeof raw.default === 'string' && HEX_COLOR.test(raw.default) ? raw.default : '#ffffff'
      return { def: { ...base, type: 'color', default: def }, fallback: def }
    }
    default:
      throw new ManifestError(`opção "${key}": tipo "${String(raw.type)}" não reconhecido`)
  }
}

export function parseWallpaperManifest(rawText: string): WallpaperManifest {
  let data: unknown
  try {
    data = JSON.parse(rawText)
  } catch (error) {
    throw new ManifestError(`JSON inválido no bloco <wallpaper>: ${(error as Error).message}`)
  }
  if (!isRecord(data)) throw new ManifestError('o bloco <wallpaper> precisa ser um objeto JSON')

  if (typeof data.name !== 'string' || !data.name.trim()) {
    throw new ManifestError('falta o campo "name" no bloco <wallpaper>')
  }
  const name = data.name.trim()
  if (name.length > 40) throw new ManifestError('"name" deve ter no máximo 40 caracteres')

  const description = typeof data.description === 'string' ? data.description.trim() : ''
  const category: WallpaperCategory =
    typeof data.category === 'string' && (WALLPAPER_CATEGORIES as readonly string[]).includes(data.category)
      ? (data.category as WallpaperCategory)
      : 'ambient'
  const version = typeof data.version === 'string' && data.version.trim() ? data.version.trim() : '1.0'
  const icon = typeof data.icon === 'string' && data.icon.trim() ? data.icon.trim() : 'photo'
  const author = typeof data.author === 'string' && data.author.trim() ? data.author.trim() : undefined
  const github = typeof data.github === 'string' && data.github.trim() ? data.github.trim() : undefined
  const network = data.network === true
  const interactive = data.interactive === true

  const capabilities: WallpaperCapability[] = []
  if (data.capabilities !== undefined) {
    if (!Array.isArray(data.capabilities)) throw new ManifestError('"capabilities" precisa ser uma lista')
    for (const cap of data.capabilities) {
      if (typeof cap !== 'string' || !(WALLPAPER_CAPABILITIES as readonly string[]).includes(cap)) {
        throw new ManifestError(`capability inválida: "${String(cap)}"`)
      }
      if (!capabilities.includes(cap as WallpaperCapability)) capabilities.push(cap as WallpaperCapability)
    }
  }

  const options: Record<string, WallpaperOptionDef> = {}
  const defaults: Record<string, unknown> = {}
  if (data.options !== undefined) {
    if (!isRecord(data.options)) throw new ManifestError('"options" precisa ser um objeto')
    for (const [k, v] of Object.entries(data.options)) {
      const parsed = parseOption(k, v)
      options[k] = parsed.def
      defaults[k] = parsed.fallback
    }
  }

  const lockScreen = parseLockScreen(data.lockScreen, options)

  return {
    name,
    description,
    category,
    version,
    icon,
    ...(author ? { author } : {}),
    ...(github ? { github } : {}),
    network,
    interactive,
    capabilities,
    options,
    defaults,
    ...(lockScreen ? { lockScreen } : {}),
  }
}
