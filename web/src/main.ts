import { createApp } from 'vue'
import App from './App.vue'
import { installMock } from './deskweb/mock'
import '@fontsource/inter/latin-200.css'
import '@fontsource/inter/latin-300.css'
import '@fontsource/inter/latin-400.css'
import '@fontsource/inter/latin-500.css'
import './style.css'

// Fora do DeskWeb (navegador comum em desenvolvimento, ou ?demo na URL) simula a ponte com dados falsos.
// ?demo=alert simula CPU alta, memória sob pressão e bateria fraca.
const demo = new URLSearchParams(window.location.search).get('demo')
if ((import.meta.env.DEV || demo != null) && !window.deskweb) installMock(window, 2000, demo === 'alert')

createApp(App).mount('#app')
