// O que a tela Backup e a apresentação mostram de um arquivo aberto.
import { currentFormat } from '../i18n/format'
import { t } from '../i18n/messages'
import type { BackupCounts, BackupView } from './app'

/** As partes que têm algo dentro. */
export const filled = (counts: BackupCounts) => Object.keys(counts).filter((id) => counts[id] !== 0)

/** De quando e de qual versão é o backup. */
export function originOf(phase: BackupView['phase']) {
  if (phase.kind !== 'choose') return ''
  const day = new Date(phase.createdAt).toLocaleDateString(currentFormat.value.locale, { dateStyle: 'long' })
  return t('Criado em {day}, no DeskWeb {appVersion}', { day, appVersion: phase.appVersion })
}
