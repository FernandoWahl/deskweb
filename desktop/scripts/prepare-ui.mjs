// Gera desktop/ui: a página do DeskWeb e os papéis de parede da Galeria já compilados (no Mac, quem compila é o app).
// Precisa de `npm --prefix web run build` antes.
import { copyFileSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { runInThisContext } from 'node:vm'

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..')
const ui = join(root, 'desktop', 'ui')

runInThisContext(readFileSync(join(root, 'web/dist-compiler/widget-compiler.js'), 'utf8'))

const suffix = '.wallpaper.vue'
const wallpapers = readdirSync(join(root, 'wallpapers'))
  .filter((file) => file.endsWith(suffix))
  .sort()
  .map((file) => {
    const source = readFileSync(join(root, 'wallpapers', file), 'utf8')
    const result = JSON.parse(globalThis.DeskWidgetCompiler.compileWallpaper(source, file))
    if (!result.ok) throw new Error(`${file}: ${JSON.stringify(result)}`)
    const { manifest, code, css } = result
    return { id: file.slice(0, -suffix.length), manifest, code, css }
  })
if (wallpapers.length === 0) throw new Error('nenhum papel de parede encontrado em wallpapers/')

mkdirSync(ui, { recursive: true })
copyFileSync(join(root, 'web/dist/index.html'), join(ui, 'index.html'))
writeFileSync(join(ui, 'wallpapers.json'), JSON.stringify(wallpapers))
console.log(`desktop/ui: página e ${wallpapers.length} papéis de parede`)
