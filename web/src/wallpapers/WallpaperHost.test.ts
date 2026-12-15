// @vitest-environment happy-dom
import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import { compileWallpaper } from '../compiler/wallpaper-compile'
import { fmt } from '../i18n/format'
import WallpaperHost from './WallpaperHost.vue'
import { instantiateWallpaper, type WallpaperDefinition, type WallpaperProps } from './runtime'

function baseProps(options: Record<string, unknown> = {}): WallpaperProps {
  return {
    options,
    system: null,
    context: null,
    weather: null,
    location: { lat: -23.55, lon: -46.63, city: 'São Paulo' },
    format: fmt(),
    reducedMotion: false,
    screen: { width: 1440, height: 900 },
  }
}

describe('WallpaperHost e WallpaperWelcome', () => {
  it('mostra a tela limpa de boas-vindas quando não há papel instalado e emite openGallery ao clicar', async () => {
    let opened = 0
    const host = document.createElement('div')
    const app = createApp({
      render: () =>
        h(WallpaperHost, {
          definition: null,
          wallpaperProps: baseProps(),
          suggestedName: 'Estação Central',
          onOpenGallery: () => opened++,
        }),
    })
    app.mount(host)

    expect(host.querySelector('.welcome')).not.toBeNull()
    expect(host.textContent).toContain('Estação Central')
    ;(host.querySelector('[data-action="open-gallery"]') as HTMLButtonElement).click()
    expect(opened).toBe(1)

    app.unmount()
  })

  it('compila, instancia e renderiza um .wallpaper.vue usando SkyBackdrop de deskweb/sky com reatividade nas options', async () => {
    const source = `<wallpaper>
{
  "name": "Demo Céu",
  "category": "sky",
  "options": {
    "greeting": { "type": "text", "label": "Saudação", "default": "Olá" }
  }
}
</wallpaper>
<script setup>
import { SkyBackdrop } from 'deskweb/sky'
const props = defineProps(['options', 'location'])
</script>
<template>
  <SkyBackdrop :location="location" :options="options">
    <template #front>
      <text class="demo-greet">{{ options.greeting }}</text>
    </template>
  </SkyBackdrop>
</template>
<style scoped>
.demo-greet { fill: #fff; }
</style>`

    const compiled = compileWallpaper(source, 'demo.wallpaper.vue')
    expect(compiled.ok).toBe(true)
    if (!compiled.ok) return

    const definition: WallpaperDefinition = {
      id: 'demo',
      title: compiled.manifest.name,
      component: instantiateWallpaper(compiled.code),
      css: compiled.css,
    }

    const opts = ref<Record<string, unknown>>({ greeting: 'Bom dia', clock: false, info: false })
    const host = document.createElement('div')
    const app = createApp({
      render: () => h(WallpaperHost, { definition, wallpaperProps: baseProps(opts.value) }),
    })
    app.mount(host)

    expect(host.querySelector('.sky-backdrop')).not.toBeNull()
    expect(host.querySelector('.demo-greet')?.textContent).toBe('Bom dia')

    opts.value = { greeting: 'Boa noite', clock: false, info: false }
    await nextTick()
    expect(host.querySelector('.demo-greet')?.textContent).toBe('Boa noite')

    app.unmount()
  })

  it('aplica o escopo do <style scoped> aos elementos montados no DOM da página', async () => {
    const compiled = compileWallpaper(
      `<wallpaper>{ "name": "Escopo", "category": "ambient" }</wallpaper><template><div class="esc">x</div></template><style scoped>.esc { color: red; }</style>`,
      'escopo.wallpaper.vue',
    )
    expect(compiled.ok).toBe(true)
    if (!compiled.ok) return
    const scope = /\[(data-v-[0-9a-f]+)\]/.exec(compiled.css)?.[1]
    expect(scope).toBeTruthy()

    const host = document.createElement('div')
    const app = createApp({
      render: () =>
        h(WallpaperHost, {
          definition: { id: 'escopo', title: 'Escopo', component: instantiateWallpaper(compiled.code), css: compiled.css },
          wallpaperProps: baseProps(),
        }),
    })
    app.mount(host)
    expect(host.querySelector('.esc')?.hasAttribute(scope!)).toBe(true)
    app.unmount()
  })

  it('transiciona ao vivo da tela de boas-vindas (null) para um papel instalado sem erro', async () => {
    const compiled = compileWallpaper(
      `<wallpaper>{ "name": "Vivo", "category": "ambient" }</wallpaper><template><div class="vivo-ok">OK</div></template>`,
      'vivo.wallpaper.vue',
    )
    expect(compiled.ok).toBe(true)
    if (!compiled.ok) return

    const current = ref<WallpaperDefinition | null>(null)
    const host = document.createElement('div')
    const app = createApp({
      render: () => h(WallpaperHost, { definition: current.value, wallpaperProps: baseProps() }),
    })
    app.mount(host)
    expect(host.querySelector('.welcome')).not.toBeNull()

    current.value = { id: 'vivo', title: 'Vivo', component: instantiateWallpaper(compiled.code), css: compiled.css }
    await nextTick()
    expect(host.querySelector('.wallpaper-error')).toBeNull()
    expect(host.querySelector('.vivo-ok')?.textContent).toBe('OK')

    app.unmount()
  })

  it('não remonta a cena quando a definição chega de novo com o mesmo componente (só as props mudam)', async () => {
    let setups = 0
    const component = { setup: () => { setups++; return () => h('div', { class: 'cena' }) } }
    const definition = ref<WallpaperDefinition>({ id: 'ceu', title: 'Céu', component, css: '' })
    const props = ref(baseProps({ clock: true }))
    const host = document.createElement('div')
    const app = createApp({ render: () => h(WallpaperHost, { definition: definition.value, wallpaperProps: props.value }) })
    app.mount(host)
    await nextTick()
    expect(setups).toBe(1)

    definition.value = { ...definition.value }
    props.value = baseProps({ clock: false })
    await nextTick()
    await nextTick()
    expect(setups).toBe(1)

    definition.value = { ...definition.value, component: { setup: () => { setups++; return () => h('div') } } }
    await nextTick()
    await nextTick()
    expect(setups).toBe(2)
    app.unmount()
  })

  it('exibe erro amigável quando a definição vem com falha de compilação', () => {
    const definition: WallpaperDefinition = {
      id: 'quebrado',
      title: 'Quebrado',
      component: null,
      css: '',
      error: 'Erro de sintaxe na linha 4',
    }
    const host = document.createElement('div')
    const app = createApp({
      render: () => h(WallpaperHost, { definition, wallpaperProps: baseProps() }),
    })
    app.mount(host)

    expect(host.querySelector('.wallpaper-error')?.textContent).toContain('Erro de sintaxe na linha 4')
    app.unmount()
  })
})
