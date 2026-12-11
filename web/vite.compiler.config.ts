import { defineConfig } from 'vite'

// Compilador de widgets (.widget.vue) para o app: um script só, sem módulos, que roda no JavaScriptCore.
export default defineConfig({
  define: { 'process.env.NODE_ENV': '"production"' },
  build: {
    outDir: 'dist-compiler',
    emptyOutDir: true,
    target: 'es2020',
    lib: {
      entry: 'src/compiler/entry.ts',
      formats: ['iife'],
      name: 'DeskWidgetCompilerBundle',
      fileName: () => 'widget-compiler.js',
    },
  },
})
