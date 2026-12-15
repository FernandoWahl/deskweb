import { describe, expect, it } from 'vitest'
import { compileWallpaper } from './wallpaper-compile'

const VALID_WALLPAPER = `<wallpaper>
{
  "name": "Céu de Teste",
  "description": "Papel de parede animado de exemplo",
  "category": "sky",
  "version": "1.0",
  "icon": "sun.max",
  "interactive": true,
  "capabilities": ["location", "weather", "system", "agents"],
  "options": {
    "city": { "type": "city", "label": "Cidade", "group": "Local" },
    "weather": { "type": "toggle", "label": "Clima ao vivo", "default": false, "group": "Local" },
    "weatherEffects": { "type": "toggle", "label": "Efeitos", "default": true, "group": "Local", "when": { "weather": true } },
    "infoBottom": { "type": "range", "label": "Altura", "min": 24, "max": 240, "step": 4, "unit": "pt", "default": 90 },
    "groups": { "type": "multiselect", "label": "Cartões", "choices": ["cpu", "memory", "network"], "default": ["cpu", "network"] },
    "accent": { "type": "color", "label": "Cor", "default": "#ffaa00" }
  }
}
</wallpaper>

<script setup>
import { computed } from 'vue'
import { SkyBackdrop, mixHex } from 'deskweb/sky'
import { phaseName } from 'deskweb/astro'

const props = defineProps(['options', 'location'])
const label = computed(() => \`\${props.location.city} · \${phaseName(180)} · \${mixHex('#000000', '#ffffff', 0.5)}\`)
</script>

<template>
  <SkyBackdrop :location="location" :options="options">
    <template #front>
      <text class="custom-label">{{ label }}</text>
    </template>
  </SkyBackdrop>
</template>

<style scoped>
.custom-label { fill: #ffffff; }
</style>
`

describe('compileWallpaper (.wallpaper.vue)', () => {
  it('compila um .wallpaper.vue completo com manifesto, novos tipos de options e imports de deskweb/sky e deskweb/astro', () => {
    const res = compileWallpaper(VALID_WALLPAPER, 'ceu-teste.wallpaper.vue')
    expect(res.ok).toBe(true)
    if (!res.ok) return

    expect(res.manifest.name).toBe('Céu de Teste')
    expect(res.manifest.category).toBe('sky')
    expect(res.manifest.interactive).toBe(true)
    expect(res.manifest.capabilities).toEqual(['location', 'weather', 'system', 'agents'])
    expect(res.manifest.defaults).toEqual({
      city: null,
      weather: false,
      weatherEffects: true,
      infoBottom: 90,
      groups: ['cpu', 'network'],
      accent: '#ffaa00',
    })
    expect(res.manifest.options.weatherEffects?.when).toEqual({ weather: true })
    expect(res.code).toContain('__deskweb__.sky')
    expect(res.code).toContain('__deskweb__.astro')
    expect(res.css).toContain('.custom-label')
  })

  it('rejeita arquivo sem bloco <wallpaper> ou com capability/range inválidos', () => {
    const noBlock = compileWallpaper('<template><div>Oi</div></template>', 'a.wallpaper.vue')
    expect(noBlock.ok).toBe(false)

    const badCap = compileWallpaper(
      `<wallpaper>{ "name": "X", "capabilities": ["telepathy"] }</wallpaper><template><div /></template>`,
      'b.wallpaper.vue',
    )
    expect(badCap.ok).toBe(false)
    if (!badCap.ok) expect(badCap.message).toContain('capability inválida')

    const badRange = compileWallpaper(
      `<wallpaper>{ "name": "X", "options": { "h": { "type": "range", "label": "H", "min": 100, "max": 50 } } }</wallpaper><template><div /></template>`,
      'c.wallpaper.vue',
    )
    expect(badRange.ok).toBe(false)
  })

  it('lockScreen: troca só opções declaradas; true vale sem trocas; ausente não serve', () => {
    const opts = `"options": { "clock": { "type": "toggle", "label": "Relógio", "default": true } }`
    const ok = compileWallpaper(
      `<wallpaper>{ "name": "X", ${opts}, "lockScreen": { "options": { "clock": false } } }</wallpaper><template><div /></template>`,
      'a.wallpaper.vue',
    )
    expect(ok.ok && ok.manifest.lockScreen).toEqual({ options: { clock: false } })

    const plain = compileWallpaper(`<wallpaper>{ "name": "X", "lockScreen": true }</wallpaper><template><div /></template>`, 'b.wallpaper.vue')
    expect(plain.ok && plain.manifest.lockScreen).toEqual({ options: {} })

    const none = compileWallpaper(`<wallpaper>{ "name": "X" }</wallpaper><template><div /></template>`, 'c.wallpaper.vue')
    expect(none.ok && none.manifest.lockScreen).toBeUndefined()

    const unknown = compileWallpaper(
      `<wallpaper>{ "name": "X", ${opts}, "lockScreen": { "options": { "seconds": false } } }</wallpaper><template><div /></template>`,
      'd.wallpaper.vue',
    )
    expect(unknown.ok).toBe(false)
    if (!unknown.ok) expect(unknown.message).toContain('lockScreen.options.seconds')
  })

  it('bloqueia imports fora da lista permitida informando a linha', () => {
    const badImport = compileWallpaper(
      `<wallpaper>{ "name": "X" }</wallpaper>
<script setup>
import lodash from 'lodash'
</script>
<template><div>{{ lodash }}</div></template>`,
      'bad.wallpaper.vue',
    )
    expect(badImport.ok).toBe(false)
    if (!badImport.ok) {
      expect(badImport.message).toContain("'lodash'")
      expect(badImport.line).toBe(3)
    }
  })
})
