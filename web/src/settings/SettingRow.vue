<script setup lang="ts">
defineProps<{ title: string; help?: string; for?: string }>()
</script>

<template>
  <div class="row">
    <div class="label">
      <component :is="$props.for ? 'label' : 'span'" :for="$props.for">{{ title }}</component>
      <small v-if="help">{{ help }}</small>
    </div>
    <slot />
  </div>
</template>
