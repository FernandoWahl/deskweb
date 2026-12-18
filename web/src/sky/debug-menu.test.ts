import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import { isDebugEnabled, parseDebugOverrides, patchSearch, RARE_EVENTS_BY_LANDSCAPE } from './debug'
import { LANDSCAPES } from './landscapes'
import SkyDebugMenu from './SkyDebugMenu.vue'

describe('modo debug e menu colapsável', () => {
  it('ativa automaticamente no navegador (sem ponte ou com installMock version="mock"), e desativa no app real salvo ?debug=1', () => {
    // Sem window.deskweb
    expect(isDebugEnabled('', null)).toBe(true)
    // Com installMock do npm run dev (window.deskweb.version === 'mock')
    expect(isDebugEnabled('', 'mock')).toBe(true)
    expect(isDebugEnabled('?landscape=city', 'mock')).toBe(true)
    expect(isDebugEnabled('?debug=0', 'mock')).toBe(false)

    // Dentro do DeskWeb.app real (version = '0.19.0')
    expect(isDebugEnabled('', '0.19.0')).toBe(false)
    expect(isDebugEnabled('?deskweb_template=sky', '0.19.0')).toBe(false)
    expect(isDebugEnabled('?deskweb_template=sky&debug=1', '0.19.0')).toBe(true)
  })

  it('lê e atualiza overrides de URL sem perder os demais parâmetros', () => {
    const next = patchSearch('?landscape=city&text=0', { landscape: 'lake', weather: 'rain', text: null })
    expect(next).toBe('?landscape=lake&weather=rain')

    expect(parseDebugOverrides('?cpu=80&traffic=0.9&agents=working&moon=180&meteors=often')).toEqual({
      cpu: 80,
      traffic: 0.9,
      agents: 'working',
      moonPhase: 180,
      holiday: 'auto',
      constellations: null,
      eclipse: null,
      shower: null,
      supermoon: false,
      iss: false,
      meteorsOften: true,
      analemma: false,
    })
  })

  it('SkyDebugMenu: colapsa para ver tudo, reabre pelo botão ou tecla D, troca paisagem, informações e simula eventos raros', async () => {
    const search = ref('?landscape=city&at=2026-12-13T21:30')
    const triggeredRare: string[] = []

    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(SkyDebugMenu, {
          search: search.value,
          onUpdateSearch: (next: string) => {
            search.value = next
          },
          onTriggerRare: (kind: string) => {
            triggeredRare.push(kind)
          },
        }),
    })
    app.mount(el)

    // Começa aberto mostrando o painel de controles e todas as paisagens
    expect(el.querySelector('.debug-panel')).not.toBeNull()
    expect(el.querySelectorAll('[data-landscape]')).toHaveLength(LANDSCAPES.length)

    // Na Cidade, oferece simulação de helicóptero e trem entre os eventos raros
    expect(el.querySelector('[data-rare="helicopter"]')).not.toBeNull()
    ;(el.querySelector('[data-rare="helicopter"]') as HTMLButtonElement).click()
    ;(el.querySelector('[data-rare="train"]') as HTMLButtonElement).click()
    expect(triggeredRare).toEqual(['helicopter', 'train'])

    // Troca para Mar -> os botões de eventos raros mudam para Baleia e Barco, mantendo OVNI em todas as paisagens
    ;(el.querySelector('[data-landscape="sea"]') as HTMLButtonElement).click()
    await nextTick()
    expect(search.value).toContain('landscape=sea')
    expect(el.querySelector('[data-rare="whale"]')).not.toBeNull()
    expect(el.querySelector('[data-rare="ufo"]')).not.toBeNull()
    ;(el.querySelector('[data-rare="whale"]') as HTMLButtonElement).click()
    ;(el.querySelector('[data-rare="ufo"]') as HTMLButtonElement).click()
    expect(triggeredRare).toContain('whale')
    expect(triggeredRare).toContain('ufo')

    for (const id of LANDSCAPES) {
      expect(RARE_EVENTS_BY_LANDSCAPE[id].some((e) => e.id === 'ufo')).toBe(true)
    }

    // Seção de atividade do Mac (CPU, Rede, Agentes) aparece em todas as 8 paisagens
    for (const id of LANDSCAPES) {
      ;(el.querySelector(`[data-landscape="${id}"]`) as HTMLButtonElement).click()
      await nextTick()
      const section = el.querySelector('[data-section="mac-sim"]')
      expect(section).not.toBeNull()
      if (id === 'hills') {
        expect(section?.textContent).toContain('CPU (moinho e chaminé)')
      }
    }

    // Seção da Lua: mostra a fase atual e permite definir Cheia (180°)
    const moonSec = el.querySelector('[data-section="moon-sim"]')
    expect(moonSec).not.toBeNull()
    ;(el.querySelector('[data-moon="180"]') as HTMLButtonElement).click()
    await nextTick()
    expect(search.value).toContain('moon=180')
    expect(moonSec?.textContent).toContain('Cheia · 100%')

    // Volta para Cidade e aciona "Só desenho" (esconde os textos)
    ;(el.querySelector('[data-landscape="city"]') as HTMLButtonElement).click()
    await nextTick()
    ;(el.querySelector('[data-action="toggle-all-text"]') as HTMLButtonElement).click()
    await nextTick()
    expect(search.value).toContain('text=0')

    // Colapsa o menu para ver a cena inteira limpa
    ;(el.querySelector('[data-action="collapse"]') as HTMLButtonElement).click()
    await nextTick()
    expect(el.querySelector('.debug-panel')).toBeNull()
    expect(el.querySelector('.debug-toggle')).not.toBeNull()

    // Reabre com a tecla D
    window.dispatchEvent(new KeyboardEvent('keydown', { key: 'd' }))
    await nextTick()
    expect(el.querySelector('.debug-panel')).not.toBeNull()

    app.unmount()
  })

  it('SkyDebugMenu embutido (Lab): sem paisagens nem recolher, eventos raros da paisagem recebida e reset limpa tudo', async () => {
    const search = ref('?at=2026-12-13T21:30&speed=60')
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(SkyDebugMenu, {
          search: search.value,
          embedded: true,
          landscape: 'sea',
          onUpdateSearch: (next: string) => {
            search.value = next
          },
        }),
    })
    app.mount(el)

    expect(el.querySelector('.debug-root.embedded')).not.toBeNull()
    expect(el.querySelectorAll('[data-landscape]')).toHaveLength(0)
    expect(el.querySelector('[data-action="collapse"]')).toBeNull()
    expect(el.querySelector('[data-rare="whale"]')).not.toBeNull()
    expect(el.querySelector('[data-rare="helicopter"]')).toBeNull()

    // A tecla D não recolhe o menu embutido
    window.dispatchEvent(new KeyboardEvent('keydown', { key: 'd' }))
    await nextTick()
    expect(el.querySelector('.debug-panel')).not.toBeNull()

    ;(el.querySelector('.panel-foot button') as HTMLButtonElement).click()
    await nextTick()
    expect(search.value).toBe('')

    app.unmount()
  })
})
