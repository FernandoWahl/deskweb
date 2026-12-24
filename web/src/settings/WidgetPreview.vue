<script setup lang="ts">
// Prévia de um widget sobre um fundo escuro, como na mesa. Sem imagem (ou sem internet), um ícone.
import { ref, watch } from 'vue'

const props = defineProps<{ url?: string | null; height?: number }>()
const failed = ref(false)
watch(() => props.url, () => (failed.value = false))
</script>

<template>
  <span class="preview" :style="{ height: `${height ?? 96}px` }">
    <img v-if="url && !failed" :src="url" alt="" loading="lazy" @error="failed = true" />
    <span v-else class="icon" aria-hidden="true">&#xe80a;</span>
  </span>
</template>

<style scoped>
.preview { display: grid; place-items: center; width: 100%; padding: 8px; border-radius: 6px; background: rgb(46 59 82); }
img { max-width: 100%; max-height: 100%; min-height: 0; object-fit: contain; }
.icon { color: rgb(255 255 255 / 70%); font-size: 26px; }
</style>
