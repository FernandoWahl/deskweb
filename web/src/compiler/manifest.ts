// Bloco <widget> de um arquivo .widget.vue: a configuração do widget em JSON.
// Aqui ele é validado e normalizado (opções viram uma lista, na ordem do arquivo) para o app.

export type OptionType = 'text' | 'number' | 'toggle' | 'choice' | 'date' | 'color'
/** Serviços com conta em Ajustes › Contas. */
export type AccountService = 'github' | 'gitlab' | 'kanbanize' | 'ntfy' | 'opengym' | 'opennutrition'
export const ACCOUNT_SERVICES: AccountService[] = ['github', 'gitlab', 'kanbanize', 'ntfy', 'opengym', 'opennutrition']
export type OptionValue = string | number | boolean

export interface Choice {
  value: string
  label: string
}

export interface WidgetOption {
  key: string
  type: OptionType
  label: string
  default: OptionValue
  /** Só em `choice` */
  choices?: Choice[]
  /** Só em `number` */
  min?: number
  max?: number
  step?: number
  /** Só em `text` */
  placeholder?: string
  /** Só em `text`: campo mascarado (chave, token), com o olho para conferir. */
  secret?: boolean
  /** Só em `text`: várias linhas (o valor guarda as quebras com \n). */
  multiline?: boolean
  /** Só em `text`: "time" mostra um seletor de hora e guarda "HH:MM". */
  format?: 'time'
  /** Só em `number`: unidade mostrada ao lado do campo ("min", "%"). */
  unit?: string
  /** Seção em que o campo aparece em Opções… (na ordem em que aparece pela primeira vez). */
  group?: string
  /** Explicação curta embaixo do campo. */
  help?: string
  /** Campo de texto obrigatório: Salvar fica desligado enquanto estiver vazio. */
  required?: boolean
  /** Só em `text`: escolhe uma conta deste serviço em Ajustes › Contas; o valor é o id da conta, e o widget
   * chama o serviço com `deskweb.fetch(id, caminho)`. Versões antigas do app mostram um campo de texto. */
  account?: AccountService
}

export interface Size {
  w: number
  h: number
}

export interface WidgetManifest {
  name: string
  description: string
  /** SF Symbol mostrado nos Ajustes */
  icon: string
  size: { default: Size; min: Size; max: Size }
  options: WidgetOption[]
  /** Declara que o widget usa a internet (o app avisa ao importar). */
  network: boolean
  /** Quem fez o widget. */
  author?: string
  /** Usuário do GitHub de quem fez ("FernandoWahl"); o app mostra o link do perfil. */
  github?: string
  /** O que abre ao clicar no widget (fora de um link dele): um link (`https:`, `x-apple.systempreferences:`...)
   *  ou um app pelo id (`app:com.apple.ActivityMonitor`). */
  open?: string
  /** Só funciona neste sistema; sem valor, funciona nos dois. */
  platform?: Platform
}

/** Sistemas em que o DeskWeb roda. */
export type Platform = 'mac' | 'windows'
const PLATFORMS: unknown[] = ['mac', 'windows', 'all']

const OPEN_SCHEMES = ['http', 'https', 'mailto', 'tel', 'x-apple.systempreferences', 'ical', 'x-apple-reminderkit', 'message']
const BUNDLE_ID = /^[A-Za-z0-9._-]{3,200}$/

/** `app:<id>` ou link com um esquema que o app abre (ExternalLink.swift). */
export function validOpen(value: string): boolean {
  if (value.startsWith('app:')) return BUNDLE_ID.test(value.slice(4)) && value.slice(4).includes('.')
  const scheme = /^([a-z][a-z0-9.+-]*):/i.exec(value)?.[1]?.toLowerCase()
  return !!scheme && OPEN_SCHEMES.includes(scheme) && value.length <= 4096
}

export const MAX_CELLS = 12
const TYPES: OptionType[] = ['text', 'number', 'toggle', 'choice', 'date', 'color']
const KEY = /^[A-Za-z_][A-Za-z0-9_]*$/
const COLOR = /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/
const DATE = /^\d{4}-\d{2}-\d{2}$/
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/

export class ManifestError extends Error {}

type Json = Record<string, unknown>

function isObject(value: unknown): value is Json {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function fail(message: string): never {
  throw new ManifestError(message)
}

function text(value: unknown, field: string, fallback?: string): string {
  if (value === undefined && fallback !== undefined) return fallback
  if (typeof value !== 'string') fail(`"${field}" precisa ser um texto`)
  return value.trim()
}

function size(value: unknown, field: string, fallback: Size): Size {
  if (value === undefined) return fallback
  const pair = Array.isArray(value) ? value : isObject(value) ? [value.w, value.h] : null
  if (!pair || pair.length !== 2 || !pair.every((n) => Number.isInteger(n) && (n as number) >= 1 && (n as number) <= MAX_CELLS)) {
    fail(`"${field}" precisa ser [colunas, linhas], inteiros de 1 a ${MAX_CELLS}`)
  }
  return { w: pair[0] as number, h: pair[1] as number }
}

function clamp(value: Size, min: Size, max: Size): Size {
  return { w: Math.min(max.w, Math.max(min.w, value.w)), h: Math.min(max.h, Math.max(min.h, value.h)) }
}

function choices(value: unknown, key: string): Choice[] {
  if (!Array.isArray(value) || value.length === 0) fail(`a opção "${key}" (choice) precisa de "choices" com ao menos um item`)
  return value.map((item) => {
    if (typeof item === 'string') return { value: item, label: item }
    if (isObject(item) && typeof item.value === 'string') {
      return { value: item.value, label: typeof item.label === 'string' ? item.label : item.value }
    }
    return fail(`os itens de "choices" da opção "${key}" precisam ser textos ou {"value", "label"}`)
  })
}

function optionDefault(type: OptionType, raw: unknown, key: string, option: Partial<WidgetOption>): OptionValue {
  const wrong = (expected: string) => fail(`o "default" da opção "${key}" precisa ser ${expected}`)
  switch (type) {
    case 'text':
      if (raw === undefined) return ''
      return typeof raw === 'string' ? raw : wrong('um texto')
    case 'number':
      if (raw === undefined) return option.min ?? 0
      return typeof raw === 'number' && Number.isFinite(raw) ? raw : wrong('um número')
    case 'toggle':
      if (raw === undefined) return false
      return typeof raw === 'boolean' ? raw : wrong('true ou false')
    case 'choice': {
      const values = option.choices!.map((c) => c.value)
      if (raw === undefined) return values[0]!
      return typeof raw === 'string' && values.includes(raw) ? raw : wrong(`um dos "choices" (${values.join(', ')})`)
    }
    case 'date':
      if (raw === undefined) return ''
      return typeof raw === 'string' && (raw === '' || DATE.test(raw)) ? raw : wrong('uma data AAAA-MM-DD')
    case 'color':
      if (raw === undefined) return '#ffffff'
      return typeof raw === 'string' && COLOR.test(raw) ? raw : wrong('uma cor #rrggbb')
  }
}

const GITHUB_USER = /^[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38}$/

/** Usuário do GitHub; aceita "@nome" e "https://github.com/nome". Vazio: sem link. */
function githubUser(value: string): string | undefined {
  const user = value.replace(/^(https?:\/\/)?github\.com\//i, '').replace(/^@/, '').replace(/\/$/, '')
  if (!user) return undefined
  if (!GITHUB_USER.test(user)) fail('"github" precisa ser um usuário do GitHub, por exemplo "FernandoWahl"')
  return user
}

/** true/false opcional: só true fica no JSON. */
function flag(value: unknown, field: string): true | undefined {
  if (value === undefined || value === false) return undefined
  if (value !== true) fail(`"${field}" precisa ser true ou false`)
  return true
}

function numberField(value: unknown, field: string): number | undefined {
  if (value === undefined) return undefined
  if (typeof value !== 'number' || !Number.isFinite(value)) fail(`"${field}" precisa ser um número`)
  return value
}

function option(key: string, raw: unknown): WidgetOption {
  if (!KEY.test(key)) fail(`o nome da opção "${key}" só pode ter letras, números e _ (sem começar por número)`)
  if (!isObject(raw)) fail(`a opção "${key}" precisa ser um objeto com "type"`)
  const type = raw.type as OptionType
  if (!TYPES.includes(type)) fail(`a opção "${key}" tem "type" inválido; use ${TYPES.join(', ')}`)
  const result: WidgetOption = { key, type, label: text(raw.label, `${key}.label`, key), default: '' }
  if (type === 'choice') result.choices = choices(raw.choices, key)
  if (type === 'number') {
    result.min = numberField(raw.min, `${key}.min`)
    result.max = numberField(raw.max, `${key}.max`)
    result.step = numberField(raw.step, `${key}.step`)
    if (result.min !== undefined && result.max !== undefined && result.min > result.max) fail(`na opção "${key}", "min" é maior que "max"`)
  }
  if (type === 'text' && raw.placeholder !== undefined) result.placeholder = text(raw.placeholder, `${key}.placeholder`)
  if (type === 'text') {
    result.secret = flag(raw.secret, `${key}.secret`)
    result.multiline = flag(raw.multiline, `${key}.multiline`)
    result.required = flag(raw.required, `${key}.required`)
    if (raw.format !== undefined) {
      if (raw.format !== 'time') fail(`"${key}.format" só aceita "time"`)
      result.format = 'time'
    }
    if (result.secret && result.multiline) fail(`a opção "${key}" não pode ser "secret" e "multiline" ao mesmo tempo`)
    if (raw.account !== undefined) {
      if (!ACCOUNT_SERVICES.includes(raw.account as AccountService)) fail(`"${key}.account" precisa ser ${ACCOUNT_SERVICES.join(', ')}`)
      if (result.secret || result.multiline || result.format) fail(`a opção "${key}" com "account" não pode ser "secret", "multiline" nem ter "format"`)
      result.account = raw.account as AccountService
    }
  }
  if (type === 'number' && raw.unit !== undefined) result.unit = text(raw.unit, `${key}.unit`) || undefined
  if (raw.group !== undefined) result.group = text(raw.group, `${key}.group`) || undefined
  if (raw.help !== undefined) result.help = text(raw.help, `${key}.help`) || undefined
  result.default = optionDefault(type, raw.default, key, result)
  if (result.format === 'time' && result.default !== '' && !TIME.test(result.default as string)) {
    fail(`o "default" da opção "${key}" precisa ser uma hora HH:MM`)
  }
  if (type === 'number') {
    const n = result.default as number
    if ((result.min !== undefined && n < result.min) || (result.max !== undefined && n > result.max)) {
      fail(`o "default" da opção "${key}" está fora de min/max`)
    }
  }
  // Tira os campos vazios para o JSON ficar limpo.
  return Object.fromEntries(Object.entries(result).filter(([, v]) => v !== undefined)) as unknown as WidgetOption
}

/** Valida o JSON do bloco <widget>. Lança ManifestError com uma mensagem para quem escreveu o arquivo. */
export function parseManifest(source: string): WidgetManifest {
  let raw: unknown
  try {
    raw = JSON.parse(source)
  } catch (error) {
    fail(`o bloco <widget> não é um JSON válido (${error instanceof Error ? error.message : String(error)})`)
  }
  if (!isObject(raw)) fail('o bloco <widget> precisa ser um objeto JSON { ... }')

  const name = text(raw.name, 'name')
  if (!name) fail('"name" é obrigatório')
  if (name.length > 40) fail('"name" pode ter até 40 caracteres')

  const sizes = raw.size === undefined ? {} : raw.size
  if (!isObject(sizes)) fail('"size" precisa ser um objeto com "default", "min" e "max"')
  const min = size(sizes.min, 'size.min', { w: 1, h: 1 })
  const max = size(sizes.max, 'size.max', { w: MAX_CELLS, h: MAX_CELLS })
  if (min.w > max.w || min.h > max.h) fail('"size.min" é maior que "size.max"')
  const preferred = clamp(size(sizes.default, 'size.default', { w: 2, h: 2 }), min, max)

  const rawOptions = raw.options === undefined ? {} : raw.options
  if (!isObject(rawOptions)) fail('"options" precisa ser um objeto { "chave": { "type": ... } }')

  if (raw.network !== undefined && typeof raw.network !== 'boolean') fail('"network" precisa ser true ou false')

  const author = raw.author === undefined ? undefined : text(raw.author, 'author') || undefined
  if (author && author.length > 60) fail('"author" pode ter até 60 caracteres')
  const github = raw.github === undefined ? undefined : githubUser(text(raw.github, 'github'))
  const open = raw.open === undefined ? undefined : text(raw.open, 'open').trim() || undefined
  if (open && !validOpen(open)) fail('"open" precisa ser um link (https:, mailto:, x-apple.systempreferences:...) ou "app:<id do app>"')
  if (raw.platform !== undefined && !PLATFORMS.includes(raw.platform)) fail('"platform" precisa ser "mac", "windows" ou "all"')
  const platform = raw.platform === undefined || raw.platform === 'all' ? undefined : (raw.platform as Platform)
  return {
    name,
    description: text(raw.description, 'description', ''),
    icon: text(raw.icon, 'icon', 'square.dashed') || 'square.dashed',
    size: { default: preferred, min, max },
    options: Object.entries(rawOptions).map(([key, value]) => option(key, value)),
    network: raw.network === true,
    ...(author ? { author } : {}),
    ...(github ? { github } : {}),
    ...(open ? { open } : {}),
    ...(platform ? { platform } : {}),
  }
}

/** Valores iniciais das opções. */
export function defaultOptions(manifest: Pick<WidgetManifest, 'options'>): Record<string, OptionValue> {
  return Object.fromEntries(manifest.options.map((o) => [o.key, o.default]))
}
