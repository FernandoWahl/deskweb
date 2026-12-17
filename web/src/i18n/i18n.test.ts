import { afterEach, describe, expect, it } from 'vitest'
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { createFormatter, currentFormat, DEFAULT_FORMAT, formatFromSearch, setFormat } from './format'
import { LANGUAGES, TABLES, t } from './messages'

const at = new Date(2026, 11, 11, 14, 5, 9) // sexta-feira, 11 de dezembro de 2026, 14:05:09

afterEach(() => setFormat(DEFAULT_FORMAT))

describe('formatter', () => {
  it('formata em pt-BR, 24 h e °C por padrão', () => {
    const f = createFormatter(DEFAULT_FORMAT)
    expect(f.time(at)).toBe('14:05')
    expect(f.time(at, { seconds: true })).toBe('14:05:09')
    expect(f.date(at)).toBe('sexta-feira, 11 de dezembro')
    expect(f.temperature(23)).toBe('23°')
    expect(f.temperature(23, { unit: true })).toBe('23 °C')
    expect(f.wind(40)).toBe('40 km/h')
    expect(f.number(1.5, { maximumFractionDigits: 1 })).toBe('1,5')
  })

  it('segue idioma, 12 h e °F', () => {
    const f = createFormatter({ ...DEFAULT_FORMAT, locale: 'en-US', language: 'en', hourCycle: 'h12', temperatureUnit: 'fahrenheit', windUnit: 'mph' })
    expect(f.time(at)).toMatch(/^2:05\sPM$/)
    expect(f.date(at)).toBe('Friday, December 11')
    expect(f.date(at, 'short')).toBe('Fri, Dec 11')
    expect(f.temperature(23)).toBe('73°')
    expect(f.temperature(-40, { unit: true })).toBe('-40 °F')
    expect(f.wind(40)).toBe('25 mph')
  })

  it('aplica o estilo de data escolhido', () => {
    const style = (dateStyle: string) => createFormatter({ ...DEFAULT_FORMAT, dateStyle }).date(at)
    expect(style('iso')).toBe('2026-12-11')
    expect(style('short')).toBe('11/12/2026')
    expect(style('long')).toBe('sexta-feira, 11 de dezembro de 2026')
    expect(createFormatter({ ...DEFAULT_FORMAT, dateStyle: 'short', locale: 'en-US' }).date(at)).toBe('12/11/26')
  })

  it('aguenta vazio e locale inválido', () => {
    const f = createFormatter({ ...DEFAULT_FORMAT, locale: 'xx_invalid!!' })
    expect(f.time(null)).toBe('—')
    expect(f.date('não é data')).toBe('—')
    expect(f.temperature(undefined)).toBe('—')
    expect(f.wind(Number.NaN)).toBe('—')
    expect(f.time(at)).toBe('14:05')
  })

  it('lê a URL', () => {
    expect(formatFromSearch('?deskweb_locale=en-GB&deskweb_hour=12&deskweb_temp=f&deskweb_date_style=iso&deskweb_week_start=2')).toEqual({
      locale: 'en-GB', language: 'en', hourCycle: 'h12', temperatureUnit: 'fahrenheit', windUnit: 'mph', dateStyle: 'iso', firstWeekday: 2,
    })
    expect(formatFromSearch('')).toEqual(DEFAULT_FORMAT)
    expect(formatFromSearch('?deskweb_week_start=9').firstWeekday).toBe(1)
    expect(formatFromSearch('?deskweb_locale=es-MX').language).toBe('es')
    expect(formatFromSearch('?deskweb_locale=de-DE').language).toBe('en')
  })

  it('setFormat completa campos que faltam e ignora vazio', () => {
    setFormat(undefined)
    expect(currentFormat.value).toEqual(DEFAULT_FORMAT)
    setFormat({ locale: 'en-US', language: 'en' } as never)
    expect(currentFormat.value.hourCycle).toBe('h23')
    expect(currentFormat.value.language).toBe('en')
  })
})

describe('t', () => {
  it('traduz e preenche', () => {
    expect(t('Lua')).toBe('Lua')
    expect(t('{name} em {days} dias', { name: 'Lua cheia', days: 3 })).toBe('Lua cheia em 3 dias')
    expect(t('{name} em {days} dias', { name: 'Full moon', days: 3 }, 'en')).toBe('Full moon in 3 days')
    expect(t('Texto sem tradução', undefined, 'en')).toBe('Texto sem tradução')
    expect(t('{name} em {days} dias', { name: 'Luna llena', days: 3 }, 'es')).toBe('Luna llena en 3 días')
    expect(t('Concluir', undefined, 'fr')).toBe('Concluir')
    setFormat({ ...DEFAULT_FORMAT, language: 'en' })
    expect(t('Concluir')).toBe('Done')
  })

  it('toda chave usada no código tem tradução, e as traduções mantêm os {campos}', () => {
    const root = join(__dirname, '..')
    const files: string[] = []
    const walk = (dir: string) => {
      for (const name of readdirSync(dir)) {
        const path = join(dir, name)
        if (statSync(path).isDirectory()) walk(path)
        else if (/\.(ts|vue)$/.test(name) && !name.includes('.test.')) files.push(path)
      }
    }
    walk(root)
    // Papéis de parede da galeria usam o mesmo t() (de 'deskweb/format').
    const gallery = join(root, '..', '..', 'wallpapers')
    for (const name of readdirSync(gallery)) if (name.endsWith('.wallpaper.vue')) files.push(join(gallery, name))
    const used = new Set<string>()
    for (const file of files) {
      for (const match of readFileSync(file, 'utf8').matchAll(/\bt\('((?:[^'\\]|\\.)+)'/g)) used.add(match[1]!)
    }
    expect(used.size).toBeGreaterThan(40)
    const fields = (text: string) => [...text.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort()
    for (const [language, table] of Object.entries(TABLES)) {
      expect([...used].filter((key) => !(key in table)), language).toEqual([])
      expect(Object.entries(table).filter(([pt, text]) => fields(pt).join() !== fields(text).join()), language).toEqual([])
    }
    expect(LANGUAGES).toEqual(expect.arrayContaining(['pt', 'en', 'es']))
    expect(Object.keys(TABLES.en!).some((key) => key.startsWith('@'))).toBe(false)
  })
})
