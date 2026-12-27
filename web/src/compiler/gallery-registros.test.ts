import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { fmt } from '../i18n/format'
import { compileWidget } from './compile'

// Os widgets do dia a dia guardam os registros sozinhos, no localStorage: perder ou misturar um registro é o pior defeito deles.
let open: Vue.App[] = []
function mount(id: string, options: Record<string, unknown> = {}, interactive = true, cols = 2) {
  const result = compileWidget(readFileSync(join(__dirname, `../../../gallery/${id}.widget.vue`), 'utf8'), id)
  if (!result.ok) throw new Error(result.message)
  const defaults = Object.fromEntries(result.manifest.options.map((o) => [o.key, o.default]))
  const component = new Function('Vue', result.code)(Vue)
  const props = Vue.reactive({ size: { cols, rows: 2, width: cols * 126, height: 252 }, options: { ...defaults, ...options }, system: {}, context: { interactive }, format: fmt() })
  const root = document.createElement('div')
  const app = Vue.createApp({ render: () => Vue.h(component, props) })
  app.mount(root)
  open.push(app)
  const click = async (label: string) => {
    const button = [...root.querySelectorAll('button')].find((b) => `${b.textContent} ${b.getAttribute('aria-label')}`.includes(label))
    if (!button) throw new Error(`sem o botão ${label}`)
    button.click()
    await Vue.nextTick()
  }
  return { root, props, click, text: () => root.textContent!.replace(/\s+/g, ' ') }
}
const saved = (name: string) => JSON.parse(localStorage.getItem(`deskweb.registros.${name}`) ?? 'null')
const at = async (iso: string) => {
  vi.setSystemTime(new Date(iso))
  await vi.advanceTimersByTimeAsync(5000)
}

beforeEach(() => {
  localStorage.clear()
  vi.useFakeTimers({ now: new Date('2026-12-28T10:00:00') }) // segunda-feira
})
afterEach(() => {
  open.forEach((app) => app.unmount())
  open = []
  vi.useRealTimers()
  vi.unstubAllGlobals()
})

it('água soma, desfaz, continua depois de remontar e zera no dia seguinte sem apagar o anterior', async () => {
  const first = mount('agua')
  await first.click('+500')
  await first.click('+200')
  await first.click('Desfazer')
  expect(first.text()).toContain('500ml')
  open.pop()!.unmount()
  const again = mount('agua')
  expect(again.text()).toContain('25%')
  await at('2026-12-29T00:00:01')
  expect(again.text()).toContain('Meta de 2.000 ml')
  await again.click('+200')
  expect(Object.keys(saved('agua'))).toEqual(['2026-12-28', '2026-12-29'])
})

it('duas telas somam no mesmo registro, sem uma apagar o clique da outra', async () => {
  const [a, b] = [mount('cafe'), mount('cafe')]
  await a.click('+1 café')
  await b.click('+1 café')
  await vi.advanceTimersByTimeAsync(5000)
  expect(a.text()).toContain('2 de 4')
  expect(b.text()).toContain('2 de 4')
})

it('café avisa quanto passou do limite', async () => {
  const { click, text } = mount('cafe', { limite: 1 })
  await click('+1 café')
  await click('+1 café')
  expect(text()).toContain('1 acima do seu limite')
})

it('registro ilegível ganha cópia antes de ser trocado, e a falta de espaço aparece sem mudar a conta', async () => {
  localStorage.setItem('deskweb.registros.agua', '{quebrado')
  const { click, text } = mount('agua')
  await click('+200')
  expect(localStorage.getItem('deskweb.registros.agua.danificado')).toBe('{quebrado')
  const real = localStorage
  vi.stubGlobal('localStorage', { getItem: (key: string) => real.getItem(key), setItem: () => { throw new Error('cheio') } })
  await click('+200')
  expect(text()).toContain('200ml')
  expect(text()).toContain('Sem espaço para guardar')
})

it('contador separa por nome e recupera o antigo quando o nome volta', async () => {
  const { props, click, text } = mount('contador')
  await click('+1')
  props.options.nome = 'Páginas'
  await Vue.nextTick()
  expect(text()).toContain('0 de 3')
  props.options.nome = 'frutas'
  await Vue.nextTick()
  expect(text()).toContain('1 de 3')
})

it('remédios destacam a dose atrasada, e mudar o horário não desmarca a de hoje', async () => {
  const { root, props, click, text } = mount('remedios')
  expect(text()).toContain('atrasado, 08:00')
  await click('Vitamina D')
  expect(text()).toContain('tomado às 10:00')
  props.options.hora1 = '09:00'
  await Vue.nextTick()
  expect(text()).toContain('1 de 3')
  expect(root.querySelectorAll('.atrasada')).toHaveLength(0)
})

it('pausas contam desde a última e só no horário', async () => {
  const { click, text } = mount('pausas')
  expect(text()).toContain('Hora de levantar') // 60 min desde as 09:00
  await click('Levantei')
  await at('2026-12-28T10:20:00')
  expect(text()).toContain('20 min')
  await at('2026-12-28T19:00:00')
  expect(text()).toContain('Fora do horário')
})

it('a folga não quebra a sequência do hábito, e um dia esquecido quebra', async () => {
  localStorage.setItem('deskweb.registros.habitos', JSON.stringify({
    '2026-12-23': ['Ler'], '2026-12-24': ['Ler', 'Inglês'], '2026-12-25': ['Inglês'], '2026-12-26': ['Ler'], '2026-12-27': ['Ler'],
  }))
  const { click, text } = mount('habitos', { habito1: 'Ler', habito2: 'Inglês', dias2: 'uteis', habito3: '', habito4: '' }, true, 3)
  expect(text()).toContain('Ler2 dias seguidos')
  expect(text()).toContain('Inglês2 dias úteis seguidos') // quinta e sexta; sábado e domingo são folga
  await click('Inglês')
  expect(text()).toContain('3 dias úteis seguidos')
})

it('fora do modo interação não há botão de somar', () => {
  for (const id of ['agua', 'cafe', 'contador', 'pausas']) expect(mount(id, {}, false).root.querySelectorAll('button')).toHaveLength(0)
})
