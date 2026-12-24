import { createApp, type Component } from 'vue'
import NewsApp from './NewsApp.vue'
import SettingsApp from './SettingsApp.vue'

// Cada janela do app abre a mesma página e diz qual tela mostrar (desktop/src/settings_window.rs).
const VIEWS: Record<string, Component> = { ajustes: SettingsApp, novidades: NewsApp }
const view = (window as unknown as { deskwebView?: string }).deskwebView ?? 'ajustes'

createApp(VIEWS[view] ?? SettingsApp).mount('#settings')
