<script setup lang="ts">
// Os mesmos blocos de MCPPane.swift.
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import AgentsConnection from './AgentsConnection.vue'
import { useAgents } from './agents'

const PERMISSIONS = [
  { title: 'Ver a mesa', help: 'Telas, perfis, widgets, sessões e avisos.', tools: 'get_desk' },
  { title: 'Fazer backup', help: 'Na pasta que você disser ou na de Backup › Automático. As contas ficam de fora.', tools: 'create_backup' },
  { title: 'Pôr avisos na mesa', help: 'Criar, atualizar e tirar avisos, e esperar sua resposta nos que têm botões.', tools: 'post_card, remove_card, wait_for_answer', key: 'allowCards' },
  { title: 'Mexer nos widgets', help: 'Criar, editar, apagar, pôr nas telas, mudar de lugar e ver uma foto de como ficou.', tools: 'get_widget_guide, read_widget, save_widget, add_widget_to_screen, remove_widget_from_screen, update_widget_on_screen, delete_widget, take_screenshot', key: 'allowWidgets' },
  { title: 'Trocar telas e perfil', help: 'Mudar a página de uma tela e o perfil ativo.', tools: 'set_screen_url, activate_profile', key: 'allowScreens' },
] as const

const agents = useAgents()
const { view, message, settings, address, maskedToken, flip, copy } = agents
const client = ref<'claude' | 'others'>('claude')

const snippet = computed(() =>
  client.value === 'claude'
    ? `claude mcp add --transport http --scope user deskweb ${address.value}/mcp --header "Authorization: Bearer ${settings.value.token}"`
    : JSON.stringify({ mcpServers: { deskweb: { url: `${address.value}/mcp`, headers: { Authorization: `Bearer ${settings.value.token}` } } } }, null, 2),
)
/** Na tela o token fica escondido; a cópia leva o de verdade. */
const shown = computed(() => snippet.value.replace(settings.value.token, maskedToken.value))
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Deixe um agente de IA mexer na sua mesa: criar widgets, pôr avisos, trocar o perfil e fazer backup.') }}</p>
    <template v-if="view">
      <AgentsConnection :agents="agents" />
      <template v-if="settings.enabled">
        <section>
          <div class="head">
            <h3>{{ t('Conectar um agente') }}</h3>
            <div class="tabs" role="tablist">
              <button type="button" role="tab" :aria-selected="client === 'claude'" @click="client = 'claude'">Claude Code</button>
              <button type="button" role="tab" :aria-selected="client === 'others'" @click="client = 'others'">{{ t('Cursor e outros') }}</button>
            </div>
          </div>
          <div class="card connect">
            <span v-if="client === 'claude'">{{ t('Cole no Terminal e abra uma sessão nova do Claude Code.') }}</span>
            <span v-else>{{ t('No Cursor, cole em ~/.cursor/mcp.json. Se o arquivo já tiver servidores, junte só a parte deskweb. Outros clientes usam o mesmo endereço e cabeçalho, com transporte HTTP.') }}</span>
            <div class="snippet">
              <pre>{{ shown }}</pre>
              <button type="button" @click="copy(snippet)">{{ client === 'claude' ? t('Copiar comando') : t('Copiar configuração') }}</button>
            </div>
            <small>{{ t('A cópia já leva o token. Trate como senha.') }}</small>
          </div>
        </section>

        <section>
          <h3>{{ t('O que o agente pode fazer') }}</h3>
          <div class="card list">
            <div v-for="item in PERMISSIONS" :key="item.title" class="row">
              <div class="label">
                <component :is="'key' in item ? 'label' : 'span'" :for="'key' in item ? item.key : undefined">{{ t(item.title) }}</component>
                <small>{{ t(item.help) }}</small>
                <small class="tools">{{ item.tools }}</small>
              </div>
              <input v-if="'key' in item" :id="item.key" type="checkbox" role="switch" :checked="settings[item.key]" @change="flip($event, item.key)" />
              <small v-else>{{ t('Sempre') }}</small>
            </div>
          </div>
          <small class="note">{{ t('Cada mudança feita por um agente vira um aviso na mesa por 10 minutos.') }}</small>
        </section>
      </template>
    </template>
    <p v-if="message" class="toast" role="status">{{ message }}</p>
  </div>
</template>

<style scoped>
.head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
.head h3 { margin: 0; }
.connect { display: grid; gap: 10px; padding: 14px 16px; }
.snippet { display: flex; align-items: center; gap: 12px; }
.snippet pre { flex: 1; min-width: 0; margin: 0; padding: 10px 12px; border-radius: 6px; background: var(--bg); font: 12px/1.5 Consolas, monospace; white-space: pre-wrap; overflow-wrap: anywhere; user-select: text; }
.snippet button { flex: none; }
.tools { margin-top: 3px; font: 11px/1.5 Consolas, monospace; user-select: text; overflow-wrap: anywhere; }
</style>
