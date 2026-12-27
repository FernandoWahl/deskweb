import { createApp, type Component } from 'vue'
import IdentifyApp from './IdentifyApp.vue'
import IntroApp from './IntroApp.vue'
import NewsApp from './NewsApp.vue'
import SettingsApp from './SettingsApp.vue'
import WidgetOptionsApp from './WidgetOptionsApp.vue'
import WidgetPickerApp from './WidgetPickerApp.vue'

// Cada janela do app abre a mesma página e diz qual tela mostrar (desktop/src/settings_window.rs).
const VIEWS: Record<string, Component> = { ajustes: SettingsApp, identificar: IdentifyApp, novidades: NewsApp, apresentacao: IntroApp, opcoes: WidgetOptionsApp, adicionar: WidgetPickerApp }
const view = (window as unknown as { deskwebView?: string }).deskwebView ?? 'ajustes'

createApp(VIEWS[view] ?? SettingsApp).mount('#settings')
