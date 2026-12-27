<script setup lang="ts">
// Número, nome e perfil no meio de um monitor, por instantes (settings_window.rs).
const { number, name, profile } = (window as unknown as { deskwebArguments: { number: number; name: string; profile?: string } }).deskwebArguments
</script>

<template>
  <div class="label">
    <b>{{ number }}</b>
    <strong>{{ name }}</strong>
    <span>{{ profile }}</span>
  </div>
</template>

<style scoped>
.label { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; height: 100vh; padding: 16px; box-sizing: border-box; background: #161616; color: #fff; text-align: center; }
b { font-size: 88px; line-height: 1; }
strong { font-size: 22px; }
span { color: #bdbdbd; font-size: 16px; }
</style>
