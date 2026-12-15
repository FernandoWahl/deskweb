// Fontes do Lab: os arquivos .vue das pastas da Galeria, lidos como texto (`?raw`), e os índices.
// Salvar um desses arquivos recarrega o Lab no mesmo item (o item escolhido fica na URL).
import wallpaperIndex from '../../../wallpapers/index.json'
import widgetIndex from '../../../gallery/index.json'
import { listEntries, type LabEntry } from './catalog'

const wallpaperFiles = import.meta.glob<string>('../../../wallpapers/*.wallpaper.vue', { query: '?raw', import: 'default' })
const widgetFiles = import.meta.glob<string>('../../../gallery/*.widget.vue', { query: '?raw', import: 'default' })

export const wallpaperEntries: LabEntry[] = listEntries('wallpaper', wallpaperIndex.wallpapers, wallpaperFiles)
export const widgetEntries: LabEntry[] = listEntries('widget', widgetIndex.widgets, widgetFiles)
