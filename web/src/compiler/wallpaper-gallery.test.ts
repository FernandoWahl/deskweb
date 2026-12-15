import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createApp, h, nextTick } from 'vue'
import { describe, expect, it } from 'vitest'
import { fmt } from '../i18n/format'
import WallpaperHost from '../wallpapers/WallpaperHost.vue'
import { instantiateWallpaper, type WallpaperProps } from '../wallpapers/runtime'
import { compileWallpaper } from './wallpaper-compile'

const WALLPAPERS_DIR = resolve(__dirname, '../../../wallpapers')

interface IndexEntry {
  id: string
  name: string
  category: string
  version: string
  file: string
  lockScreen?: boolean
}

const index = JSON.parse(readFileSync(resolve(WALLPAPERS_DIR, 'index.json'), 'utf8')) as {
  wallpapers: IndexEntry[]
}

const SAMPLE_PROPS: WallpaperProps = {
  options: {},
  system: {
    cpu: { usage: 34, user: 22, system: 12, cores: [30, 40, 28, 38], load: [1.4, 1.2, 1.0], count: 4, thermal: 'nominal' },
    memory: { total: 16e9, used: 9e9, app: 5e9, wired: 2e9, compressed: 2e9, free: 7e9, pressure: 'normal', swapTotal: 2e9, swapUsed: 0 },
    network: { online: true, type: 'wifi', expensive: false, constrained: false, vpn: false, localIP: '192.168.1.10', download: 120000, upload: 45000, totalDownload: 1e9, totalUpload: 2e8, wifi: { rssi: -58, noise: -90, txRate: 866 } },
    disk: { total: 512e9, free: 210e9, used: 302e9, read: 500000, write: 120000, volumes: [] },
    power: { hasBattery: true, percent: 84, charging: false, pluggedIn: false, timeRemaining: 240, lowPowerMode: false },
    gpu: { usage: 18 },
    system: { hostname: 'MacBook', osVersion: '15.0', model: 'Mac15,6', chip: 'Apple M3 Pro', uptime: 7200, bootTime: '2026-12-14T09:00:00Z', appearance: 'dark' },
    activity: { frontApp: 'Xcode', idle: 10, volume: 60, muted: false },
    updatedAt: '2026-12-14T11:00:00Z',
  },
  context: {
    screen: { id: 'screen-1', name: 'Built-in Retina Display', index: 1 },
    space: { index: 2, count: 4, fullscreen: false },
    interactive: false,
  },
  weather: null,
  location: { lat: -23.55, lon: -46.63, city: 'São Paulo' },
  format: fmt(),
  reducedMotion: false,
  screen: { width: 1440, height: 900 },
}

describe('wallpapers/index.json', () => {
  it('lista todos os 11 itens V1 sem ids duplicados', () => {
    expect(index.wallpapers.length).toBeGreaterThanOrEqual(11)
    const ids = index.wallpapers.map((w) => w.id)
    expect(new Set(ids).size).toBe(ids.length)
  })

  for (const entry of index.wallpapers) {
    it(`compila e monta ${entry.id} (${entry.file}) sem erros`, async () => {
      const source = readFileSync(resolve(WALLPAPERS_DIR, entry.file), 'utf8')
      const compiled = compileWallpaper(source, entry.file)
      expect(compiled.ok, compiled.ok ? '' : compiled.message).toBe(true)
      if (!compiled.ok) return

      expect(compiled.manifest.name).toBe(entry.name)
      expect(compiled.manifest.category).toBe(entry.category)
      expect(compiled.manifest.version).toBe(entry.version)
      // A marca da Galeria (tela de bloqueio) bate com o manifesto.
      expect(Boolean(compiled.manifest.lockScreen)).toBe(Boolean(entry.lockScreen))

      const defaults: Record<string, unknown> = {}
      for (const [key, spec] of Object.entries(compiled.manifest.options)) {
        defaults[key] = spec.default
      }

      const component = instantiateWallpaper(compiled.code)
      const root = document.createElement('div')
      document.body.appendChild(root)
      const app = createApp({
        render: () =>
          h(WallpaperHost, {
            definition: { id: entry.id, title: compiled.manifest.name, component, css: compiled.css },
            wallpaperProps: { ...SAMPLE_PROPS, options: defaults },
          }),
      })
      app.mount(root)
      await nextTick()

      expect(root.querySelector('.wallpaper-error')).toBeNull()
      expect((root.textContent ?? '').trim().length).toBeGreaterThan(0)
      app.unmount()
      root.remove()
    })
  }
})

describe('web/wallpaper-templates', () => {
  const templatesDir = resolve(__dirname, '../../wallpaper-templates')
  for (const file of ['em-branco.wallpaper.vue', 'ceu-personalizado.wallpaper.vue']) {
    it(`compila e monta o modelo ${file} sem erros`, async () => {
      const source = readFileSync(resolve(templatesDir, file), 'utf8')
      const compiled = compileWallpaper(source, file)
      expect(compiled.ok, compiled.ok ? '' : compiled.message).toBe(true)
      if (!compiled.ok) return

      const defaults: Record<string, unknown> = {}
      for (const [key, spec] of Object.entries(compiled.manifest.options)) {
        defaults[key] = spec.default
      }

      const component = instantiateWallpaper(compiled.code)
      const root = document.createElement('div')
      document.body.appendChild(root)
      const app = createApp({
        render: () =>
          h(WallpaperHost, {
            definition: { id: file, title: compiled.manifest.name, component, css: compiled.css },
            wallpaperProps: { ...SAMPLE_PROPS, options: defaults },
          }),
      })
      app.mount(root)
      await nextTick()

      expect(root.querySelector('.wallpaper-error')).toBeNull()
      app.unmount()
      root.remove()
    })
  }
})
