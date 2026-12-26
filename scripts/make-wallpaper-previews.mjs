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
/** Data fixa (a dos GIFs): a prévia não depende da hora em que se roda. */
const DATE = '2027-01-18'
/** Uma hora para cada céu, para a Galeria mostrar o dia inteiro. Os outros ficam com HOUR. */
const HOUR = '10:10'
const HOURS = {
  'ceu-montanhas': '05:50', 'ceu-floresta': '06:40', 'ceu-campo': '08:30', 'ceu-estacao': '10:30', 'ceu-mar': '11:30',
  'ceu-glaciar': '14:00', 'ceu-colinas': '17:30', 'ceu-dunas': '18:35', 'ceu-lago': '18:55', 'ceu-cidade': '19:20',
}
// Fotos e vídeos não têm padrão: as prévias de três céus fazem o papel de um monte de fotos.
const photo = (id, x, y, turn) => {
  const data = readFileSync(join(root, `wallpapers/previews/${id}.png`), 'base64')
  return `<g transform="translate(${x} ${y}) rotate(${turn})"><rect x="-222" y="-147" width="444" height="294" rx="6" fill="#fff"/><image x="-208" y="-133" width="416" height="260" href="data:image/png;base64,${data}"/></g>`
}
// Função: as três prévias podem ter acabado de mudar.
const pile = () => photo('ceu-dunas', 290, 220, -9) + photo('ceu-mar', 670, 230, 7) + photo('ceu-montanhas', 480, 370, -2)
const samplePhoto = () => `data:image/svg+xml;base64,${Buffer.from(
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 960 600" width="1920" height="1200"><rect width="960" height="600" fill="#1f2937"/>${pile()}</svg>`,
).toString('base64')}`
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
  cpu: { usage: 38, user: 24, system: 14, cores: [18, 12, 22, 9, 64, 81, 47, 58, 35, 72, 41, 26], load: [3.6, 3.1, 2.8], count: 12, performanceCores: 8, efficiencyCores: 4, thermal: 'nominal' },
  memory: { total: 16e9, used: 9.4e9, app: 5e9, wired: 2e9, compressed: 1.2e9, free: 6.6e9, pressure: 'normal', swapTotal: 2e9, swapUsed: 6e8 },
  network: { online: true, type: 'wifi', expensive: false, constrained: false, vpn: false, localIP: '192.168.0.12', download: 820000, upload: 130000, totalDownload: 4e10, totalUpload: 6e9, wifi: { rssi: -54, noise: -92, txRate: 866 } },
  disk: { total: 512e9, free: 214e9, used: 298e9, read: 1.2e6, write: 3e5, volumes: [{ name: 'Macintosh HD', path: '/', total: 512e9, free: 214e9 }, { name: 'Backup', path: '/Volumes/Backup', total: 2e12, free: 0.62e12 }] },
  power: { hasBattery: true, percent: 78, charging: false, pluggedIn: false, timeRemaining: 310, lowPowerMode: false },
  gpu: { usage: 21 },
  system: { hostname: 'MacBook-Pro', osVersion: '15.2', model: 'Mac15,6', chip: 'Apple M3 Pro', uptime: 93600, bootTime: `${DATE}T08:00:00`, appearance: 'dark' },
  activity: { frontApp: 'Xcode', frontAppId: 'com.apple.dt.Xcode', idle: 4, volume: 55, muted: false },
  docker: {
    available: true, version: '29.1.3', engine: 'Docker Desktop', total: 5, running: 4, paused: 0, stopped: 1, unhealthy: 0,
    images: 12, volumes: 5, cpus: 10, memoryTotal: 8e9, cpu: 23.4, memory: 1.1e9,
    storage: { images: 9e9, containers: 1.2e8, volumes: 2e9, buildCache: 4e9, total: 15.12e9, reclaimable: 6e9 },
    containers: [
      { id: 'a1', name: 'api', image: 'node:22', state: 'running', status: 'Up 3 hours', created: 0, ports: [], cpu: 14.2, memory: 3.1e8 },
      { id: 'b2', name: 'db', image: 'postgres:18', state: 'running', status: 'Up 3 hours', created: 0, ports: [], cpu: 6.1, memory: 1.8e8 },
      { id: 'c3', name: 'web', image: 'nginx:1.27', state: 'running', status: 'Up 3 hours', created: 0, ports: [], cpu: 2.3, memory: 2.4e7 },
    ],
  },
}

for (const entry of index.wallpapers) {
  if (only.size && !only.has(entry.id)) continue
  const source = readFileSync(join(root, 'wallpapers', entry.file), 'utf8')
  const result = JSON.parse(compiler.compileWallpaper(source, entry.file))
  if (!result.ok) throw new Error(`${entry.file}: ${result.message}`)
  const at = `${DATE}T${HOURS[entry.id] ?? HOUR}:00`
  const query = entry.category === 'sky' ? `?at=${encodeURIComponent(at)}` : ''
  const options = {}
  for (const [key, spec] of Object.entries(result.manifest.options ?? {})) options[key] = spec.type === 'media' ? [samplePhoto()] : spec.default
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
    system: { ...system, updatedAt: new Date(at).toISOString() },
  }
  // Data falsa: `new Date()` e `Date.now()` andam a partir de `at`.
  const clock = `(()=>{const R=Date;const off=new R(${JSON.stringify(at)}).getTime()-R.now();class D extends R{constructor(...a){if(a.length)super(...a);else super(R.now()+off)}static now(){return R.now()+off}};window.Date=D})()`
  const page = html.replace('<head>', `<head><script>${clock}</script><script>window.deskweb=${JSON.stringify(deskweb).replace(/</g, '\\u003c')};</script>`)
  const file = join(tmp, `${entry.id}.html`)
  writeFileSync(file, page)
  const out = join(root, 'wallpapers', entry.preview)
  execFileSync(chrome, [
    '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
    '--window-size=1440,900', '--virtual-time-budget=4000', `--screenshot=${out}`, `file://${file}${query}`,
  ], { stdio: 'ignore' })
  execFileSync('sips', ['--resampleWidth', '960', out], { stdio: 'ignore' })
  console.log('ok:', out)
}
