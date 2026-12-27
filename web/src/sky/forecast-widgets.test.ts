import { afterEach, expect, it, vi } from 'vitest'
import { createApp, nextTick, ref, type App } from 'vue'
import type { DeskContext } from '../deskweb/types'
import { mockWeather } from '../deskweb/mockContext'

const context = ref<Partial<DeskContext> | null>({ interactive: true })
vi.mock('../deskweb/useDeskweb', () => ({ useDeskweb: () => ({ context, system: ref({}) }) }))
const { default: SkyScene } = await import('./SkyScene.vue')

let app: App | undefined
afterEach(() => app?.unmount())

it('esconde os widgets só enquanto a previsão de 7 dias está aberta', async () => {
  const root = document.body.appendChild(document.createElement('div'))
  const weather = { snapshot: mockWeather(), forced: false }
  app = createApp(SkyScene, {
    location: { lat: -23.5, lon: -46.6, city: 'São Paulo' }, simulation: { start: null, speed: 1 }, weather, forecastTimeline: true,
  } as never)
  app.mount(root)
  await nextTick()
  const button = () => [...root.querySelectorAll('button')].find((b) => /previsão/i.test(b.textContent ?? ''))!
  const hidden = () => document.documentElement.classList.contains('deskweb-forecast-open')

  button().click()
  await nextTick()
  expect(hidden()).toBe(true)
  button().click()
  await nextTick()
  expect(hidden()).toBe(false)

  // Sair do modo interação com a régua aberta também devolve os widgets.
  button().click()
  await nextTick()
  context.value = { interactive: false }
  await nextTick()
  await nextTick()
  expect(hidden()).toBe(false)
})
