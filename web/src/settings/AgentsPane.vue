<script setup lang="ts">
// Os mesmos blocos de AgentsPane.swift.
import { t } from '../i18n/messages'
import AgentsConnection from './AgentsConnection.vue'
import { useAgents } from './agents'
import { forgetAgents, removeCards, setAgentHooks } from './app'
import { ago } from './gallery'
import SettingRow from './SettingRow.vue'

const CODING = [
  { id: 'claude', name: 'Claude Code', help: 'Avisa quando começa, espera você e termina.', done: 'Hooks instalados. Valem para as sessões do Claude Code abertas daqui em diante.' },
  { id: 'codex', name: 'Codex', help: 'Avisa só quando termina.', done: 'Notify configurado. Vale para as sessões do Codex abertas daqui em diante.' },
  { id: 'cursor', name: 'Cursor', help: 'Avisa quando começa, usa ferramentas e termina, no editor e no cursor-agent.', done: 'Hooks instalados. Valem para as conversas do Cursor abertas daqui em diante.' },
  { id: 'agy', name: 'Antigravity (agy)', help: 'Avisa quando começa, usa ferramentas e termina.', done: 'Hooks instalados. Valem para as sessões do agy abertas daqui em diante.' },
] as const
const NAMES: Record<string, string> = { claude: 'Claude Code', codex: 'Codex', cursor: 'Cursor', agy: 'Antigravity' }
const STATES: Record<string, string> = { working: 'Trabalhando', waiting: 'Esperando você', done: 'Terminou', error: 'Erro', idle: 'Parada' }
const FORGET = [[10, '10 min'], [30, '30 min'], [60, '1 hora'], [240, '4 horas']] as const
const SHOWN = 8

const agents = useAgents()
const { view, message, settings, address, run, change, copy } = agents
const since = (time: number) => ago(Math.min(time, Date.now()))

/** Põe um aviso de teste na mesa, para adaptar em scripts, na CI e no n8n. */
const example = () => `Invoke-RestMethod -Method Post -Uri ${address.value}/v1/cards -Headers @{ Authorization = 'Bearer ${settings.value.token}' } -ContentType 'application/json' -Body '{"id":"teste","title":"Build ok","text":"DeskWeb","level":"ok","source":"script","ttl":600}'`
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Veja na mesa o que seus agentes de IA estão fazendo e quem espera você. Os widgets Agentes, Resumo dos agentes e Avisos na mesa estão na Galeria.') }}</p>
    <template v-if="view">
      <AgentsConnection :agents="agents" />
      <template v-if="settings.enabled">
        <section>
          <div class="head">
            <h3>{{ t('Agora') }}</h3>
            <button type="button" :disabled="!view.sessions.length" @click="run(forgetAgents())">{{ t('Esquecer todas') }}</button>
          </div>
          <div class="card list">
            <div v-if="!view.sessions.length" class="none">
              <strong>{{ t('Nenhum agente trabalhando') }}</strong>
              <small>{{ t('Abra um agente conectado e a sessão aparece aqui e no widget Agentes.') }}</small>
            </div>
            <div v-for="session in view.sessions.slice(0, SHOWN)" :key="session.id" class="item">
              <span class="state"><span class="dot" :class="session.state" aria-hidden="true" />{{ t(STATES[session.state] ?? session.state) }}</span>
              <span class="what">
                <strong>{{ session.project }}</strong> <span class="dim">{{ NAMES[session.source] ?? session.source }}</span>
                <small v-if="session.detail">{{ session.detail }}</small>
              </span>
              <small>{{ since(session.since) }}</small>
            </div>
            <small v-if="view.sessions.length > SHOWN">{{ t('Mais {count}', { count: view.sessions.length - SHOWN }) }}</small>
            <SettingRow for="agents-forget" :title="t('Esquecer sessões terminadas depois de')">
              <select id="agents-forget" :value="settings.forgetAfterMinutes" @change="change({ forgetAfterMinutes: Number(($event.target as HTMLSelectElement).value) })">
                <option v-for="[minutes, label] in FORGET" :key="minutes" :value="minutes">{{ t(label) }}</option>
              </select>
            </SettingRow>
          </div>
        </section>

        <section>
          <h3>{{ t('De onde vêm as sessões') }}</h3>
          <div class="card list">
            <SettingRow v-for="agent in CODING" :key="agent.id" :title="agent.name" :help="t(agent.help)">
              <span v-if="view.installed[agent.id]" class="controls">
                <span class="badge on">{{ t('Conectado') }}</span>
                <button type="button" :aria-label="t('Remover {name}', { name: agent.name })" @click="run(setAgentHooks(agent.id, false), 'Avisos do DeskWeb removidos.')">{{ t('Remover') }}</button>
              </span>
              <button v-else type="button" :data-install="agent.id" :aria-label="t('Conectar {name}', { name: agent.name })" @click="run(setAgentHooks(agent.id, true), agent.done)">{{ t('Conectar') }}</button>
            </SettingRow>
            <details>
              <summary>{{ t('Arquivos que o DeskWeb altera') }}</summary>
              <small>{{ t('Conectar acrescenta os avisos do DeskWeb ao arquivo do agente e guarda uma cópia ao lado.') }}</small>
              <small class="files">Claude Code: ~/.claude/settings.json<br />Codex: ~/.codex/config.toml<br />Cursor: ~/.cursor/hooks.json<br />Antigravity: ~/.gemini/config/hooks.json</small>
            </details>
          </div>
          <small class="note">{{ t('Outro agente ou script pode mandar o próprio formato para /v1/agents/events. Veja a API em docs/API.md.') }}</small>
        </section>

        <section>
          <div class="head">
            <h3>{{ t('Avisos na mesa') }}</h3>
            <button type="button" :disabled="!view.cards.length" @click="run(removeCards())">{{ t('Limpar') }}</button>
          </div>
          <div class="card list">
            <div v-for="card in view.cards.slice(0, SHOWN)" :key="card.id" class="item">
              <span class="what"><strong>{{ card.title }}</strong> <span class="dim">{{ card.source }}</span></span>
              <small>{{ since(card.updated) }}</small>
              <button type="button" class="icon" :aria-label="t('Tirar da mesa')" :title="t('Tirar da mesa')" @click="run(removeCards(card.id))">{{ '\uE711' }}</button>
            </div>
            <small v-if="view.cards.length > SHOWN">{{ t('Mais {count}', { count: view.cards.length - SHOWN }) }}</small>
            <SettingRow :title="t('Receber de scripts, da CI e do n8n')" :help="t('O exemplo põe um aviso de teste na mesa. A cópia leva o token: trate como senha.')">
              <button type="button" @click="copy(example())">{{ t('Copiar exemplo') }}</button>
            </SettingRow>
          </div>
        </section>
      </template>
    </template>
    <p v-if="message" class="toast" role="status">{{ message }}</p>
  </div>
</template>

<style scoped>
.head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
.head h3 { margin: 0; }
.controls { flex: none; display: flex; align-items: center; gap: 8px; }
.none { padding: 20px; text-align: center; }
.item { display: flex; align-items: center; gap: 12px; }
.item > small { flex: none; }
.item .icon { padding: 5px; border-color: transparent; background: none; font-size: 12px; }
.state { flex: none; display: flex; align-items: center; gap: 7px; width: 130px; }
.what { flex: 1 1 0; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.what small { overflow: hidden; text-overflow: ellipsis; }
.dim { color: var(--dim); }
.dot { flex: none; width: 8px; height: 8px; border-radius: 50%; background: var(--dim); }
.dot.working { background: var(--accent); }
.dot.waiting { background: #f7a93b; }
.dot.done { background: var(--good); }
.dot.error { background: var(--bad); }
.files { margin-top: 6px; user-select: text; }
</style>
