#!/usr/bin/env node
// Gera wallpapers/previews/<id>.png: compila cada .wallpaper.vue, injeta em web/dist/index.html como se fosse
// o app (window.deskweb) e tira uma captura com o Chrome headless.
// Uso: npm --prefix web run build && node scripts/make-wallpaper-previews.mjs [id ... | --staged]
// --staged: só os wallpapers com arquivo no stage do git ou sem prévia (é o que o .githooks/pre-commit usa).
import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, writeFileSync, mkdtempSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import vm from 'node:vm'

const root = resolve(new URL('..', import.meta.url).pathname)
const chrome = process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
const indexPath = join(root, 'wallpapers/index.json')
const index = JSON.parse(readFileSync(indexPath, 'utf8'))
const previewPath = (entry) => `previews/${entry.id}.png`

let indexChanged = false
for (const entry of index.wallpapers) {
  if (entry.preview) continue
  entry.preview = previewPath(entry)
  indexChanged = true
}
if (indexChanged) {
  writeFileSync(indexPath, JSON.stringify(index, null, 2) + '\n')
  console.log('index:', indexPath)
}

function stagedIds() {
  const staged = new Set(
    execFileSync('git', ['diff', '--cached', '--name-only', '--diff-filter=ACMR'], { cwd: root, encoding: 'utf8' })
      .split('\n').filter(Boolean),
  )
  return index.wallpapers
    .filter((entry) => staged.has(`wallpapers/${entry.file}`) || !existsSync(join(root, 'wallpapers', entry.preview)))
    .map((entry) => entry.id)
}

const args = process.argv.slice(2)
const only = new Set(args.includes('--staged') ? stagedIds() : args)
if (args.includes('--staged') && only.size === 0) process.exit(0)

const sandbox = { console }
sandbox.window = sandbox
sandbox.self = sandbox
vm.createContext(sandbox)
vm.runInContext(readFileSync(join(root, 'web/dist-compiler/widget-compiler.js'), 'utf8'), sandbox)
const compiler = sandbox.DeskWidgetCompiler

const html = readFileSync(join(root, 'web/dist/index.html'), 'utf8')
mkdirSync(join(root, 'wallpapers/previews'), { recursive: true })
const tmp = mkdtempSync(join(tmpdir(), 'deskweb-preview-'))

const system = {
  cpu: { usage: 38, user: 24, system: 14, cores: [30, 55, 22, 41, 36, 28, 47, 33], load: [1.6, 1.4, 1.2], count: 8, thermal: 'nominal' },
  memory: { total: 16e9, used: 9.4e9, app: 5e9, wired: 2e9, compressed: 1.2e9, free: 6.6e9, pressure: 'normal', swapTotal: 2e9, swapUsed: 2e8 },
  network: { online: true, type: 'wifi', expensive: false, constrained: false, vpn: false, localIP: '192.168.0.12', download: 820000, upload: 130000, totalDownload: 4e10, totalUpload: 6e9, wifi: { rssi: -54, noise: -92, txRate: 866 } },
  disk: { total: 512e9, free: 214e9, used: 298e9, read: 1.2e6, write: 3e5, volumes: [] },
  power: { hasBattery: true, percent: 78, charging: false, pluggedIn: false, timeRemaining: 310, lowPowerMode: false },
  gpu: { usage: 21 },
  system: { hostname: 'MacBook-Pro', osVersion: '15.2', model: 'Mac15,6', chip: 'Apple M3 Pro', uptime: 93600, bootTime: new Date().toISOString(), appearance: 'dark' },
  activity: { frontApp: 'Xcode', idle: 4, volume: 55, muted: false },
  updatedAt: new Date().toISOString(),
}

for (const entry of index.wallpapers) {
  if (only.size && !only.has(entry.id)) continue
  const source = readFileSync(join(root, 'wallpapers', entry.file), 'utf8')
  const result = JSON.parse(compiler.compileWallpaper(source, entry.file))
  if (!result.ok) throw new Error(`${entry.file}: ${result.message}`)
  const options = {}
  for (const [key, spec] of Object.entries(result.manifest.options ?? {})) options[key] = spec.default
  const deskweb = {
    version: '0.0.0',
    screen: { id: 'preview', name: 'Tela Retina integrada', index: 1 },
    interactive: false,
    settings: { opacity: 1, wallpaperId: entry.id, formats: {} },
    format: { locale: 'pt-BR', language: 'pt', hourCycle: 'h23', temperatureUnit: 'celsius', windUnit: 'kmh', dateStyle: 'auto', firstWeekday: 1 },
    reducedMotion: false,
    agents: [],
    inbox: [],
    wallpaper: { id: entry.id, name: result.manifest.name, code: result.code, css: result.css, options },
    system,
  }
  const page = html.replace('<head>', `<head><script>window.deskweb=${JSON.stringify(deskweb).replace(/</g, '\\u003c')};</script>`)
  const file = join(tmp, `${entry.id}.html`)
  writeFileSync(file, page)
  const out = join(root, 'wallpapers', entry.preview)
  execFileSync(chrome, [
    '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
    '--window-size=1440,900', '--virtual-time-budget=4000', `--screenshot=${out}`, `file://${file}`,
  ], { stdio: 'ignore' })
  execFileSync('sips', ['--resampleWidth', '960', out], { stdio: 'ignore' })
  console.log('ok:', out)
}
