import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { fmt } from '../i18n/format'
import { compileWidget } from './compile'

// Respostas no formato documentado (openGym: /api/token/data; openNutrition: /api/v1/integration/summary).
// Quinta, 17/12/2026, 09:20.
const now = new Date(2026, 11, 17, 9, 20).getTime()
const at = (day: number, hour: number, minute = 0) => new Date(2026, 11, day, hour, minute).getTime()
const workout = (day: number, routineId: string, name: string, change = {}) => ({
  id: `w${day}`, d: `2026-12-${String(day).padStart(2, '0')}`, start: at(day, 19), end: at(day, 20, 4), routineId, name, vol: 6480, prs: [], entries: [], ...change,
})
const routines = [
  { id: 'a', name: 'Peito e tríceps', ex: [{ id: '1', sets: 4 }, { id: '2', sets: 3 }] },
  { id: 'b', name: 'Costas', ex: [{ id: '3', sets: 4 }] },
]
const gym = (change = {}) => ({ unit: 'kg', routines, workouts: [workout(10, 'a', 'Peito e tríceps'), workout(15, 'b', 'Costas')], week: { 2: 'b', 4: 'a' }, dayPlan: {}, ...change })

const request = vi.fn()
let open: Vue.App[] = []
const settle = async () => { for (let i = 0; i < 12; i++) await Promise.resolve(); await Vue.nextTick() }
const reply = (body: unknown, status = 200) => Promise.resolve(new Response(JSON.stringify(body), { status }))

async function mount(id: string, answer: (path: string) => unknown, cols = 2, rows = 2, options: Record<string, unknown> = { conta: 'c1' }) {
  request.mockImplementation((_: string, path: string) => {
    const body = answer(path)
    return body instanceof Error ? Promise.reject(body) : body instanceof Promise ? body : reply(body)
  })
  const result = compileWidget(readFileSync(join(__dirname, `../../../gallery/${id}.widget.vue`), 'utf8'), id)
  if (!result.ok) throw new Error(result.message)
  const props = Vue.reactive({
    size: { cols, rows, width: cols * 126, height: rows * 126 }, system: {}, context: { accounts: { c1: 'http://192.168.0.10:8080' } }, options,
    format: fmt(),
  })
  const root = document.createElement('div')
  const component = new Function('Vue', result.code)(Vue)
  const app = Vue.createApp({ render: () => Vue.h(component, props) })
  app.config.warnHandler = (message) => { throw new Error(message) }
  app.mount(root)
  open.push(app)
  await settle()
  return { root, props, text: () => root.textContent!.replace(/\s+/g, ' ').trim() }
}
const state = (s: unknown) => (path: string) => (path.endsWith('/rev') ? { rev: 1, wid: 'x' } : { state: s, rev: 1, wid: 'x' })

beforeEach(() => {
  vi.useFakeTimers({ now })
  vi.stubGlobal('deskweb', { fetch: request })
})
afterEach(() => {
  open.forEach((app) => app.unmount())
  open = []
  request.mockReset()
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

it.each<[string, object, string[]]>([
  ['plano da semana', {}, ['Peito e tríceps', '2 exercícios, 7 séries', 'quinta']],
  ['troca do dia vence a semana', { dayPlan: { '2026-12-17': 'b' } }, ['Costas', '1 exercício, 4 séries']],
  ['descanso escolhido, com o próximo treino', { dayPlan: { '2026-12-17': 'rest', '2026-12-18': 'a' } }, ['Descanso', 'Amanhã: Peito e tríceps']],
  ['rotina apagada não quebra', { week: { 4: 'sumiu', 5: 'b' } }, ['Descanso', 'Amanhã: Costas']],
  ['duas rotinas no dia', { week: { 4: ['a', 'b'] } }, ['Peito e tríceps + Costas', '3 exercícios, 11 séries']],
  ['sem plano, mostra o último', { week: {} }, ['Nada marcado', 'Último: Costas, há 2 dias']],
  ['fila: a primeira ainda não feita', { week: {}, queue: { ids: ['b', 'a'], since: at(14, 0), startsOn: '2026-12-14' } }, ['Peito e tríceps']],
  ['fila: a sessão marcada para outro dia espera', { week: {}, workouts: [], queue: { ids: ['b', 'a'], since: at(14, 0), startsOn: '2026-12-14' }, dayPlan: { '2026-12-18': 'b' } }, ['Peito e tríceps']],
  ['já treinou', { workouts: [workout(17, 'a', 'Peito e tríceps', { start: at(17, 7), end: at(17, 8, 4), prs: ['1', '2'] })] }, ['Peito e tríceps', 'feito às 08:04', '1 h 04, 6.480 kg, 2 recordes']],
  ['perfil ainda não sincronizado', { vazio: true, routines: undefined, workouts: undefined, week: undefined }, ['Nada marcado']],
])('treino de hoje: %s', async (_, change, expected) => {
  const { text } = await mount('treino-de-hoje', state(gym(change)))
  for (const part of expected) expect(text()).toContain(part)
})

it('treino de hoje largo mostra a última vez da mesma rotina e o placar', async () => {
  const { text } = await mount('treino-de-hoje', state(gym()), 3)
  expect(text()).toContain('1 de 2 na semana')
  expect(text()).toContain('Última vez, há 7 dias1 h 04, 6.480 kg')
})

it('openGym só baixa o documento de novo quando a revisão muda', async () => {
  let rev = 1
  const { text } = await mount('treino-de-hoje', (path) => (path.endsWith('/rev') ? { rev, wid: 'x' } : { state: gym({ week: { 4: rev === 1 ? 'a' : 'b' } }), rev, wid: 'x' }))
  const downloads = () => request.mock.calls.filter(([, path]) => path === '/api/token/data').length
  await vi.advanceTimersByTimeAsync(5 * 60 * 1000)
  expect(downloads()).toBe(1)
  rev = 2
  await vi.advanceTimersByTimeAsync(5 * 60 * 1000)
  expect(downloads()).toBe(2)
  expect(text()).toContain('Costas')
})

it('semana de treino soma as últimas oito semanas', async () => {
  const { root, text } = await mount('semana-de-treino', state(gym({ workouts: [workout(10, 'a', 'A', { vol: 21700 }), workout(15, 'b', 'B', { vol: 11300, prs: ['1'] })] })), 3)
  for (const part of ['última: 21,7 t', '1 de 2', '1 h 04', '11,3 t', '1recorde']) expect(text()).toContain(part)
  expect(root.querySelectorAll('.colunas i')).toHaveLength(8)
})

it('peso usa o openGym, com a meta, ou o openNutrition', async () => {
  const bodyweight = [{ d: '2026-12-17', w: 81.4 }, { d: '2026-10-01', w: 90 }, { d: '2026-11-20', w: 83 }]
  const gymWidget = await mount('peso', state({ unit: 'kg', bodyweight, targetW: 78 }), 3)
  for (const part of ['81,4 kg', '−1,6 kg', 'faltam 3,4 kg para 78', 'hoje']) expect(gymWidget.text()).toContain(part)
  const nutrition = await mount('peso', () => ({ days: [], bodyWeights: [{ date: '2026-12-16', weightKg: 81.4 }] }), 2, 2, { conta: '', contaNutricao: 'c2' })
  expect(request).toHaveBeenLastCalledWith('c2', '/api/v1/integration/summary?from=2026-09-18&to=2026-12-17')
  expect(nutrition.text()).toContain('81,4 kgontem')
  expect((await mount('peso', state({ unit: 'kg', bodyweight: [] }))).text()).toContain('Sem pesagens')
})

const day = (date: string, change = {}) => ({ date, energy: 1480, protein: 96, carbohydrate: 168, fat: 47, fibre: 19, complete: true, targets: { energy: 2400, protein: 150, fibre: 30 }, ...change })
it.each<[string, object[], string[]]>([
  ['contra a meta', [day('2026-12-16'), day('2026-12-17')], ['faltam 920', '1.480', 'de 2.400 kcal', '96 de 150 g', 'Carbo168 g']],
  ['passou da meta', [day('2026-12-17', { energy: 2520 })], ['passou 120']],
  ['alimento sem calorias', [day('2026-12-17', { complete: false })], ['parcial', 'kcal ou mais']],
  ['nada hoje: zero, com a meta de ontem', [day('2026-12-16')], ['faltam 2.400', 'de 2.400 kcal']],
  ['sem meta', [day('2026-12-17', { targets: null })], ['1.480kcal', '96 g']],
])('nutrição: %s', async (_, days, expected) => {
  const { text } = await mount('nutricao', () => ({ days, bodyWeights: [] }))
  expect(request).toHaveBeenCalledWith('c1', '/api/v1/integration/summary?from=2026-12-11&to=2026-12-17')
  for (const part of expected) expect(text()).toContain(part)
})

const iso = (ms: number) => new Date(ms).toISOString()
it.each<[string, object | undefined, string[]]>([
  ['em jejum', { goalHours: 16, startedAt: iso(at(16, 20)), last: null }, ['meta 16 h', '13 h 20', 'faltam 2 h 40', 'desde 20:00', 'até 12:00']],
  ['meta batida', { goalHours: 12, startedAt: iso(at(16, 20)), last: null }, ['meta batida', 'desde 08:00']],
  ['janela aberta', { goalHours: 16, startedAt: null, last: { start: iso(at(16, 11)), end: iso(at(17, 3)) }, window: { opensAt: iso(at(17, 3)), closesAt: iso(at(17, 11)) } }, ['1 h 40', 'para comer', 'último: 16 h', 'fecha às 11:00']],
  ['nunca jejuou', { goalHours: 16, startedAt: null, last: null }, ['sem jejum agora']],
  ['timer desligado', undefined, ['Jejum desligado']],
])('jejum: %s', async (_, fasting, expected) => {
  const { text } = await mount('jejum', () => ({ days: [], bodyWeights: [], fasting }))
  for (const part of expected) expect(text()).toContain(part)
})

it.each(['nutricao', 'jejum', 'treino-de-hoje', 'semana-de-treino', 'peso'])('%s explica conta, token e servidor fora', async (id) => {
  expect((await mount(id, () => ({}), 2, 2, { conta: '' })).text()).toContain('Escolha uma conta')
  expect(request).not.toHaveBeenCalled()
  expect((await mount(id, () => reply({}, 401))).text()).toContain('O token não vale mais')
  expect((await mount(id, () => new Error('rede'))).text()).toContain('O servidor 192.168.0.10 não respondeu')
  expect((await mount(id, () => Object.assign(new Error(), { code: 'account-missing' }))).text()).toContain('Escolha uma conta')
  if (id !== 'nutricao' && id !== 'jejum') expect((await mount(id, state({ unit: 'kg' }))).text()).toContain('Falta permissão')
})

it('sem rede, os últimos números continuam à vista', async () => {
  let down = false
  const { text } = await mount('nutricao', () => (down ? new Error('rede') : { days: [day('2026-12-17')] }))
  down = true
  await vi.advanceTimersByTimeAsync(5 * 60 * 1000)
  expect(text()).toContain('1.480')
  expect(text()).toContain('sem conexão')
})
