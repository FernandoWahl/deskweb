<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { readLockScreen, refreshLockScreen, type LockScreenStatus } from './app'
import type { Model } from './model'
import SegmentedControl from './SegmentedControl.vue'
import SettingRow from './SettingRow.vue'

const props = defineProps<{ model: Model }>()
const settings = computed(() => props.model.draft.value!.page.lockScreen)
const isOn = computed(() => props.model.overview.value!.settings.page.lockScreen.enabled)
const active = computed(() => props.model.overview.value!.wallpapers.find((w) => w.id === props.model.wallpaperId.value))
const fits = computed(() => active.value?.manifest.lockScreen != null)
const photo = ref<LockScreenStatus | null>(null)

const headline = computed(() => {
  if (!settings.value.enabled) return t('Desligado')
  const name = t(active.value?.manifest.name ?? '')
  return fits.value ? t('{name} serve para a tela de bloqueio', { name }) : t('{name} não serve para a tela de bloqueio', { name })
})
const detail = computed(() => {
  if (photo.value?.error) return t('Não deu certo: {error}', { error: photo.value.error })
  if (!settings.value.enabled) return t('A tela de bloqueio mostra a imagem escolhida no Windows.')
  if (!fits.value) return t('A tela de bloqueio fica com a última foto.')
  if (!isOn.value) return t('Salve para tirar a primeira foto.')
  if (!photo.value?.updated) return t('A primeira foto sai em instantes.')
  return t('Última foto às {time}.', { time: fmt().time(new Date(photo.value.updated)) })
})

const read = async () => void (photo.value = await readLockScreen())
let timer: ReturnType<typeof setInterval> | undefined
onMounted(() => {
  void read()
  timer = setInterval(() => !document.hidden && void read(), 1000)
})
onBeforeUnmount(() => clearInterval(timer))
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('A tela de bloqueio é do Windows: o app não desenha nela. Ligado, o DeskWeb tira de tempos em tempos uma foto do papel de parede da tela principal, sem relógio, data nem faixa de informações, e a põe como imagem da tela de bloqueio.') }}</p>
    <section>
      <h3>{{ t('Agora') }}</h3>
      <div class="card list">
        <div class="row">
          <span class="dot" :class="{ on: settings.enabled && fits, warn: settings.enabled && !fits }" />
          <div class="label" role="status">
            <strong>{{ headline }}</strong>
            <small>{{ detail }}</small>
          </div>
          <button v-if="settings.enabled && fits" type="button" :disabled="!isOn || photo?.working" @click="refreshLockScreen">{{ t('Atualizar agora') }}</button>
        </div>
      </div>
    </section>
    <section>
      <h3>{{ t('Foto') }}</h3>
      <div class="card list">
        <SettingRow for="lock-on" :title="t('Usar o DeskWeb na tela de bloqueio')" :help="t('Ao desligar, volta a imagem que o Windows mostrava antes.')">
          <input id="lock-on" v-model="settings.enabled" type="checkbox" role="switch" />
        </SettingRow>
        <SettingRow :title="t('Atualizar a cada')" :help="t('Só com o computador em uso: com a tela bloqueada, na economia de bateria ou com pouca bateria, espera.')">
          <SegmentedControl v-model="settings.interval" :disabled="!settings.enabled" :label="t('Atualizar a cada')" :choices="[2, 5, 10, 15].map((n) => ({ value: n, label: `${n} min` }))" />
        </SettingRow>
        <SettingRow for="lock-refresh" :title="t('Atualizar ao bloquear')" :help="t('Refaz a foto quando o computador bloqueia.')">
          <input id="lock-refresh" v-model="settings.refreshOnLock" type="checkbox" role="switch" :disabled="!settings.enabled" />
        </SettingRow>
      </div>
      <small class="note">{{ t('Só os Céus servem: Relógio e Painel mudam a todo instante e, com eles, a tela de bloqueio fica com a última foto. Se ela usava o Destaque do Windows, ao desligar volta a última imagem dele; para religá-lo, abra Configurações › Personalização › Tela de bloqueio.') }}</small>
    </section>
  </div>
</template>

<style scoped>
.dot { width: 10px; height: 10px; border-radius: 50%; background: var(--dim); }
.dot.on { background: #2fa84f; }
.dot.warn { background: #e8912d; }
.row .label { flex: 1; }
</style>
