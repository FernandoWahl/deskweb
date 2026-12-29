// O que Agentes e MCP têm em comum: os dados, que se atualizam sozinhos, e as ações. Tudo vale na hora, sem Salvar.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import { readAgents, saveAgents, type AgentsView, type AgentSettings } from './app'

export function useAgents() {
  const view = ref<AgentsView>()
  const message = ref('')
  const settings = computed(() => view.value!.settings)
  const address = computed(() => `http://127.0.0.1:${settings.value.port}`)
  const maskedToken = computed(() => `${settings.value.token.slice(0, 3)}${'•'.repeat(12)}${settings.value.token.slice(-4)}`)

  async function run(action: Promise<AgentsView>, done = '', values: Record<string, string> = {}) {
    try {
      view.value = await action
      message.value = done && t(done, values)
    } catch (reason) {
      message.value = t('Não deu certo: {error}', { error: String(reason) })
    }
  }
  const change = (edit: Partial<AgentSettings>) => run(saveAgents({ ...settings.value, ...edit }))

  /** O interruptor volta sozinho se não gravar. */
  async function flip(event: Event, key: 'enabled' | 'allowCards' | 'allowWidgets' | 'allowScreens') {
    const input = event.target as HTMLInputElement
    await change({ [key]: input.checked })
    input.checked = settings.value[key]
  }

  async function copy(text: string) {
    try {
      await navigator.clipboard.writeText(text)
      message.value = t('Copiado.')
    } catch (reason) {
      message.value = t('Não deu certo: {error}', { error: String(reason) })
    }
  }

  async function refresh() {
    try {
      view.value = await readAgents()
    } catch (reason) {
      message.value = String(reason)
    }
  }
  let timer: ReturnType<typeof setInterval> | undefined
  onMounted(async () => {
    await refresh()
    timer = setInterval(() => {
      if (!document.hidden) void refresh()
    }, 2000)
  })
  onBeforeUnmount(() => clearInterval(timer))

  return { view, message, settings, address, maskedToken, run, change, flip, copy }
}

export type Agents = ReturnType<typeof useAgents>
