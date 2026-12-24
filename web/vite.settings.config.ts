import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
import { viteSingleFile } from 'vite-plugin-singlefile'

// Janela de ajustes do app do Windows. Separada do build principal para não ir no app do Mac.
export default defineConfig({
  plugins: [vue(), viteSingleFile()],
  base: './',
  build: { outDir: 'dist-settings', emptyOutDir: true, rollupOptions: { input: 'settings.html' } },
})
