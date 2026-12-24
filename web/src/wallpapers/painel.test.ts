import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createApp, nextTick } from 'vue'
import { describe, expect, it } from 'vitest'
import full from '../../../contract/fixtures/system-full.json'
import windows from '../../../contract/fixtures/system-windows.json'
import { compileWallpaper } from '../compiler/wallpaper-compile'
import { instantiateWallpaper } from './runtime'

const file = 'painel-mac.wallpaper.vue'
const compiled = compileWallpaper(readFileSync(resolve(__dirname, '../../../wallpapers', file), 'utf8'), file)
if (!compiled.ok) throw new Error(JSON.stringify(compiled))
const component = instantiateWallpaper(compiled.code)
const options = Object.fromEntries(Object.entries(compiled.manifest.options).map(([key, spec]) => [key, spec.default]))

async function text(platform: string, system: object): Promise<string> {
  const root = document.createElement('div')
  const app = createApp(component, { options, system, context: { platform }, format: null })
  app.mount(root)
  await nextTick()
  const result = root.textContent ?? ''
  app.unmount()
  return result
}

describe('Painel da Galeria', () => {
  it('no Mac mostra o macOS, a carga e a divisão da memória', async () => {
    const page = await text('macos', full)
    expect(page).toContain(`macOS ${full.system.osVersion}`)
    expect(page).toMatch(/carga/)
    expect(page).toContain('Fixa · comprimida')
  })

  it('no Windows mostra o nome do sistema e esconde o que ele não informa', async () => {
    const page = await text('windows', windows)
    expect(page).toContain('Windows 11')
    expect(page).toContain('2 núcleos')
    expect(page).not.toMatch(/macOS|carga|Apps|Fixa|●\s*$|undefined|—/)
  })
})
