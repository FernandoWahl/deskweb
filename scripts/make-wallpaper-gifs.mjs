#!/usr/bin/env node
// Gera docs/images/gifs/<id>.gif para o README: um timelapse de cada papel de parede.
// Céus: um dia inteiro (madrugada → aurora → dia → pôr do sol → noite) com um quadro a cada STEP minutos.
// Relógio e Painel: alguns segundos seguidos (ponteiros e números andando).
// Cada quadro é uma captura do Chrome headless com a data falsa (como em make-wallpaper-previews.mjs); o ffmpeg
// junta tudo com uma paleta própria por GIF. Não roda no pre-commit: é à mão, quando as cenas mudarem.
// Uso: npm --prefix web run build && node scripts/make-wallpaper-gifs.mjs [id ...]
// Variáveis: WIDTH (padrão 640), FPS (12), STEP (minutos entre quadros nos céus, 15), DATE (dia dos céus), JOBS (6).
import { execFile, execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { promisify } from 'node:util'
import vm from 'node:vm'

const run = promisify(execFile)
const root = resolve(new URL('..', import.meta.url).pathname)
const chrome = process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
const WIDTH = Number(process.env.WIDTH ?? 640)
const FPS = Number(process.env.FPS ?? 12)
const STEP = Number(process.env.STEP ?? 15)
const JOBS = Number(process.env.JOBS ?? 6)
/** Dia dos céus: lua crescente quase cheia, que aparece já no fim da tarde e passa a noite no céu. */
const DATE = process.env.DATE ?? '2027-01-18'
/** Começa de madrugada para o GIF abrir no escuro e o loop fechar na noite. */
const START_HOUR = 3
const VIEW = { width: 1440, height: 900 }

const index = JSON.parse(readFileSync(join(root, 'wallpapers/index.json'), 'utf8'))
const only = new Set(process.argv.slice(2))

const sandbox = { console }
sandbox.window = sandbox
sandbox.self = sandbox
vm.createContext(sandbox)
vm.runInContext(readFileSync(join(root, 'web/dist-compiler/widget-compiler.js'), 'utf8'), sandbox)
const compiler = sandbox.DeskWidgetCompiler
const html = readFileSync(join(root, 'web/dist/index.html'), 'utf8')

const outDir = join(root, 'docs/images/gifs')
mkdirSync(outDir, { recursive: true })

/** Mac simulado; `t` (0–1) mexe nos números para o Painel não ficar parado. */
function system(t) {
  const wave = (phase, base, amp) => Math.round(base + amp * Math.sin((t + phase) * Math.PI * 2))
  return {
    cpu: { usage: wave(0, 38, 18), user: wave(0.1, 24, 10), system: wave(0.2, 14, 5), cores: [18, 12, 22, 9, 64, 81, 47, 58, 35, 72, 41, 26].map((c, i) => Math.max(2, Math.min(98, c + wave(i / 12, 0, 14)))), load: [3.6, 3.1, 2.8], count: 12, performanceCores: 8, efficiencyCores: 4, thermal: 'nominal' },
    memory: { total: 16e9, used: 9.4e9 + wave(0.3, 0, 3) * 1e8, app: 5e9, wired: 2e9, compressed: 1.2e9, free: 6.6e9, pressure: 'normal', swapTotal: 2e9, swapUsed: 6e8 },
    network: { online: true, type: 'wifi', expensive: false, constrained: false, vpn: false, localIP: '192.168.0.12', download: 820000 + wave(0.5, 0, 600) * 1000, upload: 130000 + wave(0.7, 0, 90) * 1000, totalDownload: 4e10, totalUpload: 6e9, wifi: { rssi: -54, noise: -92, txRate: 866 } },
    disk: { total: 512e9, free: 214e9, used: 298e9, read: 1.2e6, write: 3e5, volumes: [{ name: 'Macintosh HD', path: '/', total: 512e9, free: 214e9 }] },
    power: { hasBattery: true, percent: 78, charging: false, pluggedIn: false, timeRemaining: 310, lowPowerMode: false },
    gpu: { usage: wave(0.4, 21, 12) },
    system: { hostname: 'MacBook-Pro', osVersion: '15.2', model: 'Mac15,6', chip: 'Apple M3 Pro', uptime: 93600, bootTime: new Date().toISOString(), appearance: 'dark' },
    activity: { frontApp: 'Xcode', frontAppId: 'com.apple.dt.Xcode', idle: 4, volume: 55, muted: false },
    updatedAt: new Date().toISOString(),
  }
}

/** Horários de cada quadro (ISO local, sem fuso: a página usa o relógio do Mac). */
function frameTimes(entry) {
  if (entry.category === 'sky') {
    const count = Math.round((24 * 60) / STEP)
    const start = new Date(`${DATE}T${String(START_HOUR).padStart(2, '0')}:00:00`)
    return Array.from({ length: count }, (_, i) => new Date(start.getTime() + i * STEP * 60_000))
  }
  // Relógio e Painel: 4 s seguidos, no ritmo do GIF.
  const start = new Date(`${DATE}T10:08:30`)
  return Array.from({ length: FPS * 4 }, (_, i) => new Date(start.getTime() + (i * 1000) / FPS))
}

function localISO(date) {
  const p = (n) => String(n).padStart(2, '0')
  return `${date.getFullYear()}-${p(date.getMonth() + 1)}-${p(date.getDate())}T${p(date.getHours())}:${p(date.getMinutes())}:${p(date.getSeconds())}.${String(date.getMilliseconds()).padStart(3, '0')}`
}

function page(entry, result, options, at, t) {
  const deskweb = {
    version: '0.0.0',
    screen: { id: 'gif', name: 'Tela Retina integrada', index: 1 },
    interactive: false,
    settings: { opacity: 1, wallpaperId: entry.id, formats: {} },
    format: { locale: 'pt-BR', language: 'pt', hourCycle: 'h23', temperatureUnit: 'celsius', windUnit: 'kmh', dateStyle: 'auto', firstWeekday: 1 },
    reducedMotion: false,
    agents: [],
    inbox: [],
    wallpaper: { id: entry.id, name: result.manifest.name, code: result.code, css: result.css, options },
    system: system(t),
  }
  // Data falsa: `new Date()` e `Date.now()` andam a partir de `at`.
  const clock = `(()=>{const R=Date;const off=new R(${JSON.stringify(at)}).getTime()-R.now();class D extends R{constructor(...a){if(a.length)super(...a);else super(R.now()+off)}static now(){return R.now()+off}};window.Date=D})()`
  return html.replace('<head>', `<head><script>${clock}</script><script>window.deskweb=${JSON.stringify(deskweb).replace(/</g, '\\u003c')};</script>`)
}

async function pool(items, worker) {
  let next = 0
  await Promise.all(Array.from({ length: Math.min(JOBS, items.length) }, async () => {
    while (next < items.length) await worker(items[next++])
  }))
}

for (const entry of index.wallpapers) {
  if (only.size && !only.has(entry.id)) continue
  const source = readFileSync(join(root, 'wallpapers', entry.file), 'utf8')
  const result = JSON.parse(compiler.compileWallpaper(source, entry.file))
  if (!result.ok) throw new Error(`${entry.file}: ${result.message}`)
  const options = {}
  for (const [key, spec] of Object.entries(result.manifest.options ?? {})) options[key] = spec.default

  const tmp = mkdtempSync(join(tmpdir(), `deskweb-gif-${entry.id}-`))
  const times = frameTimes(entry)
  const started = Date.now()
  try {
    await pool(times.map((time, i) => ({ time, i })), async ({ time, i }) => {
      const at = localISO(time)
      const file = join(tmp, `f${i}.html`)
      writeFileSync(file, page(entry, result, options, at, i / times.length))
      const query = entry.category === 'sky' ? `?at=${encodeURIComponent(at)}` : ''
      await run(chrome, [
        '--headless=new', '--disable-gpu', '--hide-scrollbars', '--force-device-scale-factor=1',
        `--user-data-dir=${join(tmp, `profile-${i % JOBS}-${i}`)}`,
        `--window-size=${VIEW.width},${VIEW.height}`, '--virtual-time-budget=2500',
        `--screenshot=${join(tmp, `f${String(i).padStart(4, '0')}.png`)}`, `file://${file}${query}`,
      ])
    })
    const out = join(outDir, `${entry.id}.gif`)
    const filters = `fps=${FPS},scale=${WIDTH}:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=sierra2_4a`
    execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', join(tmp, 'f%04d.png'), '-vf', filters, '-loop', '0', out])
    const kb = Math.round(readFileSync(out).length / 1024)
    console.log(`ok: ${out} (${times.length} quadros, ${kb} KB, ${Math.round((Date.now() - started) / 1000)} s)`)
  } finally {
    rmSync(tmp, { recursive: true, force: true })
  }
}
