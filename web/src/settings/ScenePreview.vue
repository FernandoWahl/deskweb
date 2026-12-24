<script setup lang="ts">
// Prévia de um papel de parede. Sem imagem (ou sem internet), um ícone.
import { ref, watch } from 'vue'

const props = defineProps<{ url?: string | null }>()
const failed = ref(false)
watch(() => props.url, () => (failed.value = false))
</script>

<template>
  <img v-if="url && !failed" class="scene" :src="url" alt="" loading="lazy" @error="failed = true" />
  <span v-else class="scene icon" aria-hidden="true">&#xe91b;</span>
</template>

<style scoped>
.scene { display: grid; place-items: center; width: 100%; aspect-ratio: 16 / 10; object-fit: cover; }
.icon { background: var(--hover); color: var(--dim); font-size: 28px; }
</style>
