import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import type { ProfileFeed } from '../deskweb/types'
import { fmt } from '../i18n/format'
import { compileWidget } from './compile'

const at = (day: number, hour: number, minute = 0) => new Date(2026, 11, day, hour, minute).getTime()
const everywhere = ['perfil', 'por-que-trocou', 'proxima-troca']
/** Segunda, 28/12, 17:40: Trabalho pela regra até as 18h. */
const feed = (change: Partial<ProfileFeed> = {}): ProfileFeed => ({
  list: [
    { id: 'p1', name: 'Trabalho', symbol: 'briefcase', color: 'blue', widgets: everywhere },
    { id: 'p2', name: 'Pessoal', symbol: 'house', color: 'green', widgets: everywhere },
    { id: 'p3', name: 'Viagem', symbol: 'airplane', color: 'orange', widgets: ['cpu'] },
    { id: 'p4', name: 'Painel', symbol: 'star', color: 'gray' },
  ],
  current: 'p1', active: 'p1', desks: true, automatic: true, chosen: false,
  reason: { kind: 'rule', until: at(28, 18), start: 480, end: 1080, weekdays: [2, 3, 4, 5, 6] },
  history: [{ at: at(28, 8), profile: 'p1', from: 'p2', kind: 'rule' }],
  next: [{ at: at(28, 18), profile: 'p2', kind: 'fallback' }, { at: at(29, 8), profile: 'p1', kind: 'rule' }],
  day: [{ at: at(28, 0), profile: 'p2', kind: 'fallback' }, { at: at(28, 8), profile: 'p1', kind: 'rule' }, { at: at(28, 18), profile: 'p2', kind: 'fallback' }],
  ...change,
})

const profile = vi.fn()
let open: Vue.App[] = []
function mount(id: string, profiles: ProfileFeed | undefined, cols = 2, rows = 2, interactive = true) {
  const result = compileWidget(readFileSync(join(__dirname, `../../../gallery/${id}.widget.vue`), 'utf8'), id)
  if (!result.ok) throw new Error(result.message)
  const props = Vue.reactive({
    size: { cols, rows, width: cols * 126, height: rows * 126 }, system: {}, context: { interactive, profiles }, format: fmt(),
    options: Object.fromEntries(result.manifest.options.map((o) => [o.key, o.default])) as Record<string, unknown>,
  })
  const root = document.createElement('div')
  const component = new Function('Vue', result.code)(Vue)
  const app = Vue.createApp({ render: () => Vue.h(component, props) })
  app.config.warnHandler = (message) => { throw new Error(message) }
  app.mount(root)
  open.push(app)
  const buttons = () => [...root.querySelectorAll('button')].map((b) => b.textContent!.trim())
  const click = async (label: string) => {
    const button = [...root.querySelectorAll('button')].find((b) => b.textContent!.trim() === label)
    if (!button) throw new Error(`sem o botão ${label}: ${buttons()}`)
    button.click()
    await Vue.nextTick()
  }
  return { props, click, buttons, text: () => root.textContent!.replace(/\s+/g, ' ').trim() }
}

beforeEach(() => {
  vi.useFakeTimers({ now: at(28, 17, 40) })
  vi.stubGlobal('deskweb', { profile })
})
afterEach(() => {
  open.forEach((app) => app.unmount())
  open = []
  profile.mockReset()
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

it('perfil troca em todas as telas com um clique e não repete o que já vale', async () => {
  const { click, text } = mount('perfil', feed())
  expect(text()).toContain('por regra até 18:00')
  await click('Trabalho')
  expect(profile).not.toHaveBeenCalled()
  await click('Pessoal')
  expect(profile).toHaveBeenCalledWith('switch', { id: 'p2', where: 'all', widget: '' })
})

it('perfil pergunta antes de ir para um que não tem o widget', async () => {
  const { click, buttons, text } = mount('perfil', feed())
  await click('Viagem')
  expect(profile).not.toHaveBeenCalled()
  await click('Cancelar')
  await click('Viagem')
  await click('Levar o widget e trocar')
  expect(profile).toHaveBeenLastCalledWith('switch', { id: 'p3', where: 'all', widget: 'perfil' })
  // Mostra um site nesta tela: não há onde pôr o widget.
  await click('Painel')
  expect(text()).toContain('não mostra widgets nesta tela')
  expect(buttons()).toEqual(['Trocar', 'Cancelar'])
})

it('perfil grande troca só esta tela ou mesa, e a mesa some onde não existe', async () => {
  const { click, props, buttons } = mount('perfil', feed(), 3)
  await click('Esta mesa')
  await click('Trabalho') // o mesmo perfil, agora fixo aqui
  expect(profile).toHaveBeenLastCalledWith('switch', { id: 'p1', where: 'desk', widget: '' })
  props.context.profiles = feed({ desks: false })
  await Vue.nextTick()
  expect(buttons()).not.toContain('Esta mesa')
  await click('Pessoal') // a escolha que sumiu volta para todas
  expect(profile).toHaveBeenLastCalledWith('switch', { id: 'p2', where: 'all', widget: '' })
})

it('perfil mostra só os escolhidos nas opções e, sem interação, nenhum botão', async () => {
  const { props, buttons, text } = mount('perfil', feed())
  props.options.perfis = 'pessoal, Viagem, outro'
  await Vue.nextTick()
  expect(buttons()).toEqual(['Pessoal', 'Viagem'])
  props.context.interactive = false
  await Vue.nextTick()
  expect(buttons()).toEqual([])
  expect(text()).toContain('Trabalho')
})

it('por que trocou: cada motivo tem o seu texto e o seu botão', async () => {
  const { props, click, text } = mount('por-que-trocou', feed())
  const see = async (change: Partial<ProfileFeed>) => {
    props.context.profiles = feed(change)
    await Vue.nextTick()
    return text()
  }
  expect(text()).toContain('às 08:00')
  expect(text()).toContain('Dias úteis, das 08:00 às 18:00.')
  await click('Voltar para Pessoal')
  expect(profile).toHaveBeenLastCalledWith('switch', { id: 'p2', where: 'all' })
  // Aberto depois da troca: sem o perfil anterior, mas a regra diz a hora.
  const late = await see({ history: [] })
  expect(late).toContain('às 08:00')
  expect(late).not.toContain('Voltar')
  const mine = await see({ current: 'p2', active: 'p2', chosen: true, chosenUntil: at(28, 18), reason: { kind: 'manual' }, history: [{ at: at(28, 17, 12), profile: 'p2', from: 'p1', kind: 'manual' }] })
  expect(mine).toContain('Vale até a próxima regra, às 18:00.')
  await click('Voltar à troca automática')
  expect(profile).toHaveBeenLastCalledWith('resume', undefined)
  const meeting = await see({ current: 'p2', active: 'p2', reason: { kind: 'meeting', until: at(28, 18, 30) }, history: [{ at: at(28, 17, 30), profile: 'p2', from: 'p1', kind: 'meeting' }] })
  expect(meeting).toContain('Reunião até 18:30')
  expect(meeting).toContain('Depois volta para Trabalho.')
  expect(await see({ fixed: 'desk' })).toContain('Fixo nesta mesa')
  await click('Seguir o resto da tela')
  expect(profile).toHaveBeenLastCalledWith('follow', undefined)
  expect(await see({ automatic: false, reason: { kind: 'manual' }, history: [] })).toContain('A troca automática está desligada.')
  await click('Abrir Perfis')
  expect(profile).toHaveBeenLastCalledWith('settings', undefined)
})

it('por que trocou, grande: só as trocas de hoje, com o fim da reunião', () => {
  const history: ProfileFeed['history'] = [
    { at: at(27, 20), profile: 'p2', from: 'p1', kind: 'manual' }, { at: at(28, 8), profile: 'p1', from: 'p2', kind: 'rule' },
    { at: at(28, 10), profile: 'p2', from: 'p1', kind: 'meeting' }, { at: at(28, 10, 30), profile: 'p1', from: 'p2', kind: 'rule' },
  ]
  const { text } = mount('por-que-trocou', feed({ history }), 3)
  expect(mount('por-que-trocou', feed({ history, fixed: 'screen' }), 3).text()).toContain('Fixo nesta tela')
  expect(text()).not.toContain('20:00')
  expect(text()).toContain('10:30Trabalhofim da reunião')
})

it('próxima troca conta o tempo, passa para a seguinte e explica quando não há', async () => {
  const { props, click, text } = mount('proxima-troca', feed())
  expect(text()).toContain('em 20 min')
  expect(text()).toContain('Termina a regra de horário')
  vi.setSystemTime(at(28, 18, 1))
  await vi.advanceTimersByTimeAsync(10_000)
  expect(text()).toContain('amanhã')
  expect(text()).toContain('08:00')
  const see = async (change: Partial<ProfileFeed>) => {
    props.context.profiles = feed({ next: [], ...change })
    await Vue.nextTick()
    return text()
  }
  expect(await see({ reason: { kind: 'wifi', ssid: 'Casa' } })).toContain('Ao sair do Wi-Fi Casa')
  expect(await see({ fixed: 'screen' })).toContain('Perfil fixo nesta tela')
  expect(await see({ automatic: false, reason: { kind: 'manual' } })).toContain('Nenhuma troca marcada')
  await click('Abrir Perfis')
  expect(profile).toHaveBeenLastCalledWith('settings', undefined)
})

it('todos os tamanhos aparecem, também num DeskWeb antigo', () => {
  for (const [id, sizes] of [['perfil', [[1, 1], [1, 2], [2, 1], [3, 1], [3, 2]]], ['por-que-trocou', [[2, 1], [3, 1], [3, 2]]], ['proxima-troca', [[2, 1], [3, 1], [3, 2]]]] as const) {
    for (const [cols, rows] of sizes) expect(mount(id, feed(), cols, rows).text()).toMatch(/Trabalho|Pessoal/)
    expect(mount(id, undefined).text()).toContain('Precisa do DeskWeb 0.35')
  }
})
