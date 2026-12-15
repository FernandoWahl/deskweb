import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Guia de papéis de parede: como criar um `.wallpaper.vue`.
struct WallpaperGuidePane: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Um papel de parede animado é um componente Vue 3 em arquivo único com extensão .wallpaper.vue. Ele declara metadados e opções em <wallpaper>, lógica em <script setup>, visual em <template> e CSS em <style scoped>.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button { model.pane = .wallpapers } label: { Label("Ir para Papéis de parede", systemImage: "photo.on.rectangle.angled") }
                    Button { model.openWallpaperFolder() } label: { Label("Abrir pasta dos papéis de parede", systemImage: "folder") }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Começo rápido")
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. Crie um arquivo meu-tema.wallpaper.vue na pasta de papéis de parede.")
                        Text("2. Declare o bloco <wallpaper> com name, category, version e options.")
                        Text("3. Ao salvar, o DeskWeb recompila automaticamente e atualiza a tela ao vivo.")
                        Text("4. Para servir na tela de bloqueio, acrescente lockScreen com as opções que mudam na foto (ex.: \"lockScreen\": { \"options\": { \"clock\": false } }).")
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Exemplo mínimo")
                Card {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(verbatim: Self.example)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(14)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Imports disponíveis")
                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• vue — runtime completo do Vue 3.")
                        Text("• deskweb/sky — SkyBackdrop, SkyScene, MoonDisc e utilitários de céu.")
                        Text("• deskweb/astro — computeSky, phaseName e MoonPhase.")
                        Text("• deskweb/format — fmt, t, formatBytes, formatDuration, formatPercent e formatRate.")
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private static let example = """
    <wallpaper>
    {
      "name": "Meu papel de parede",
      "description": "Relógio minimalista.",
      "category": "clock",
      "version": "1.0",
      "icon": "clock",
      "capabilities": [],
      "options": {
        "segundos": { "type": "toggle", "label": "Mostrar segundos", "default": false }
      }
    }
    </wallpaper>

    <script setup>
    import { computed, onBeforeUnmount, ref } from 'vue'
    import { fmt } from 'deskweb/format'

    const props = defineProps({ options: Object, format: Object })
    const now = ref(new Date())
    const timer = setInterval(() => { now.value = new Date() }, 1000)
    onBeforeUnmount(() => clearInterval(timer))
    const hora = computed(() => (props.format || fmt()).time(now.value, { seconds: !!props.options?.segundos }))
    </script>

    <template>
      <main class="stage">{{ hora }}</main>
    </template>

    <style scoped>
    .stage { width: 100%; height: 100%; display: grid; place-items: center; background: #0e1116; color: #f4f4f5; font-size: 12vw; font-weight: 200; }
    </style>
    """
}
