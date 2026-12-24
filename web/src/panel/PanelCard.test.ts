import { createApp } from 'vue'
import { describe, expect, it } from 'vitest'
import full from '../../../contract/fixtures/system-full.json'
import windows from '../../../contract/fixtures/system-windows.json'
import type { SystemSnapshot } from '../deskweb/types'
import PanelCard from './PanelCard.vue'
import type { PanelGroup } from './panel'

function text(group: PanelGroup, snapshot: SystemSnapshot): string {
  const root = document.createElement('div')
  const app = createApp(PanelCard, { group, snapshot, history: [], charts: false, received: true })
  app.mount(root)
  const result = root.textContent ?? ''
  app.unmount()
  return result
}

describe('PanelCard', () => {
  it('no Mac mostra carga, pressão e a divisão da memória', () => {
    expect(text('cpu', full)).toContain('carga')
    expect(text('cpu', full)).toContain('Apps · sistema')
    expect(text('memory', full)).toContain('Pressão normal')
    expect(text('memory', full)).toContain('Fixa · comprimida')
  })

  it('no Windows esconde o que o sistema não informa', () => {
    const cpu = text('cpu', windows)
    expect(cpu).toContain('24%')
    expect(cpu).toContain('2 núcleos')
    expect(cpu).not.toMatch(/carga|Apps · sistema|undefined|—/)
    const memory = text('memory', windows)
    expect(memory).toContain('Swap')
    expect(memory).not.toMatch(/Apps|Fixa|Pressão|undefined|—/)
  })
})
