<script setup lang="ts">
// Caixa por cima da janela. Esc fecha; quem usa decide se ela existe com `v-if`.
import { onMounted, ref } from 'vue'

defineProps<{ title: string }>()
defineEmits<{ close: [] }>()
const box = ref<HTMLDialogElement>()
onMounted(() => box.value?.showModal?.())
</script>

<template>
  <dialog ref="box" :aria-label="title" @cancel.prevent="$emit('close')">
    <h2>{{ title }}</h2>
    <slot />
    <div class="actions"><slot name="actions" /></div>
  </dialog>
</template>

<style scoped>
dialog { width: min(540px, calc(100vw - 48px)); padding: 22px 24px; border: 1px solid var(--line); border-radius: 10px; background: var(--card); color: var(--text); }
dialog::backdrop { background: rgb(0 0 0 / 40%); }
h2 { margin-bottom: 12px; font-size: 17px; }
.actions { display: flex; justify-content: flex-end; gap: 8px; margin-top: 20px; }
</style>
