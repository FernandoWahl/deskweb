<script setup lang="ts">
// Resultado centralizado, com os botões embaixo.
defineProps<{ good?: boolean; title: string; detail: string }>()
</script>

<template>
  <div class="result" role="status">
    <span class="icon" :class="{ good }" aria-hidden="true">{{ good ? '\ue73e' : '\ue7ba' }}</span>
    <h2>{{ title }}</h2>
    <p>{{ detail }}</p>
    <slot />
    <div><slot name="actions" /></div>
  </div>
</template>

<style scoped>
.result { display: grid; justify-items: center; align-content: center; gap: 10px; min-height: 340px; text-align: center; }
.icon { display: grid; place-items: center; width: 60px; height: 60px; border-radius: 50%; background: var(--hover); color: var(--warn); font-size: 26px; }
.icon.good { color: var(--good); }
.result p, .result :slotted(p) { max-width: 420px; margin: 0; color: var(--dim); overflow-wrap: anywhere; }
.result div { display: flex; gap: 10px; margin-top: 6px; }
</style>
