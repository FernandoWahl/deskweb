// Compila um arquivo .widget.vue para o que a página precisa: o JS do componente (já com o template
// compilado) e o CSS. Roda no app, dentro do JavaScriptCore, e nos testes (Vitest).
//
// O JS sai como o corpo de uma função que recebe o Vue e devolve o componente:
//   new Function('Vue', code)(Vue)
// Por isso o widget só pode importar de 'vue': esses imports viram `const { ... } = Vue`.
// O trabalho em si fica em sfc.ts, comum aos papéis de parede.
import { parseManifest, type WidgetManifest } from './manifest'
import { compileSfc, type CompiledSfc, type CompileFailure, type SfcProfile } from './sfc'

export type { CompileFailure } from './sfc'
export type CompiledWidget = CompiledSfc<WidgetManifest>
export type CompileResult = CompiledWidget | CompileFailure

const widgetProfile: SfcProfile<WidgetManifest> = {
  noun: 'o widget',
  block: 'widget',
  blockHint: 'nome, tamanhos...',
  modules: { vue: 'Vue' },
  forbiddenImport: (source) => `Só dá para importar de 'vue' (o arquivo importa '${source}')`,
  // O CSS do widget já fica isolado no Shadow DOM dele: `scoped` não muda nada.
  scopedStyles: false,
  parseManifest,
}

export function compileWidget(source: string, filename = 'widget.widget.vue'): CompileResult {
  return compileSfc(source, filename, widgetProfile)
}
