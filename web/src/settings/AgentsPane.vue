<script setup lang="ts">
// Os mesmos blocos de AgentsPane.swift. Tudo vale na hora, sem Salvar.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import { forgetAgents, newAgentToken, readAgents, removeCards, saveAgents, setAgentHooks, type AgentsView, type AgentSettings } from './app'
import SettingRow from './SettingRow.vue'

const CODING = [
  { id: 'claude', name: 'Claude Code', install: 'Instalar hooks', help: 'Acrescenta hooks ao ~/.claude/settings.json (com backup ao lado) para avisar início, espera e fim de cada sessão.', done: 'Hooks instalados. Valem para as sessões do Claude Code abertas daqui em diante.' },
  { id: 'codex', name: 'Codex', install: 'Configurar notify', help: 'Acrescenta notify ao ~/.codex/config.toml (com backup ao lado) para avisar quando termina a vez.', done: 'Notify configurado. Vale para as sessões do Codex abertas daqui em diante.' },
  { id: 'cursor', name: 'Cursor', install: 'Instalar hooks', help: 'Acrescenta hooks ao ~/.cursor/hooks.json (com backup ao lado) para avisar início, ferramentas e fim de cada conversa, no editor e no cursor-agent.', done: 'Hooks instalados. Valem para as conversas do Cursor abertas daqui em diante.' },
  { id: 'agy', name: 'Antigravity (agy)', install: 'Instalar hooks', help: 'Acrescenta o grupo deskweb ao ~/.gemini/config/hooks.json (com backup ao lado) para avisar quando o agy começa, usa ferramentas e termina a vez.', done: 'Hooks instalados. Valem para as sessões do agy abertas daqui em diante.' },
] as const
const FORGET = [[10, '10 min'], [30, '30 min'], [60, '1 hora'], [240, '4 horas']] as const
const SHOWN = 8

const view = ref<AgentsView>()
const message = ref('')
const port = ref('')
const showToken = ref(false)
const settings = computed(() => view.value!.settings)
const address = computed(() => `http://127.0.0.1:${settings.value.port}`)
const token = computed(() => {
  const text = settings.value.token
  return showToken.value ? text : `${text.slice(0, 3)}${'•'.repeat(12)}${text.slice(-4)}`
})
const mcpCommand = computed(() => `claude mcp add --transport http --scope user deskweb ${address.value}/mcp --header "Authorization: Bearer ${settings.value.token}"`)

async function run(action: Promise<AgentsView>, done = '') {
  try {
    view.value = await action
    message.value = done && t(done)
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

async function applyPort() {
  const number = Number(port.value)
  if (!Number.isInteger(number) || number < 1024 || number > 65535) {
    message.value = t('Porta inválida: use um número de 1024 a 65535.')
  } else {
    await change({ port: number })
  }
  port.value = String(settings.value.port)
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
  if (view.value) port.value = String(settings.value.port)
  timer = setInterval(() => {
    if (!document.hidden) void refresh()
  }, 2000)
})
onBeforeUnmount(() => clearInterval(timer))
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Mostre na mesa o que os seus agentes de IA estão fazendo, receba cards de scripts, do n8n e da CI, e deixe um agente mexer na mesa pelo MCP. Os widgets Agentes, Resumo dos agentes e Avisos na mesa estão na galeria.') }}</p>
    <template v-if="view">
      <section>
        <h3>{{ t('Conexão local') }}</h3>
        <div class="card list">
          <SettingRow for="agents-on" :title="t('Receber agentes e cards')" :help="t('Só neste computador (127.0.0.1). Desligado, nada escuta na rede.')">
            <input id="agents-on" type="checkbox" role="switch" :checked="settings.enabled" @change="flip($event, 'enabled')" />
          </SettingRow>
          <template v-if="settings.enabled">
            <SettingRow :title="t('Situação')">
              <span v-if="view.status.running" class="badge on">{{ t('Ouvindo na porta {port}', { port: settings.port }) }}</span>
              <span v-else class="error" role="alert">{{ view.status.error || t('Desligado') }}</span>
            </SettingRow>
            <SettingRow :title="t('Endereço')">
              <span class="controls"><code>{{ address }}</code><button type="button" @click="copy(address)">{{ t('Copiar') }}</button></span>
            </SettingRow>
            <SettingRow for="agents-port" :title="t('Porta')" :help="t('De 1024 a 65535. Mudar reinicia a conexão e quem usa a porta antiga perde o acesso.')">
              <form class="controls" @submit.prevent="applyPort">
                <input id="agents-port" v-model="port" type="text" inputmode="numeric" maxlength="5" />
                <button type="submit" :disabled="port === String(settings.port)">{{ t('Aplicar') }}</button>
              </form>
            </SettingRow>
            <SettingRow :title="t('Token')" :help="t('Vai no cabeçalho Authorization: Bearer. Gerar outro desconecta quem usa o antigo (os hooks se atualizam sozinhos).')">
              <span class="controls wrap">
                <code>{{ token }}</code>
                <button type="button" @click="showToken = !showToken">{{ showToken ? t('Ocultar') : t('Mostrar') }}</button>
                <button type="button" @click="copy(settings.token)">{{ t('Copiar') }}</button>
                <button type="button" @click="run(newAgentToken())">{{ t('Gerar outro') }}</button>
              </span>
            </SettingRow>
          </template>
        </div>
      </section>

      <template v-if="settings.enabled">
        <section>
          <h3>{{ t('Agentes de código') }}</h3>
          <div class="card list">
            <SettingRow v-for="agent in CODING" :key="agent.id" :title="agent.name" :help="t(agent.help)">
              <span v-if="view.installed[agent.id]" class="controls">
                <span class="badge on">{{ t('Instalado') }}</span>
                <button type="button" @click="run(setAgentHooks(agent.id, false), 'Avisos do DeskWeb removidos.')">{{ t('Remover') }}</button>
              </span>
              <button v-else type="button" :data-install="agent.id" @click="run(setAgentHooks(agent.id, true), agent.done)">{{ t(agent.install) }}</button>
            </SettingRow>
            <SettingRow for="agents-forget" :title="t('Esquecer sessões terminadas depois de')">
              <select id="agents-forget" :value="settings.forgetAfterMinutes" @change="change({ forgetAfterMinutes: Number(($event.target as HTMLSelectElement).value) })">
                <option v-for="[minutes, label] in FORGET" :key="minutes" :value="minutes">{{ t(label) }}</option>
              </select>
            </SettingRow>
          </div>
          <small class="note">{{ t('Outro agente ou script pode mandar o próprio formato para /v1/agents/events. Veja a API em docs/API.md.') }}</small>
        </section>

        <section>
          <h3>{{ t('MCP: agentes mexem na mesa') }}</h3>
          <div class="card list">
            <SettingRow :title="t('Adicionar ao Claude Code')" :help="t('Rode no Terminal. O comando já leva o token.')">
              <button type="button" @click="copy(mcpCommand)">{{ t('Copiar comando') }}</button>
            </SettingRow>
            <SettingRow :title="t('Outros clientes')" :help="t('Cursor, Claude Desktop e outros: transporte HTTP no endereço abaixo, com o cabeçalho Authorization: Bearer <token>.')">
              <span class="controls"><code>{{ address }}/mcp</code><button type="button" @click="copy(`${address}/mcp`)">{{ t('Copiar') }}</button></span>
            </SettingRow>
            <SettingRow for="allow-cards" :title="t('Pôr cards na mesa')">
              <input id="allow-cards" type="checkbox" role="switch" :checked="settings.allowCards" @change="flip($event, 'allowCards')" />
            </SettingRow>
            <SettingRow for="allow-widgets" :title="t('Criar, editar e pôr widgets nas telas')" :help="t('Cada mudança gera um aviso no widget Avisos na mesa.')">
              <input id="allow-widgets" type="checkbox" role="switch" :checked="settings.allowWidgets" @change="flip($event, 'allowWidgets')" />
            </SettingRow>
            <SettingRow for="allow-screens" :title="t('Trocar a URL das telas e o perfil')">
              <input id="allow-screens" type="checkbox" role="switch" :checked="settings.allowScreens" @change="flip($event, 'allowScreens')" />
            </SettingRow>
          </div>
        </section>

        <section>
          <h3>{{ t('Agora na mesa') }}</h3>
          <div class="card list">
            <SettingRow :title="t('Sessões de agentes')">
              <span class="controls">{{ view.sessions.length }}<button type="button" :disabled="!view.sessions.length" @click="run(forgetAgents())">{{ t('Esquecer todas') }}</button></span>
            </SettingRow>
            <div v-for="session in view.sessions.slice(0, SHOWN)" :key="session.id" class="item">
              <span class="dot" :class="session.state" aria-hidden="true" />
              <strong>{{ session.project }}</strong>
              <small>{{ session.source }}</small>
              <small class="detail">{{ session.detail }}</small>
            </div>
            <SettingRow :title="t('Avisos na mesa')">
              <span class="controls">{{ view.cards.length }}<button type="button" :disabled="!view.cards.length" @click="run(removeCards())">{{ t('Limpar') }}</button></span>
            </SettingRow>
            <div v-for="card in view.cards.slice(0, SHOWN)" :key="card.id" class="item">
              <strong class="detail">{{ card.title }}</strong>
              <small>{{ card.source }}</small>
              <button type="button" class="icon" :aria-label="t('Tirar da mesa')" :title="t('Tirar da mesa')" @click="run(removeCards(card.id))">{{ '\uE711' }}</button>
            </div>
          </div>
        </section>
      </template>
    </template>
    <p v-if="message" class="message" role="status">{{ message }}</p>
  </div>
</template>

<style scoped>
.controls { flex: none; display: flex; align-items: center; gap: 8px; }
.wrap { flex-wrap: wrap; flex: 0 1 auto; justify-content: flex-end; }
code { font: 13px Consolas, monospace; user-select: text; }
#agents-port { width: 74px; }
.item { display: flex; align-items: center; gap: 8px; }
.item small { flex: none; }
.item .detail { flex: 1 1 0; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.item .icon { margin-left: auto; padding: 5px; border-color: transparent; background: none; font-size: 12px; }
.dot { flex: none; width: 8px; height: 8px; border-radius: 50%; background: var(--dim); }
.dot.working { background: var(--accent); }
.dot.waiting { background: #f7a93b; }
.dot.done { background: var(--good); }
.dot.error, .error { color: var(--bad); }
.dot.error { background: var(--bad); }
.message { position: sticky; bottom: 0; margin: 0; padding: 10px 16px; border: 1px solid var(--line); border-radius: 8px; background: var(--card); }
</style>
