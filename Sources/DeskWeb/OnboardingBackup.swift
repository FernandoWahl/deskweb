import DeskWebCore
import SwiftUI

/// Último passo da apresentação: convite para restaurar um backup, acima das cenas.
struct OnboardingBackupOffer: View {
    @ObservedObject var backup: BackupController

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "archivebox").font(.system(size: 19, weight: .medium)).foregroundStyle(OnboardingPalette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Já tem um backup?").font(.system(size: 14, weight: .semibold))
                Text("Traga sua mesa e suas contas agora.").font(.system(size: 12.5)).foregroundStyle(OnboardingPalette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Restaurar…") { backup.chooseFile() }
                .buttonStyle(OnboardingOutlineButtonStyle(color: OnboardingPalette.accent))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(OnboardingPalette.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(OnboardingPalette.dot, lineWidth: 1))
    }
}

/// As telas da restauração, no lugar das cenas enquanto ela acontece.
struct OnboardingRestore: View {
    @ObservedObject var backup: BackupController
    @Binding var password: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch backup.phase {
            case .idle: EmptyView()
            case .password(let wrong):
                heading("Abrir o backup", String(localized: "Digite a senha que você criou junto com ele.", bundle: .ui))
                Text(verbatim: backup.fileName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.top, 22)
                SecureField("Senha do backup", text: $password)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(OnboardingPalette.card, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(wrong ? Color.red : OnboardingPalette.dot, lineWidth: 1))
                    .padding(.top, 10)
                if wrong {
                    Text("Senha incorreta. Confira maiúsculas e tente de novo.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(OnboardingPalette.accent)
                        .padding(.top, 8)
                }
            case .choose(let content):
                heading("O que trazer?", content.origin)
                VStack(spacing: 0) {
                    ForEach(content.sections) { section in
                        if section != content.sections.first { Divider() }
                        BackupSectionRow(section: section, count: content.count(section), selection: $backup.selection,
                                         tint: OnboardingPalette.accent, secondary: OnboardingPalette.secondary)
                    }
                }
                .background(OnboardingPalette.card, in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 18)
            case .working:
                ProgressView("Aguarde…").frame(maxWidth: .infinity, maxHeight: .infinity)
            case .done:
                badge("checkmark", OnboardingPalette.ok)
                heading("Sua mesa está de volta", String(localized: "O que você escolheu foi restaurado. As permissões do macOS são deste Mac: se pulou alguma, volte e permita.", bundle: .ui))
            case .failed(let message):
                badge("exclamationmark.triangle", OnboardingPalette.accent)
                heading("Não deu certo", message)
            }
        }
    }

    private func heading(_ title: LocalizedStringKey, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 30, weight: .bold))
            Text(verbatim: detail)
                .font(.system(size: 14))
                .foregroundStyle(OnboardingPalette.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func badge(_ symbol: String, _ color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 26, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 60, height: 60)
            .background(OnboardingPalette.card, in: Circle())
            .accessibilityHidden(true)
            .padding(.top, 60)
            .padding(.bottom, 20)
    }
}
