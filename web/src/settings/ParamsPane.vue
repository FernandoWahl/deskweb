<script setup lang="ts">
import { computed } from 'vue'
import { t } from '../i18n/messages'
import CodeBlock from './CodeBlock.vue'
import type { Model } from './model'
import { SECTIONS, type ParamSection } from './params'

const props = defineProps<{ model: Model }>()
const enabled = computed(() => props.model.draft.value!.metrics.groups)

const CODE = `window.deskweb
// { version, platform, interactive,
//   screen:   { id, name, index },
//   settings: { opacity, clock, seconds, date, context },
//   system:   { cpu, memory, network, disk, power, system } }

addEventListener('deskweb:change', (e) => {
  // ${t('ajuste salvo, idioma ou clima')}
})

addEventListener('deskweb:system', (e) => {
  // ${t('novas métricas a cada intervalo (só os grupos ligados)')}
  cpu.textContent = e.detail.cpu?.usage + '%'
})`

const isOff = (section: ParamSection) => !!section.group && !enabled.value.includes(section.group)
</script>

<template>
  <div class="stack params">
    <p class="intro">{{ t('Toda página aberta pelo DeskWeb recebe estes dados de duas formas: na URL, com o valor do momento do carregamento, e no JavaScript, ao vivo. Grupos de monitoramento desligados não são enviados.') }}</p>

    <section>
      <h3>{{ t('JavaScript, ao vivo') }}</h3>
      <CodeBlock :code="CODE" />
    </section>

    <section v-for="section in SECTIONS" :key="section.title">
      <h3>
        <span class="icon" aria-hidden="true">{{ section.icon }}</span>{{ t(section.title) }}
        <span v-if="isOff(section)" class="badge">{{ t('desligado') }}</span>
      </h3>
      <div class="card list">
        <div v-for="param in section.params" :key="param.path" class="param">
          <div>
            <code :class="{ url: param.url }">{{ param.url ?? t('só no JavaScript') }}</code>
            <code class="path">{{ param.path }}</code>
          </div>
          <code class="example" :title="param.example">{{ param.example }}</code>
          <div>{{ t(param.detail) }}</div>
        </div>
      </div>
    </section>

    <p class="intro">{{ t('Na URL: listas viram valores separados por vírgula, verdadeiro/falso viram 1/0. Listas de objetos (volumes) só no JavaScript. A query e o #fragmento originais são mantidos.') }}</p>
  </div>
</template>

<style scoped>
.params { user-select: text; }
h3 { display: flex; align-items: center; gap: 8px; }
.param { display: grid; grid-template-columns: minmax(0, 5fr) minmax(0, 3fr) minmax(0, 5fr); gap: 14px; padding: 8px 16px; }
code { display: block; color: var(--dim); font: 12.5px/1.5 'Cascadia Mono', Consolas, monospace; overflow-wrap: anywhere; }
.url { color: var(--accent); }
.path { font-size: 11px; }
.example { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
</style>
