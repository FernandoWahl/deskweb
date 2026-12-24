// Janelas pequenas (opções, adicionar, novidades): idioma e o assunto de cada uma.
import { onBeforeUnmount, onMounted } from 'vue'
import { setFormat } from '../i18n/format'
import { readSettings } from './app'
import './style.css'

export async function followLanguage() {
  const { format } = await readSettings()
  setFormat(format)
  document.documentElement.lang = format.locale
}

/** De qual widget ou tela a janela trata. Aberta de novo para outro, o app avisa (settings_window.rs). */
export function useArguments<T>(show: (value: T) => Promise<unknown>) {
  const run = () => void show((window as unknown as { deskwebArguments: T }).deskwebArguments)
  onMounted(async () => {
    await followLanguage()
    run()
    window.addEventListener('deskweb:arguments', run)
  })
  onBeforeUnmount(() => window.removeEventListener('deskweb:arguments', run))
}
