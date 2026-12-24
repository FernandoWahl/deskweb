// Gera desktop/ui: a página do DeskWeb e os papéis de parede da Galeria já compilados (no Mac, quem compila é o app).
// Precisa de `npm --prefix web run build` antes.
import { copyFileSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { runInThisContext } from 'node:vm'

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..')
const ui = join(root, 'desktop', 'ui')

runInThisContext(readFileSync(join(root, 'web/dist-compiler/widget-compiler.js'), 'utf8'))

// Os papéis de parede são os mesmos do Mac. Aqui só muda o que cita o Mac ou depende do que o Windows ainda não tem.
const TEXTS = {
  'Painel do Mac': 'Painel do sistema',
  'Painel ao vivo de CPU, memória, rede, disco, bateria, GPU, sistema, atividade e Docker com gráficos e alertas.':
    'Painel ao vivo de CPU, memória, rede, disco, bateria e sistema, com gráficos e alertas.',
  'Mostrar dados do Mac': 'Mostrar dados do computador',
  'Nome, chip, macOS, modelo e tempo ligado, junto do relógio. Precisa do grupo Sistema no Monitoramento.':
    'Nome, processador, Windows, modelo e tempo ligado, junto do relógio.',
  'Wi-Fi com sinal, IP local, VPN, Modo de Pouca Energia e volume.': 'Conexão, IP local, VPN e economia de bateria.',
  'Seguir o macOS usa a aparência do sistema (grupo Sistema no Monitoramento).': 'Seguir o Windows usa o modo de cor dos aplicativos.',
  'Seguir o macOS': 'Seguir o Windows',
  'Realça CPU alta, Mac quente, pressão de memória, bateria baixa e containers com healthcheck falhando.': 'Realça CPU alta e bateria baixa.',
  'Mostrar tela e mesa': 'Mostrar tela',
}
const MISSING_CHOICES = { groups: ['gpu', 'activity', 'docker', 'music'], constellations: ['interaction'] }
// O padrão do Mac é "No modo interação", que aqui nunca aconteceria.
const DEFAULTS = { constellations: 'sometimes' }
const used = new Set()

function text(value) {
  if (!(value in TEXTS)) return value
  used.add(value)
  return TEXTS[value]
}

function forWindows(manifest) {
  const options = Object.entries(manifest.options).map(([key, option]) => {
    const adapted = { ...option, label: text(option.label) }
    if (option.help) adapted.help = text(option.help)
    if (option.choices) {
      const missing = MISSING_CHOICES[key] ?? []
      adapted.choices = option.choices.filter((c) => !missing.includes(c.value)).map((c) => ({ ...c, label: text(c.label) }))
      if (Array.isArray(option.default)) adapted.default = option.default.filter((v) => !missing.includes(v))
      else if (missing.includes(option.default)) adapted.default = DEFAULTS[key]
      if (adapted.default === undefined) throw new Error(`${manifest.name}: falta um padrão de ${key} para o Windows`)
    }
    return [key, adapted]
  })
  return { ...manifest, name: text(manifest.name), description: text(manifest.description), options: Object.fromEntries(options) }
}

const suffix = '.wallpaper.vue'
const wallpapers = readdirSync(join(root, 'wallpapers'))
  .filter((file) => file.endsWith(suffix))
  .sort()
  .map((file) => {
    const source = readFileSync(join(root, 'wallpapers', file), 'utf8')
    const result = JSON.parse(globalThis.DeskWidgetCompiler.compileWallpaper(source, file))
    if (!result.ok) throw new Error(`${file}: ${JSON.stringify(result)}`)
    const { manifest, code, css } = result
    return { id: file.slice(0, -suffix.length), manifest: forWindows(manifest), code, css }
  })
if (wallpapers.length === 0) throw new Error('nenhum papel de parede encontrado em wallpapers/')

const forgotten = Object.keys(TEXTS).filter((key) => !used.has(key))
if (forgotten.length) throw new Error(`textos que não existem mais em wallpapers/: ${forgotten.join(' | ')}`)

mkdirSync(join(ui, 'previews'), { recursive: true })
for (const { id } of wallpapers) copyFileSync(join(root, `wallpapers/previews/${id}.png`), join(ui, `previews/${id}.png`))
copyFileSync(join(root, 'desktop/icons/icon.png'), join(ui, 'icon.png'))
copyFileSync(join(root, 'desktop/pages/error.html'), join(ui, 'error.html'))
copyFileSync(join(root, 'web/dist-settings/settings.html'), join(ui, 'settings.html'))
copyFileSync(join(root, 'web/dist/index.html'), join(ui, 'index.html'))
writeFileSync(join(ui, 'wallpapers.json'), JSON.stringify(wallpapers))
console.log(`desktop/ui: página e ${wallpapers.length} papéis de parede`)
