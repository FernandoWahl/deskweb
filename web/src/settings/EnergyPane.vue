<script setup lang="ts">
import { computed } from 'vue'
import { t } from '../i18n/messages'
import { setPaused } from './app'
import type { Model } from './model'
import SegmentedControl from './SegmentedControl.vue'
import SettingRow from './SettingRow.vue'

const props = defineProps<{ model: Model }>()
const energy = computed(() => props.model.draft.value!.page.energy)
const status = computed(() => props.model.status.value)
const power = computed(() => status.value?.system.power)

const title = computed(() => {
  if (status.value && !status.value.enabled) return t('DeskWeb desativado')
  return t(status.value?.reason?.title ?? 'Animando')
})
const chip = computed(() => {
  const p = power.value
  if (!p?.hasBattery) return ''
  return `${p.pluggedIn ? t('Tomada') : t('Bateria')}${p.percent == null ? '' : ` · ${p.percent}%`}`
})

async function pause(on: boolean) {
  props.model.status.value = await setPaused(on)
}
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Pausar a página poupa bateria e deixa o computador mais fresco. Pausada, a cena para de se mexer e volta a animar sozinha quando a condição passa. Cada regra pode ser desligada.') }}</p>
    <section>
      <h3>{{ t('Agora') }}</h3>
      <div class="card list">
        <div v-if="status" class="row">
          <span class="dot" :class="{ paused: status.reason || !status.enabled }" />
          <div class="label" role="status">
            <strong>{{ title }}</strong>
            <small>{{ t(status.reason?.detail ?? 'Nenhuma regra ativa agora') }}</small>
          </div>
          <span v-if="chip" class="badge">{{ chip }}</span>
          <template v-if="status.enabled">
            <button v-if="status.reason" type="button" class="primary" @click="pause(false)">{{ t('Retomar agora') }}</button>
            <button v-else type="button" @click="pause(true)">{{ t('Pausar agora') }}</button>
          </template>
        </div>
      </div>
    </section>
    <section>
      <h3>{{ t('Pausar quando') }}</h3>
      <div class="card list">
        <SettingRow for="covered" :title="t('A área de trabalho estiver coberta')" :help="t('App em tela cheia ou janela maximizada. Vale por tela: a outra segue animando.')">
          <input id="covered" v-model="energy.pauseWhenCovered" type="checkbox" role="switch" />
        </SettingRow>
        <SettingRow :title="t('O computador estiver na bateria')" :help="t('Só em notebooks. Na tomada, nunca pausa por isso.')">
          <SegmentedControl
            v-model="energy.battery"
            :label="t('O computador estiver na bateria')"
            :choices="[{ value: 'never', label: t('Nunca') }, { value: 'low', label: t('Abaixo de {percent}%', { percent: 20 }) }, { value: 'always', label: t('Sempre') }]"
          />
        </SettingRow>
        <SettingRow for="low-power" :title="t('A economia de bateria estiver ligada')" :help="t('Quando o Windows está economizando energia.')">
          <input id="low-power" v-model="energy.pauseOnLowPower" type="checkbox" role="switch" />
        </SettingRow>
      </div>
      <small class="note">{{ t('Sempre pausa, sem ajuste: tela bloqueada.') }}</small>
    </section>
    <section>
      <h3>{{ t('Movimento') }}</h3>
      <div class="card list">
        <SettingRow :title="t('Movimento das páginas')" :help="t('Reduzido tira chuva, neve, estrelas piscando, ondas e bichos; o céu e o relógio continuam.')">
          <SegmentedControl v-model="energy.motion" :label="t('Movimento das páginas')" :choices="[{ value: 'full', label: t('Completo') }, { value: 'reduced', label: t('Reduzido') }]" />
        </SettingRow>
        <SettingRow :title="t('Na bateria')" :help="t('Vale só fora da tomada.')">
          <SegmentedControl v-model="energy.batteryMotion" :disabled="energy.motion === 'reduced'" :label="t('Na bateria')" :choices="[{ value: 'full', label: t('Igual') }, { value: 'reduced', label: t('Reduzido') }]" />
        </SettingRow>
      </div>
      <small class="note">{{ t('Desligar os efeitos de animação na Acessibilidade do Windows também vale, sem depender deste ajuste.') }}</small>
    </section>
  </div>
</template>

<style scoped>
.dot { width: 10px; height: 10px; border-radius: 50%; background: #2fa84f; }
.dot.paused { background: #e8912d; }
.row .label { flex: 1; }
</style>
