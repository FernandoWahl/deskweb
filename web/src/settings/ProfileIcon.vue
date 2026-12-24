<script setup lang="ts">
import { COLORS, SYMBOLS } from './profiles'

defineProps<{ symbol: string; color: string; size?: number }>()
</script>

<template>
  <span class="icon profile-icon" aria-hidden="true" :style="{ width: `${size ?? 26}px`, height: `${size ?? 26}px`, fontSize: `${(size ?? 26) * 0.52}px`, background: COLORS[color] }">{{ SYMBOLS[symbol] }}</span>
</template>

<style scoped>
.profile-icon { display: inline-grid; place-items: center; border-radius: 26%; color: #fff; }
</style>
