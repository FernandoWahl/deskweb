<script setup lang="ts">
import { ref, useId } from 'vue'
import { t } from '../i18n/messages'
import { findCity, type City } from './app'

defineProps<{ label: string; city: string }>()
const emit = defineEmits<{ choose: [city: { city: string; lat: number; lon: number }] }>()

const id = useId()
const name = ref('')
const found = ref<City[]>([])
const message = ref('')
const searching = ref(false)

async function search() {
  if (!name.value.trim() || searching.value) return
  searching.value = true
  message.value = ''
  found.value = []
  try {
    found.value = await findCity(name.value)
    if (!found.value.length) message.value = t('Nenhuma cidade encontrada. Confira o nome ou a conexão.')
  } catch {
    message.value = t('Não foi possível buscar a cidade. Confira a conexão e tente de novo.')
  } finally {
    searching.value = false
  }
}

function choose(city: City) {
  emit('choose', { city: city.name, lat: city.latitude, lon: city.longitude })
  name.value = ''
  found.value = []
}
</script>

<template>
  <form class="city" @submit.prevent="search">
    <label :for="id">{{ label }}<small>{{ city }}</small></label>
    <div class="search">
      <input :id="id" v-model="name" type="search" :placeholder="t('Buscar outra cidade')" autocomplete="off" />
      <button type="submit" :disabled="searching || !name.trim()">{{ t('Buscar') }}</button>
    </div>
    <ul v-if="found.length">
      <li v-for="item in found" :key="`${item.latitude},${item.longitude}`">
        <button type="button" @click="choose(item)">{{ item.label }}</button>
      </li>
    </ul>
    <p role="status" class="message">{{ message }}</p>
  </form>
</template>

<style scoped>
.city { display: grid; grid-template-columns: 1fr auto; gap: 0 16px; align-items: center; }
label small { display: block; color: var(--dim); font-size: 12px; }
.search { display: flex; gap: 6px; }
.search input { width: 190px; }
ul { grid-column: 1 / -1; margin: 8px 0 0; padding: 4px; list-style: none; border: 1px solid var(--line); border-radius: 6px; }
li button { width: 100%; text-align: left; background: none; border-color: transparent; }
li button:hover { background: var(--hover); }
.message { margin: 6px 0 0; color: var(--dim); font-size: 12px; grid-column: 1 / -1; }
.message:empty { display: none; }
</style>
