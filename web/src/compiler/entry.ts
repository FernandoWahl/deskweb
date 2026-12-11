// Entrada do bundle que o app roda no JavaScriptCore (dist-compiler/widget-compiler.js).
// O app chama `DeskWidgetCompiler.compile(source, filename)` e recebe o resultado em JSON.
import { compileWidget } from './compile'

;(globalThis as Record<string, unknown>).DeskWidgetCompiler = {
  version: 1,
  compile: (source: string, filename: string): string => JSON.stringify(compileWidget(source, filename)),
}
