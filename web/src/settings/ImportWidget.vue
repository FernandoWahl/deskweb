<script setup lang="ts">
// Confirmação de um .widget.vue escolhido ou solto na janela (ImportWidgetSheet em GalleryLibrary.swift).
import { computed } from 'vue'
import { t } from '../i18n/messages'
import type { ImportPreview } from './gallery'
import ModalBox from './ModalBox.vue'

const props = defineProps<{ preview: ImportPreview }>()
const emit = defineEmits<{ finish: [accept: boolean] }>()

const manifest = computed(() => props.preview.widget.manifest)
const size = computed(() => {
  const { default: d, min, max } = manifest.value!.size
  return t('Tamanho {w}×{h} quadros (de {minW}×{minH} a {maxW}×{maxH})', { w: d.w, h: d.h, minW: min.w, minH: min.h, maxW: max.w, maxH: max.h })
})
</script>

<template>
  <ModalBox :title="t('Importar widget')" @close="emit('finish', false)">
    <div class="content">
      <div v-if="manifest">
        <strong>{{ manifest.name }}</strong>
        <p v-if="manifest.description">{{ manifest.description }}</p>
        <small>{{ size }}</small>
        <small>{{ manifest.options.length ? t('Opções: {names}', { names: manifest.options.map((o) => o.label).join(', ') }) : t('Sem opções') }}</small>
        <small class="good">{{ t('Compilou sem erros') }}</small>
      </div>
      <div v-else>
        <strong class="bad">{{ t('O arquivo tem um erro') }}</strong>
        <code>{{ preview.widget.error }}</code>
        <small>{{ t('Dá para importar mesmo assim e corrigir depois: ele aparece na biblioteca com o erro.') }}</small>
      </div>
      <p v-if="manifest?.network" class="card notice">{{ t('Este widget declara que usa a internet. Ele roda na página do DeskWeb e pode buscar e enviar dados; importe só se confiar em quem o fez.') }}</p>
      <div>
        <div class="row">{{ t('Vai ser salvo como') }}<code>{{ preview.target }}</code></div>
        <small v-if="preview.renamed">{{ t('Já existe um arquivo com esse nome: o importado ganha um número no fim.') }}</small>
        <small v-if="preview.sameName">{{ t('Já há um widget seu com o mesmo nome; os dois vão aparecer na biblioteca.') }}</small>
      </div>
    </div>
    <template #actions>
      <button type="button" @click="emit('finish', false)">{{ t('Cancelar') }}</button>
      <button type="button" class="primary" autofocus @click="emit('finish', true)">{{ t('Importar') }}</button>
    </template>
  </ModalBox>
</template>

<style scoped>
.content { display: grid; gap: 14px; }
.content p { margin: 2px 0; }
code { overflow-wrap: anywhere; user-select: text; }
.notice { padding: 10px 12px; border-color: var(--warn); }
.good { color: var(--good); }
.bad { color: var(--bad); }
</style>
