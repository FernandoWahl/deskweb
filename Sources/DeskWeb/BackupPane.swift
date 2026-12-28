import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Backup: criar um arquivo com o que a pessoa escolher, ou restaurar de um.
struct BackupPane: View {
    private enum Tab { case create, automatic, restore }

    @ObservedObject var backup: BackupController
    @State private var tab = Tab.create

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Backup", selection: $tab) {
                Text("Criar backup").tag(Tab.create)
                Text("Automático").tag(Tab.automatic)
                Text("Restaurar").tag(Tab.restore)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 420)
            switch tab {
            case .create: BackupCreateView(backup: backup)
            case .automatic: BackupAutomaticView(auto: backup.auto)
            case .restore: BackupRestoreView(backup: backup)
            }
        }
        .onAppear { if backup.phase != .idle { tab = .restore } }
        .onChange(of: backup.phase) { if $0 != .idle { tab = .restore } } // arquivo aberto pelo Finder
    }
}

/// Um backup por dia em uma pasta, sem precisar lembrar.
private struct BackupAutomaticView: View {
    @ObservedObject var auto: AutoBackupController

    private var settings: AutoBackup { auto.settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Card {
                Toggle(isOn: Binding(get: { settings.enabled }, set: setEnabled)) {
                    Text("Fazer backup todo dia").frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .rowPadding()
                Divider()
                HStack {
                    Text("Pasta")
                    Spacer()
                    Text(verbatim: settings.folder.isEmpty ? "" : (settings.folder as NSString).abbreviatingWithTildeInPath)
                        .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Button("Escolher…") { auto.chooseFolder() }
                }
                .rowPadding()
                Divider()
                HStack {
                    Text("Horário")
                    Spacer()
                    MinutesPicker(minutes: settings.time) { time in auto.update { $0.use(time: time) } }
                }
                .rowPadding()
                Divider()
                HStack {
                    Text("Quantos guardar")
                    Spacer()
                    Stepper(value: Binding(get: { settings.keep }, set: { keep in auto.update { $0.keep = keep } }), in: AutoBackup.keepRange) {
                        Text(verbatim: "\(settings.keep)").monospacedDigit()
                    }
                }
                .rowPadding()
            }
            if auto.isWorking {
                ProgressView().controlSize(.small)
            } else if let error = auto.error {
                Text(verbatim: error).font(.caption).foregroundStyle(.red)
            } else if let last = settings.last {
                let date = last.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: AppLocalization.code)))
                Text("Último backup: \(date)").font(.caption).foregroundStyle(.secondary)
            }
            Text("Guarda tudo, menos as contas: as chaves de acesso só saem com senha, em Criar backup. O arquivo não tem senha.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Se o computador estiver desligado na hora, o backup é feito quando você voltar. Passou da quantidade, o mais antigo feito aqui é apagado.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func setEnabled(_ enabled: Bool) {
        if enabled, settings.folder.isEmpty { auto.chooseFolder() }
        auto.update { $0.enabled = enabled && !$0.folder.isEmpty }
    }
}

private extension View {
    func rowPadding() -> some View { padding(.horizontal, 14).padding(.vertical, 9) }
}

/// Uma parte do backup, com a caixa de seleção.
struct BackupSectionRow: View {
    let section: BackupSection
    let count: Int?
    @Binding var selection: Set<BackupSection>
    var tint: Color = .accentColor
    var secondary: Color = .secondary

    /// Sem nenhum item, não há o que guardar nem restaurar.
    private var isEmpty: Bool { count == 0 }

    var body: some View {
        Toggle(isOn: Binding(get: { selection.contains(section) },
                             set: { if $0 { selection.insert(section) } else { selection.remove(section) } })) {
            HStack(spacing: 12) {
                Image(systemName: section.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: section.title).font(.system(size: 13, weight: .medium))
                    Text(verbatim: section.detail).font(.system(size: 12)).foregroundStyle(secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if let count { Text(verbatim: "\(count)").font(.system(size: 12)).monospacedDigit().foregroundStyle(secondary) }
            }
            .padding(.leading, 6)
            .contentShape(Rectangle())
        }
        .toggleStyle(.checkbox)
        .disabled(isEmpty)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BackupCreateView: View {
    @ObservedObject var backup: BackupController
    @State private var available: Backup?
    @State private var selection: Set<BackupSection> = []
    @State private var password = ""
    @State private var confirmation = ""

    private var needsPassword: Bool { selection.contains(.accounts) }

    private var problem: String? {
        if password.isEmpty && confirmation.isEmpty { return nil }
        if password.count < BackupFile.minimumPasswordLength {
            return String(localized: "Use pelo menos \(BackupFile.minimumPasswordLength) caracteres.", bundle: .ui)
        }
        return password == confirmation ? nil : String(localized: "As senhas não são iguais.", bundle: .ui)
    }

    private var canCreate: Bool {
        !selection.isEmpty && problem == nil && !(needsPassword && password.isEmpty) && !backup.isCreating
    }

    var body: some View {
        if let file = backup.createdFile {
            BackupMessage(symbol: "checkmark", color: .green, title: "Backup criado", detail: created(file)) {
                Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                Button("Concluir") { backup.finishCreating() }.keyboardShortcut(.defaultAction)
            }
        } else {
            form.task { await load() }
        }
    }

    private func created(_ file: URL) -> String {
        password.isEmpty ? file.lastPathComponent
            : String(localized: "\(file.lastPathComponent)\nGuarde a senha em um lugar seguro: ela é pedida na restauração e não pode ser recuperada.", bundle: .ui)
    }

    private func load() async {
        available = await backup.available()
        selection = Set(BackupSection.allCases.filter { available?.count($0) != 0 })
        password = ""
        confirmation = ""
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "O que guardar")
            Card {
                ForEach(BackupSection.allCases) { section in
                    if section != BackupSection.allCases.first { Divider() }
                    BackupSectionRow(section: section, count: available?.count(section), selection: $selection)
                }
            }
            SectionTitle(text: "Senha").padding(.top, 6)
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        SecureField("Senha", text: $password)
                        SecureField("Repita a senha", text: $confirmation)
                    }
                    .textFieldStyle(.roundedBorder)
                    if let problem { Text(verbatim: problem).font(.caption).foregroundStyle(.red) }
                    if selection.contains(.records), password.isEmpty, !needsPassword {
                        Text("Os registros podem ter dados de saúde, como os remédios. Uma senha protege o arquivo.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(needsPassword
                        ? "Obrigatória porque o backup leva as chaves das contas. Sem a senha não dá para abrir o arquivo, e o DeskWeb não consegue recuperá-la."
                        : "Opcional sem as contas. Com senha, o arquivo inteiro vai criptografado.")
                        .font(.caption)
                        .foregroundStyle(needsPassword ? Color.orange : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
            }
            HStack {
                Text("Um arquivo .deskwebbackup, salvo onde você escolher.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if backup.isCreating { ProgressView().controlSize(.small) }
                Button("Criar backup…") { backup.create(selection, password: password) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
            .padding(.top, 6)
            if let error = backup.createError { Text(verbatim: error).font(.caption).foregroundStyle(.red) }
        }
    }
}

private struct BackupRestoreView: View {
    @ObservedObject var backup: BackupController
    @State private var password = ""
    @State private var isTargeted = false

    var body: some View {
        switch backup.phase {
        case .idle: picker
        case .password(let wrong): unlock(wrong: wrong)
        case .choose(let content): choose(content)
        case .working:
            ProgressView("Aguarde…").frame(maxWidth: .infinity, minHeight: 340)
        case .done:
            BackupMessage(symbol: "checkmark", color: .green, title: "Tudo de volta",
                          detail: String(localized: "O que você escolheu foi restaurado. O macOS pode pedir de novo o acesso a Calendários, Lembretes e Localização.", bundle: .ui)) {
                Button("Desfazer restauração") { backup.undo() }
                Button("Concluir") { backup.reset() }.keyboardShortcut(.defaultAction)
            }
        case .failed(let message):
            BackupMessage(symbol: "exclamationmark.triangle", color: .orange, title: "Não deu certo", detail: message) {
                if backup.canUndo { Button("Desfazer restauração") { backup.undo() } }
                Button("Escolher outro…") { backup.reset(); backup.chooseFile() }.keyboardShortcut(.defaultAction)
            }
        }
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 10) {
                Image(systemName: "archivebox").font(.system(size: 38, weight: .light)).foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("Arraste um backup para cá").font(.title3.weight(.semibold))
                Text("Ou abra um arquivo .deskwebbackup com dois cliques no Finder.").foregroundStyle(.secondary)
                Button("Escolher arquivo…") { backup.chooseFile() }.keyboardShortcut(.defaultAction).padding(.top, 4)
            }
            .frame(maxWidth: .infinity, minHeight: 300)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(isTargeted ? 0.12 : 0.02)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.6),
                                                                     style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first(where: \.isFileURL) else { return false }
                backup.open(url)
                return true
            } isTargeted: { isTargeted = $0 }
            Text("Você vê o que há no backup e escolhe o que trazer antes de qualquer mudança.").font(.caption).foregroundStyle(.secondary)
            if backup.canUndo {
                Card {
                    HStack {
                        Text("O DeskWeb guardou como tudo estava antes da última restauração. A cópia inclui as contas, sem senha, e é apagada sozinha depois de 7 dias.")
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Apagar cópia") { backup.deleteUndo() }
                        Button("Desfazer restauração") { backup.undo() }
                    }
                    .padding(14)
                }
            }
        }
    }

    private func unlock(wrong: Bool) -> some View {
        VStack {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: "lock").font(.system(size: 26)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Este backup tem senha").font(.headline)
                            Text(verbatim: backup.fileName).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    SecureField("Senha do backup", text: $password).textFieldStyle(.roundedBorder)
                    if wrong {
                        Text("Senha incorreta. Confira maiúsculas e tente de novo.").font(.caption).foregroundStyle(.red)
                    }
                    HStack {
                        Spacer()
                        Button("Cancelar") { password = ""; backup.reset() }.keyboardShortcut(.cancelAction)
                        Button("Abrir backup") { backup.unlock(password); password = "" }
                            .keyboardShortcut(.defaultAction)
                            .disabled(password.isEmpty)
                    }
                }
                .padding(20)
            }
            .frame(width: 400)
        }
        .frame(maxWidth: .infinity, minHeight: 340)
    }

    private func choose(_ content: Backup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Card {
                HStack(spacing: 12) {
                    Image(systemName: "archivebox").font(.system(size: 22)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: backup.fileName).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                        Text(verbatim: content.origin).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Trocar…") { backup.chooseFile() }
                }
                .padding(14)
            }
            SectionTitle(text: "O que restaurar").padding(.top, 6)
            Card {
                ForEach(content.sections) { section in
                    if section != content.sections.first { Divider() }
                    BackupSectionRow(section: section, count: content.count(section), selection: $backup.selection)
                }
            }
            Label("O que estiver marcado substitui o que há neste Mac. Antes, o DeskWeb guarda uma cópia do estado atual, para você poder desfazer.",
                  systemImage: "arrow.uturn.backward")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("As permissões do macOS não vão no backup.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancelar") { backup.reset() }.keyboardShortcut(.cancelAction)
                Button("Restaurar") { backup.restore(content) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(backup.selection.isEmpty)
            }
            .padding(.top, 6)
        }
    }
}

extension Backup {
    /// "Criado em 22 de dezembro de 2026, no DeskWeb 0.32.2"
    var origin: String {
        let day = createdAt.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: AppLocalization.code)))
        return String(localized: "Criado em \(day), no DeskWeb \(appVersion)", bundle: .ui)
    }
}

/// Resultado centralizado, com os botões embaixo.
private struct BackupMessage<Actions: View>: View {
    let symbol: String
    let color: Color
    let title: LocalizedStringKey
    let detail: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 28, weight: .medium)).foregroundStyle(color)
                .frame(width: 60, height: 60)
                .background(Color.secondary.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            Text(title).font(.title2.weight(.semibold))
            Text(verbatim: detail).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) { actions }.padding(.top, 6)
        }
        .frame(maxWidth: .infinity, minHeight: 340)
    }
}
