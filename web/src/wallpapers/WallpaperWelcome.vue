<script setup lang="ts">
// Tela limpa exibida quando nenhum papel de parede está instalado ou selecionado.
// Oferece um atalho direto para abrir a Galeria de Papéis de Parede nos Ajustes.
import { t } from '../i18n/messages'

defineProps<{
  /** Mensagem opcional de migração (ex.: nome do papel anterior pronto para instalar). */
  suggestedName?: string | null
}>()

const emit = defineEmits<{ openGallery: [] }>()
</script>

<template>
  <main class="welcome">
    <div class="card">
      <div class="badge" aria-hidden="true">
        <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
          <rect x="3" y="4" width="18" height="14" rx="2.5" />
          <path d="M3 14.5l4.5-4.5 4 4 3-3 6.5 5.5" />
          <circle cx="9" cy="8.5" r="1.2" fill="currentColor" stroke="none" />
        </svg>
      </div>
      <h1 class="title">{{ t('Escolha um papel de parede') }}</h1>
      <p class="subtitle">
        <template v-if="suggestedName">
          {{ t('Instale "{name}" na Galeria para restaurar sua cena anterior, ou escolha outro papel de parede animado.', { name: suggestedName }) }}
        </template>
        <template v-else>
          {{ t('Instale papéis de parede animados na Galeria do DeskWeb ou crie o seu arquivo .wallpaper.vue.') }}
        </template>
      </p>
      <button type="button" class="action" data-action="open-gallery" @click="emit('openGallery')">
        {{ t('Abrir Galeria de Papéis de Parede') }}
      </button>
    </div>
  </main>
</template>

<style scoped>
.welcome {
  width: 100vw;
  height: 100vh;
  display: flex;
  align-items: center;
  justify-content: center;
  background: radial-gradient(circle at 50% 25%, #1d2842 0%, #101626 55%, #090d17 100%);
  color: rgba(244, 247, 255, 0.94);
  font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Display', Inter, sans-serif;
  user-select: none;
}
.card {
  max-width: 420px;
  padding: 28px 32px;
  border-radius: 22px;
  background: rgba(255, 255, 255, 0.05);
  border: 1px solid rgba(255, 255, 255, 0.1);
  backdrop-filter: blur(18px);
  text-align: center;
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 12px;
}
.badge {
  width: 50px;
  height: 50px;
  border-radius: 14px;
  background: rgba(100, 175, 255, 0.14);
  border: 1px solid rgba(100, 175, 255, 0.28);
  color: #9dd4ff;
  display: flex;
  align-items: center;
  justify-content: center;
}
.title {
  margin: 2px 0 0;
  font-size: 19px;
  font-weight: 600;
  letter-spacing: -0.01em;
}
.subtitle {
  margin: 0;
  font-size: 13.5px;
  line-height: 1.5;
  color: rgba(226, 234, 250, 0.72);
}
.action {
  margin-top: 6px;
  padding: 9px 18px;
  border-radius: 10px;
  border: 1px solid rgba(130, 198, 255, 0.4);
  background: rgba(74, 158, 255, 0.24);
  color: #fff;
  font-size: 13px;
  font-weight: 500;
  cursor: pointer;
  transition: background 0.15s ease;
}
.action:hover {
  background: rgba(74, 158, 255, 0.36);
}
</style>
