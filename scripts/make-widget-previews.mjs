#!/usr/bin/env node
// Gera gallery/previews/<id>.png: compila cada .widget.vue da Galeria, monta o widget sozinho em web/dist/index.html
// como se fosse o app (window.deskweb com dados de exemplo de scripts/widget-preview-fixtures.js) e tira uma
// captura com o Chrome headless, só do widget e com fundo transparente (a Galeria põe o gradiente dela atrás).
// Uso: npm --prefix web run build && node scripts/make-widget-previews.mjs [id ... | --staged | --missing]
// Sem argumentos: todos. --staged: os com arquivo no stage do git ou sem prévia (é o que o .githooks/pre-commit usa).
// --missing: só os sem prévia.
import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, writeFileSync, mkdtempSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import vm from 'node:vm'

const root = resolve(new URL('..', import.meta.url).pathname)
const chrome = process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
const indexPath = join(root, 'gallery/index.json')
const index = JSON.parse(readFileSync(indexPath, 'utf8'))
const previewPath = (entry) => `previews/${entry.id}.png`

// Mesma grade da tela (quadros de 120 px, 12 px entre eles), em 2× para ficar nítido na tela Retina.
const CELL = 120
const GAP = 12
const MARGIN = 16
const SCALE = 2

const hasPreview = (entry) => entry.preview && existsSync(join(root, 'gallery', entry.preview))

function stagedIds() {
  const staged = new Set(
    execFileSync('git', ['diff', '--cached', '--name-only', '--diff-filter=ACMR'], { cwd: root, encoding: 'utf8' })
      .split('\n').filter(Boolean),
  )
  return index.widgets.filter((entry) => staged.has(`gallery/${entry.file}`) || !hasPreview(entry)).map((entry) => entry.id)
}

const args = process.argv.slice(2)
let only = new Set(args.filter((a) => !a.startsWith('--')))
if (args.includes('--staged')) only = new Set(stagedIds())
if (args.includes('--missing')) only = new Set(index.widgets.filter((entry) => !hasPreview(entry)).map((entry) => entry.id))
if ((args.includes('--staged') || args.includes('--missing')) && only.size === 0) process.exit(0)
const selected = index.widgets.filter((entry) => !only.size || only.has(entry.id))
const unknown = [...only].filter((id) => !index.widgets.some((entry) => entry.id === id))
if (unknown.length) throw new Error(`widget fora do gallery/index.json: ${unknown.join(', ')}`)

let indexChanged = false
for (const entry of selected) {
  if (entry.preview) continue
  entry.preview = previewPath(entry)
  indexChanged = true
}
if (indexChanged) {
  writeFileSync(indexPath, JSON.stringify(index, null, 2) + '\n')
  console.log('index:', indexPath)
}

const sandbox = { console }
sandbox.window = sandbox
sandbox.self = sandbox
vm.createContext(sandbox)
vm.runInContext(readFileSync(join(root, 'web/dist-compiler/widget-compiler.js'), 'utf8'), sandbox)
const compiler = sandbox.DeskWidgetCompiler

const html = readFileSync(join(root, 'web/dist/index.html'), 'utf8')
const fixtures = readFileSync(join(root, 'scripts/widget-preview-fixtures.js'), 'utf8')
mkdirSync(join(root, 'gallery/previews'), { recursive: true })
const tmp = mkdtempSync(join(tmpdir(), 'deskweb-widget-preview-'))

const system = {
  cpu: { usage: 38, user: 24, system: 14, cores: [18, 12, 22, 9, 64, 81, 47, 58, 35, 72, 41, 26], load: [3.6, 3.1, 2.8], count: 12, performanceCores: 8, efficiencyCores: 4, thermal: 'fair' },
  memory: { total: 16e9, used: 9.4e9, app: 5e9, wired: 2e9, compressed: 1.2e9, free: 6.6e9, pressure: 'normal', swapTotal: 2e9, swapUsed: 6e8 },
  network: { online: true, type: 'wifi', expensive: false, constrained: false, vpn: false, localIP: '192.168.0.12', download: 820000, upload: 130000, totalDownload: 4e10, totalUpload: 6e9, wifi: { rssi: -54, noise: -92, txRate: 866 } },
  disk: { total: 512e9, free: 214e9, used: 298e9, read: 1.2e6, write: 3e5, volumes: [{ name: 'Macintosh HD', path: '/', total: 512e9, free: 214e9 }, { name: 'Backup', path: '/Volumes/Backup', total: 2e12, free: 0.62e12 }, { name: 'Fotos', path: '/Volumes/Fotos', total: 1e12, free: 0.08e12 }] },
  power: { hasBattery: true, percent: 78, charging: false, pluggedIn: false, timeRemaining: 310, lowPowerMode: false },
  gpu: { usage: 21 },
  system: { hostname: 'MacBook-Pro', osVersion: '15.2', model: 'Mac15,6', chip: 'Apple M3 Pro', uptime: 93600, bootTime: new Date().toISOString(), appearance: 'dark' },
  activity: { frontApp: 'Xcode', frontAppId: 'com.apple.dt.Xcode', idle: 4, volume: 55, muted: false },
  updatedAt: new Date().toISOString(),
}

/** Padrões do manifesto; opções de conta apontam para as contas de exemplo e o board vira o 7. */
function previewOptions(manifest) {
  const options = {}
  for (const option of manifest.options ?? []) {
    options[option.key] = option.default
    if (option.account) options[option.key] = `demo-${option.account}`
    if (option.key === 'board') options[option.key] = '7'
    if (manifest.name === 'Agente em foco' && option.key === 'projeto') options[option.key] = 'api'
  }
  return options
}

// Só o widget aparece: o resto da página fica invisível e o fundo, transparente.
const isolate = '<style>html,body{background:transparent!important}body *{visibility:hidden!important}' +
  '.widget,.widget *{visibility:visible!important}</style>'

for (const entry of selected) {
  const source = readFileSync(join(root, 'gallery', entry.file), 'utf8')
  const result = JSON.parse(compiler.compile(source, entry.file))
  if (!result.ok) throw new Error(`${entry.file}: ${result.message}`)
  const [w, h] = entry.size ?? [result.manifest.size.default.w, result.manifest.size.default.h]
  const options = previewOptions(result.manifest)
  const deskweb = {
    version: '0.0.0',
    screen: { id: 'preview', name: 'Tela Retina integrada', index: 1 },
    interactive: false,
    settings: { opacity: 1, formats: {} },
    format: { locale: 'pt-BR', language: 'pt', hourCycle: 'h23', temperatureUnit: 'celsius', windUnit: 'kmh', dateStyle: 'auto', firstWeekday: 1 },
    reducedMotion: false,
    widgets: {
      grid: { columns: 8, rows: 6, cell: CELL, gapX: GAP, gapY: GAP, originX: MARGIN, originY: MARGIN },
      items: [{ id: 'preview', widget: entry.id, x: 0, y: 0, w, h, options }],
      editing: false,
      definitions: {
        [entry.id]: { name: result.manifest.name, code: result.code, css: result.css, min: result.manifest.size.min, max: result.manifest.size.max, defaults: options },
      },
    },
    system,
  }
  const inject = `<script>window.deskweb=${JSON.stringify(deskweb).replace(/</g, '\\u003c')};</script>` +
    `<script>${fixtures}</script>${isolate}`
  const file = join(tmp, `${entry.id}.html`)
  writeFileSync(file, html.replace('<head>', `<head>${inject}`))
  const out = join(root, 'gallery', entry.preview)
  const width = w * CELL + (w - 1) * GAP
  const height = h * CELL + (h - 1) * GAP
  execFileSync(chrome, [
    '--headless=new', '--disable-gpu', '--hide-scrollbars', `--force-device-scale-factor=${SCALE}`,
    '--default-background-color=00000000', `--window-size=${width + 2 * MARGIN},${height + 2 * MARGIN}`,
    '--virtual-time-budget=4000', `--screenshot=${out}`, `file://${file}`,
  ], { stdio: 'ignore' })
  execFileSync('sips', ['--cropOffset', String(MARGIN * SCALE), String(MARGIN * SCALE), '-c', String(height * SCALE), String(width * SCALE), out], { stdio: 'ignore' })
  console.log('ok:', out)
}
