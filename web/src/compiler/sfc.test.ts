// Caminhos de erro e de import do núcleo comum (sfc.ts), pelos dois perfis: widget e papel de parede.
import * as Vue from 'vue'
import { describe, expect, it } from 'vitest'
import { compileWidget } from './compile'
import { compileWallpaper } from './wallpaper-compile'

const WIDGET = '<widget>\n{ "name": "Teste", "size": { "default": [2, 1] } }\n</widget>\n'
const WALLPAPER = '<wallpaper>\n{ "name": "Teste", "category": "ambient" }\n</wallpaper>\n'

function widgetError(body: string) {
  const result = compileWidget(WIDGET + body, 'teste.widget.vue')
  if (result.ok) throw new Error('era para falhar')
  return result
}

function wallpaperError(body: string) {
  const result = compileWallpaper(WALLPAPER + body, 'teste.wallpaper.vue')
  if (result.ok) throw new Error('era para falhar')
  return result
}

describe('núcleo do compilador (sfc)', () => {
  it('recusa import type (TypeScript) como erro de sintaxe, com a linha do import', () => {
    const error = widgetError("<template><p/></template>\n<script>\nimport type { Ref } from 'vue'\n</script>\n")
    expect(error.message).toMatch(/^Erro de sintaxe no <script>/)
    expect(error.line).toBe(6)
  })

  it('aceita import * as e import padrão do Vue', () => {
    const body = "<template><p>{{ n }}</p></template>\n<script>\nimport * as V from 'vue'\nimport W from 'vue'\nexport default { setup() { return { n: V.ref(1).value + (W ? 0 : 1) } } }\n</script>\n"
    const result = compileWidget(WIDGET + body, 'teste.widget.vue')
    expect(result.ok).toBe(true)
    if (!result.ok) return
    expect(result.code).toContain('const V = Vue')
    expect(result.code).toContain('const W = Vue')
    const component = new Function('Vue', result.code)(Vue)
    expect(component.setup().n).toBe(1)
  })

  it('o papel de parede troca os helpers do Host por __deskweb__', () => {
    const body = "<template><p/></template>\n<script setup>\nimport { formatTime } from 'deskweb/format'\nconst t = formatTime\n</script>\n"
    const result = compileWallpaper(WALLPAPER + body, 'teste.wallpaper.vue')
    expect(result.ok && result.code).toContain('const { formatTime } = __deskweb__.format')
  })

  it('recusa exportar algo além do componente, com o nome certo', () => {
    const body = '<template><p/></template>\n<script>\nconst a = 1\nexport { a }\nexport default {}\n</script>\n'
    expect(widgetError(body).message).toBe('O widget não pode exportar nada além do componente')
    expect(wallpaperError(body).message).toBe('O papel de parede não pode exportar nada além do componente')
  })

  it('erro do compilador no <script setup> vira mensagem do <script>', () => {
    const error = widgetError('<template><p/></template>\n<script setup>\nconst a = 1\ndefineProps()\ndefineProps()\n</script>\n')
    expect(error.message).toMatch(/^Erro no <script>: .*defineProps/)
  })

  it('erro no <template> com <script> comum', () => {
    const error = widgetError('<template><p v-for="x"></p></template>\n<script>\nexport default {}\n</script>\n')
    expect(error.message).toMatch(/^Erro no <template>/)
    expect(error.line).toBe(4)
  })

  it('erro no <style> aponta o bloco', () => {
    const error = wallpaperError('<template><p/></template>\n<style>\np { color: red\n</style>\n')
    expect(error.message).toMatch(/^Erro no <style>/)
    expect(error.line).toBeGreaterThanOrEqual(5)
  })

  it('<style scoped> só leva o id do escopo no papel de parede', () => {
    const body = '<template><p/></template>\n<style scoped>\np { color: red }\n</style>\n'
    const widget = compileWidget(WIDGET + body, 'teste.widget.vue')
    const wallpaper = compileWallpaper(WALLPAPER + body, 'teste.wallpaper.vue')
    expect(widget.ok && widget.code).not.toContain('__scopeId')
    expect(widget.ok && widget.css).toBe('p { color: red\n}')
    expect(wallpaper.ok && wallpaper.code).toContain('__sfc__.__scopeId = "data-v-')
    expect(wallpaper.ok && wallpaper.css).toMatch(/p\[data-v-[0-9a-f]+\]/)
  })
})
