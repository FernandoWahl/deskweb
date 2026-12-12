// @vitest-environment happy-dom
// Widgets Agenda e Lembretes: o que mostram em cada estado do acesso e com os dados do app.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createFormatter, DEFAULT_FORMAT } from '../i18n/format'
import { compileWidget } from './compile'
import { defaultOptions } from './manifest'

const GALLERY = join(__dirname, '../../../gallery')
const montados: Vue.App[] = []

async function mount(file: string, context: unknown, options: Record<string, unknown> = {}) {
  const result = compileWidget(readFileSync(join(GALLERY, file), 'utf8'), file)
  if (!result.ok) throw new Error(result.message)
  const component = new Function('Vue', result.code)(Vue)
  const el = document.createElement('div')
  document.body.append(el)
  const app = Vue.createApp({
    render: () => Vue.h(component, {
      size: { cols: 3, rows: 3, width: 360, height: 400 },
      options: { ...defaultOptions(result.manifest), ...options },
      system: {},
      context,
      format: createFormatter(DEFAULT_FORMAT),
    }),
  })
  app.mount(el)
  montados.push(app)
  await Vue.nextTick()
  return el
}

const MIN = 60_000
// Relógio fixo às 10h: os testes não dependem da hora em que rodam.
beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'] })
  vi.setSystemTime(new Date(2026, 11, 12, 10, 0))
})
afterEach(() => vi.useRealTimers())
const DIA = 24 * 60 * MIN
const hoje = () => { const d = new Date(); d.setHours(0, 0, 0, 0); return d.getTime() }

const evento = (title: string, start: number, duracao = 30 * MIN, extra: Record<string, unknown> = {}) => ({
  id: title, title, start, end: start + duracao, allDay: false, calendar: 'Trabalho', color: '#ff9f0a', ...extra,
})

describe('widget Agenda', () => {
  afterEach(() => { while (montados.length) montados.pop()!.unmount() })

  it('explica cada estado do acesso', async () => {
    expect((await mount('agenda.widget.vue', {})).textContent).toContain('Atualize o DeskWeb')
    expect((await mount('agenda.widget.vue', { calendar: null })).textContent).toContain('só aparece na página padrão')
    expect((await mount('agenda.widget.vue', { calendar: { access: 'off', events: [] } })).textContent).toContain('Ajustes › Monitoramento')
    expect((await mount('agenda.widget.vue', { calendar: { access: 'pending', events: [] } })).textContent).toContain('pedido de permissão')
    expect((await mount('agenda.widget.vue', { calendar: { access: 'denied', events: [] } })).textContent).toContain('negou')
  })

  it('mostra os próximos eventos, marca o que está acontecendo e esconde os que acabaram', async () => {
    const agora = Date.now()
    const el = await mount('agenda.widget.vue', { calendar: { access: 'granted', events: [
      evento('Já acabou', agora - 2 * 60 * MIN),
      evento('Daily', agora - 5 * MIN),
      evento('Revisão', agora + 20 * MIN),
      evento('Viagem', hoje() + DIA, DIA, { allDay: true }),
      evento('Daqui a 3 dias', hoje() + 3 * DIA + 10 * 60 * MIN),
    ] } })
    const texto = el.textContent!
    expect(texto).not.toContain('Já acabou')
    expect(texto).toContain('Daily')
    expect(texto).toContain('agora')
    expect(texto).toMatch(/em (19|20) min/)
    expect(texto).toContain('Amanhã')
    expect(texto).toContain('dia todo')
    expect(texto).not.toContain('Daqui a 3 dias') // padrão: hoje e amanhã
  })

  it('filtra por calendário e tira os de dia inteiro quando pedido', async () => {
    const agora = Date.now()
    const events = [
      evento('Reunião', agora + 60 * MIN),
      evento('Dentista', agora + 90 * MIN, 30 * MIN, { calendar: 'Casa' }),
      evento('Feriado', hoje(), DIA, { allDay: true }),
    ]
    const el = await mount('agenda.widget.vue', { calendar: { access: 'granted', events } }, { calendarios: 'casa', diaInteiro: false })
    expect(el.textContent).toContain('Dentista')
    expect(el.textContent).not.toContain('Reunião')
    expect(el.textContent).not.toContain('Feriado')
  })

  it('sem eventos diz que a agenda está livre', async () => {
    const el = await mount('agenda.widget.vue', { calendar: { access: 'granted', events: [] } })
    expect(el.textContent).toContain('Nada na agenda')
  })
})

const lembrete = (title: string, extra: Record<string, unknown> = {}) => ({
  id: title, title, due: null, dueTime: false, priority: 0, list: 'Casa', color: '#30d158', ...extra,
})

describe('widget Lembretes', () => {
  afterEach(() => { while (montados.length) montados.pop()!.unmount() })

  it('explica quando está desligado ou negado', async () => {
    expect((await mount('lembretes.widget.vue', { reminders: { access: 'off', items: [] } })).textContent).toContain('Ajustes › Monitoramento')
    expect((await mount('lembretes.widget.vue', { reminders: { access: 'denied', items: [] } })).textContent).toContain('negou')
  })

  it('conta os atrasados e mostra prazo, lista e prioridade', async () => {
    const el = await mount('lembretes.widget.vue', { reminders: { access: 'granted', items: [
      lembrete('Pagar conta', { due: hoje() - DIA }),
      lembrete('Ligar para o banco', { due: hoje() + 15 * 60 * MIN, dueTime: true, priority: 1 }),
      lembrete('Comprar pão'),
    ] } })
    const texto = el.textContent!
    expect(texto).toContain('1 atrasado')
    expect(texto).toContain('ontem')
    expect(texto).toContain('hoje 15:00')
    expect(texto).toContain('!!!')
    expect(texto).toContain('Casa')
    expect(el.querySelectorAll('.lembrete.atrasado')).toHaveLength(1)
  })

  it('"Até hoje" deixa só os atrasados e os de hoje; filtra por lista', async () => {
    const items = [
      lembrete('Hoje', { due: hoje() }),
      lembrete('Semana que vem', { due: hoje() + 7 * DIA }),
      lembrete('Sem prazo'),
      lembrete('Do trabalho', { due: hoje(), list: 'Trabalho' }),
    ]
    const ate = await mount('lembretes.widget.vue', { reminders: { access: 'granted', items } }, { mostrar: 'hoje', listas: 'Casa' })
    expect(ate.textContent).toContain('Hoje')
    expect(ate.textContent).not.toContain('Semana que vem')
    expect(ate.textContent).not.toContain('Sem prazo')
    expect(ate.textContent).not.toContain('Do trabalho')
  })
})
