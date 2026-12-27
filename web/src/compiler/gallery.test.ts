// Os widgets da galeria (pasta gallery/ do repositório): compilam, renderizam com dados reais
// e o index.json bate com o bloco <widget> de cada arquivo.
import { existsSync, readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { renderToString } from 'vue/server-renderer'
import { describe, expect, it } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { GROUPS } from '../settings/gallery'
import { compileWidget, type CompiledWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const index = JSON.parse(readFileSync(join(GALLERY, 'index.json'), 'utf8')) as {
  widgets: { id: string; name: string; description: string; category: string; group: string; version: string; file: string; icon: string; size: number[]; network: boolean; platform?: string }[]
}
const files = readdirSync(GALLERY).filter((f) => f.endsWith('.widget.vue'))

function compile(file: string): CompiledWidget {
  const result = compileWidget(readFileSync(join(GALLERY, file), 'utf8'), file)
  if (!result.ok) throw new Error(`${file} não compilou: ${result.message} (linha ${result.line})`)
  return result
}

const fixture = (name: string) => JSON.parse(readFileSync(join(__dirname, '../../../contract/fixtures', name), 'utf8'))
const windows = { system: fixture('system-windows.json'), context: fixture('context-windows.json') }

const GB = 1024 ** 3
const system = {
  cpu: { usage: 23, user: 15, system: 8, cores: [20, 30], load: [1, 1, 1], count: 8, thermal: 'nominal' },
  memory: { total: 16 * GB, used: 11 * GB, app: 7 * GB, wired: 2.5 * GB, compressed: 1.5 * GB, free: 5 * GB, pressure: 'normal', swapTotal: 2 * GB, swapUsed: GB },
  network: { online: true, type: 'wifi', expensive: false, constrained: false, vpn: false, download: 2_400_000, upload: 310_000, totalDownload: 0, totalUpload: 0 },
  disk: { total: 494e9, free: 120e9, used: 374e9, read: 0, write: 0, volumes: [{ name: 'Macintosh HD', path: '/', total: 494e9, free: 120e9 }] },
  power: { hasBattery: true, percent: 76, charging: false, pluggedIn: false, timeRemaining: 312, lowPowerMode: false },
}
const context = {
  screen: { id: 'a', name: 'Tela', index: 0 },
  settings: { city: 'São Paulo', latitude: -23.55, longitude: -46.63 },
  weather: { temperature: 24.4, apparent: 26, code: 2, windSpeed: 12, windGusts: 20, isDay: true, rainRecently: false, updatedAt: '' },
  interactive: true,
  nowPlaying: {
    app: { name: 'Música', bundleId: 'com.apple.Music' }, title: 'Canção de teste', artist: 'Banda', album: 'Disco', kind: 'music',
    playing: true, rate: 1, duration: 240, elapsed: 60, elapsedAt: Date.now(), artwork: 'data:image/jpeg;base64,AAAA', artworkWidth: 320, artworkHeight: 320,
  },
}

describe('galeria', () => {
  it('todo widget fica numa categoria do menu, na subcategoria quando ela tem', () => {
    const ids = Object.keys(GROUPS)
    const places = ids.filter((id) => !ids.some((other) => other.startsWith(`${id}.`)))
    expect([...new Set(index.widgets.map((w) => w.group))].sort()).toEqual(places.sort())
  })

  it('as categorias do menu estão em todos os idiomas', () => {
    const names = ['GitHub', 'GitLab', 'Kanban', 'DeskWeb']
    for (const language of ['en', 'es']) {
      const texts = JSON.parse(readFileSync(join(__dirname, `../../../locales/${language}.json`), 'utf8'))
      expect(Object.values(GROUPS).filter((title) => !names.includes(title) && !texts[title])).toEqual([])
    }
  })

  it('o index.json lista todos os arquivos, sem sobras', () => {
    expect(index.widgets.map((w) => w.file).sort()).toEqual([...files].sort())
    for (const w of index.widgets) {
      expect(w.id).toMatch(/^[a-z0-9][a-z0-9-]*$/)
      expect(['mac', 'sky', 'time', 'productivity']).toContain(w.category)
      expect(w.version).toMatch(/^\d+(\.\d+){0,3}$/)
    }
    for (const preview of index.widgets.map((w) => (w as { preview?: string }).preview).filter(Boolean)) {
      expect(existsSync(join(GALLERY, preview as string))).toBe(true)
    }
  })

  it.each(index.widgets.map((w) => [w.file, w] as const))('%s compila, bate com o índice e renderiza', async (file, entry) => {
    const widget = compile(file)
    expect(widget.manifest.name).toBe(entry.name)
    expect(widget.manifest.description).toBe(entry.description)
    expect(widget.manifest.icon).toBe(entry.icon)
    expect([widget.manifest.size.default.w, widget.manifest.size.default.h]).toEqual(entry.size)
    expect(widget.manifest.network).toBe(entry.network)
    expect(widget.manifest.platform).toBe(entry.platform)
    const component = new Function('Vue', widget.code)(Vue)
    for (const { w: cols, h: rows } of [widget.manifest.size.min, widget.manifest.size.default, widget.manifest.size.max]) {
      for (const data of [{ system, context }, { system: {}, context: null }]) {
        const props = { size: { cols, rows, width: cols * 120, height: rows * 120 }, options: defaultOptions(widget.manifest), format: createFormatter(DEFAULT_FORMAT), ...data }
        const html = await renderToString(Vue.createSSRApp({ render: () => Vue.h(component, props) }))
        expect(html).toContain('class="card')
      }
      if (widget.manifest.platform !== 'mac') {
        const props = { size: { cols, rows, width: cols * 120, height: rows * 120 }, options: defaultOptions(widget.manifest), format: createFormatter(DEFAULT_FORMAT), ...windows }
        expect(await renderToString(Vue.createSSRApp({ render: () => Vue.h(component, props) }))).not.toMatch(/NaN|undefined|\bMac\b|macOS/)
      }
    }
  })
})
