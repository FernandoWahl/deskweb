// Entrada do bundle que o app roda no JavaScriptCore (dist-compiler/widget-compiler.js).
// O app chama `DeskWidgetCompiler.compile(source, filename)` (widgets) ou
// `DeskWidgetCompiler.compileWallpaper(source, filename)` (papéis de parede) e recebe JSON.
import { compileWidget } from './compile'
import { compileWallpaper } from './wallpaper-compile'

;(globalThis as Record<string, unknown>).DeskWidgetCompiler = {
  version: 2,
  compile: (source: string, filename: string): string => JSON.stringify(compileWidget(source, filename)),
  compileWallpaper: (source: string, filename: string): string => JSON.stringify(compileWallpaper(source, filename)),
}
