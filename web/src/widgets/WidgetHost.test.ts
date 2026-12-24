import { createApp, defineComponent, h, nextTick, reactive, watch } from 'vue'
import { expect, it } from 'vitest'
import type { WidgetDefinition, WidgetProps } from './registry'
import WidgetHost from './WidgetHost.vue'

it('nem remonta o widget nem avisa das opções enquanto elas têm o mesmo valor', async () => {
  let calls = 0
  let mounts = 0
  const component = defineComponent({
    props: ['options', 'system'],
    setup(props: { options: Record<string, unknown> }) {
      mounts++
      watch(() => [props.options.conta], () => calls++)
      return () => h('p', String(props.options.conta))
    },
  })
  const state = reactive({ widgetProps: { options: { conta: 'a' }, system: 1 } as unknown as WidgetProps })
  const definition = () => ({ title: 'x', component, css: '' }) as unknown as WidgetDefinition
  const app = createApp({ render: () => h(WidgetHost, { definition: definition(), widgetProps: state.widgetProps }) })
  app.mount(document.body.appendChild(document.createElement('div')))
  const send = async (conta: string, system: number) => {
    state.widgetProps = { options: { conta }, system } as unknown as WidgetProps
    await nextTick()
    await nextTick()
  }
  await send('a', 2)
  await send('a', 3)
  expect(calls).toBe(0)
  await send('b', 4)
  expect(calls).toBe(1)
  expect(mounts).toBe(1)
  app.unmount()
})
