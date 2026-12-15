// Compila um arquivo .wallpaper.vue para JS + CSS + manifesto validado.
// Diferente dos widgets (que só importam 'vue'), um papel de parede também pode importar
// helpers do Host: 'deskweb/sky', 'deskweb/astro' e 'deskweb/format'.
//
// O JS gerado é o corpo de uma função:
//   new Function('Vue', '__deskweb__', code)(Vue, deskwebModules)
// O trabalho em si fica em sfc.ts, comum aos widgets.
import { compileSfc, type CompiledSfc, type CompileFailure, type SfcProfile } from './sfc'
import { parseWallpaperManifest, type WallpaperManifest } from './wallpaper-manifest'

export type CompiledWallpaper = CompiledSfc<WallpaperManifest>
export type CompileWallpaperResult = CompiledWallpaper | CompileFailure

const ALLOWED_MODULES: Record<string, string> = {
  vue: 'Vue',
  'deskweb/sky': '__deskweb__.sky',
  'deskweb/astro': '__deskweb__.astro',
  'deskweb/format': '__deskweb__.format',
}

const wallpaperProfile: SfcProfile<WallpaperManifest> = {
  noun: 'o papel de parede',
  block: 'wallpaper',
  blockHint: 'name, options...',
  modules: ALLOWED_MODULES,
  forbiddenImport: (source) => {
    const allowed = Object.keys(ALLOWED_MODULES).map((m) => `'${m}'`).join(', ')
    return `Import '${source}' não é permitido (disponíveis: ${allowed})`
  },
  // O papel é montado no DOM da página (sem Shadow DOM): <style scoped> precisa do id do escopo.
  scopedStyles: true,
  parseManifest: parseWallpaperManifest,
}

export function compileWallpaper(source: string, filename = 'papel.wallpaper.vue'): CompileWallpaperResult {
  return compileSfc(source, filename, wallpaperProfile)
}
