/// <reference types="vitest/config" />
import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'
import { viteSingleFile } from 'vite-plugin-singlefile'

// O DeskWeb abre o build por file://. Tudo vai num único index.html (JS, CSS e imagens embutidos)
// para não depender de módulos ES carregados de arquivo, que o WebKit pode bloquear.
export default defineConfig({
  plugins: [vue(), viteSingleFile()],
  base: './',
  // O Lab (lab.html, só em dev) lê os arquivos de ../wallpapers e ../gallery.
  server: { fs: { allow: ['..'] } },
  test: {
    environment: 'happy-dom',
    // `npm run coverage` gera coverage/lcov.info, que o SonarQube Cloud lê na CI.
    coverage: {
      provider: 'v8',
      reporter: ['lcov', 'text-summary'],
      include: ['src/**/*.{ts,vue}'],
      exclude: ['src/**/*.test.ts'],
    },
  },
})
