import DeskWebCore
import SwiftUI

// Ajustes › Perfis: "Durante reuniões" (em cada perfil) e "Trocar o perfil sozinho" (Wi-Fi e horário).

/// Linha "Durante reuniões" no detalhe de um perfil.
struct MeetingSettingsLine: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var agenda: AgendaMonitor
    let profile: Profile

    private var meeting: MeetingSettings { profile.meeting }
    private var others: [Profile] { model.profiles.filter { $0.id != profile.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("Durante reuniões").frame(width: 130, alignment: .leading)
                Picker("", selection: Binding(get: { meeting.action }, set: { setAction($0) })) {
                    Text("Nada muda").tag(MeetingAction.none)
                    Text("Menos movimento").tag(MeetingAction.calm)
                    Text("Trocar de perfil").tag(MeetingAction.switchProfile)
                    Text("Pausar o papel de parede").tag(MeetingAction.pause)
                }
                .labelsHidden()
                .frame(maxWidth: 220)
                if meeting.action == .switchProfile {
                    Picker("", selection: Binding(get: { meeting.targetProfile ?? "" }, set: { setTarget($0) })) {
                        Text("Escolha o perfil").tag("")
                        ForEach(others) { Text(verbatim: $0.name).tag($0.id) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 180)
                }
                Spacer(minLength: 0)
            }
            if meeting.action != .none {
                HStack(spacing: 10) {
                    Text("Calendários").frame(width: 130, alignment: .leading).foregroundStyle(.secondary)
                    calendarsMenu
                    Spacer(minLength: 0)
                }
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if agenda.calendar.access == .denied {
                    HStack(spacing: 8) {
                        Text("O macOS negou o acesso ao Calendário: sem ele, o DeskWeb não vê as reuniões.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Button("Abrir Ajustes do Sistema") { AgendaMonitor.openPrivacySettings(for: .event) }
                            .controlSize(.small)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var hint: String {
        switch meeting.action {
        case .calm:
            return String(localized: "Conta como reunião um evento com hora marcada e “ocupado” (dia inteiro e “livre” não contam). Os Céus tiram os eventos raros e os raios e acalmam o vento; para qualquer página, use Pausar.", bundle: .ui)
        case .switchProfile:
            return String(localized: "Ao acabar a reunião, volta sozinho para o perfil de antes. O “Durante reuniões” do outro perfil não vale nessa hora.", bundle: .ui)
        case .pause:
            return String(localized: "As telas param de animar e voltam sozinhas quando a reunião acaba (reuniões coladas contam como uma só).", bundle: .ui)
        case .none:
            return ""
        }
    }

    private var calendarsMenu: some View {
        let chosen = Set(meeting.calendars)
        let names = Array(Set(agenda.calendarNames + meeting.calendars)).sorted { $0.localizedCompare($1) == .orderedAscending }
        let label = chosen.isEmpty ? String(localized: "Todos", bundle: .ui) : meeting.calendars.sorted().joined(separator: ", ")
        return Menu(label) {
            Button { update { $0.calendars = [] } } label: {
                if chosen.isEmpty { Label("Todos", systemImage: "checkmark") } else { Text("Todos") }
            }
            if !names.isEmpty { Divider() }
            ForEach(names, id: \.self) { name in
                Button {
                    update { m in
                        if chosen.contains(name) { m.calendars.removeAll { $0 == name } } else { m.calendars.append(name) }
                    }
                } label: {
                    if chosen.contains(name) { Label(name, systemImage: "checkmark") } else { Text(verbatim: name) }
                }
            }
        }
        .frame(maxWidth: 260)
    }

    private func setAction(_ action: MeetingAction) {
        update { m in
            m.action = action
            if action == .switchProfile, m.targetProfile == nil || m.targetProfile == profile.id {
                m.targetProfile = others.first?.id
            }
        }
    }

    private func setTarget(_ id: String) {
        update { $0.targetProfile = id.isEmpty ? nil : id }
    }

    private func update(_ change: (inout MeetingSettings) -> Void) {
        var next = meeting
        change(&next)
        model.updateMeeting(profile.id, next)
    }
}

/// Seção "Trocar o perfil sozinho": regras de Wi-Fi (acima de tudo) e de horário.
struct ProfileAutomationSection: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var automation: ProfileAutomationController
    @ObservedObject var wifi: WifiMonitor
    @ObservedObject var agenda: AgendaMonitor

    private var plan: ProfileSchedule { model.schedule }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: "Trocar o perfil sozinho")
                Spacer()
                Toggle("", isOn: Binding(get: { plan.enabled }, set: { on in edit { $0.enabled = on } }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            Text("Pelo Wi-Fi conectado e pelo horário. Se você trocar o perfil à mão, sua escolha vale até mudar de rede ou uma regra começar ou terminar.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if plan.enabled {
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        wifiSection
                        Divider()
                        timeSection
                        Divider()
                        fallbackSection
                    }
                }
                if let status = statusText {
                    Label(status, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Wi-Fi

    private var wifiSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Wi-Fi").fontWeight(.semibold)
                Text("vale acima das regras de horário").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { addWifi() } label: { Label("Adicionar rede", systemImage: "plus") }.controlSize(.small)
            }
            ForEach(plan.wifiRules) { rule in
                HStack(spacing: 8) {
                    Image(systemName: "wifi").foregroundStyle(rule.ssid == wifi.ssid ? Color.accentColor : .secondary)
                    TextField("Nome da rede", text: Binding(get: { rule.ssid }, set: { text in editWifi(rule.id) { $0.ssid = text } }))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 200)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    profilePicker(rule.profileID) { id in editWifi(rule.id) { $0.profileID = id } }
                    Spacer(minLength: 0)
                    Button(role: .destructive) { edit { $0.wifiRules.removeAll { $0.id == rule.id } } } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                }
            }
            if !plan.wifiRules.isEmpty { wifiStatus }
        }
        .padding(14)
    }

    @ViewBuilder private var wifiStatus: some View {
        switch wifi.access {
        case .granted:
            Text(wifi.ssid.map { String(localized: "Conectado agora: \($0)", bundle: .ui) } ?? String(localized: "Sem Wi-Fi conectado agora.", bundle: .ui))
                .font(.caption).foregroundStyle(.secondary)
        case .notAsked:
            Text("O macOS vai pedir acesso à Localização: é a regra dele para um app ler o nome da rede. O DeskWeb não usa sua localização.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        case .denied:
            HStack(spacing: 8) {
                Text("Sem acesso à Localização, o macOS não informa o nome da rede e as regras de Wi-Fi não valem.")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                Button("Abrir Ajustes do Sistema") { WifiMonitor.openLocationSettings() }.controlSize(.small)
            }
        }
    }

    private func addWifi() {
        let current = wifi.ssid ?? ""
        let used = Set(plan.wifiRules.map(\.ssid))
        edit { $0.wifiRules.append(WifiRule(ssid: used.contains(current) ? "" : current, profileID: model.activeProfile)) }
    }

    // MARK: - Horário

    private var timeSection: some View {
        let overlaps = ProfileAutomation.overlaps(plan.rules)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Horário").fontWeight(.semibold)
                Text("na sobreposição, vale a regra mais curta").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { edit { $0.rules.append(ScheduleRule(profileID: model.activeProfile)) } } label: { Label("Adicionar horário", systemImage: "plus") }
                    .controlSize(.small)
            }
            ForEach(plan.rules) { rule in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        WeekdayToggles(days: Binding(get: { rule.weekdays }, set: { days in editRule(rule.id) { $0.weekdays = days } }))
                        MinutesPicker(minutes: rule.start) { m in editRule(rule.id) { $0.start = m } }
                        Text("às")
                        MinutesPicker(minutes: rule.end % (24 * 60)) { m in editRule(rule.id) { $0.end = m } }
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        profilePicker(rule.profileID) { id in editRule(rule.id) { $0.profileID = id } }
                        Spacer(minLength: 0)
                        Button(role: .destructive) { edit { $0.rules.removeAll { $0.id == rule.id } } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                    }
                    HStack(spacing: 12) {
                        Toggle("Pular feriados", isOn: Binding(get: { rule.skipHolidays }, set: { on in editRule(rule.id) { $0.skipHolidays = on } }))
                            .toggleStyle(.checkbox)
                            .font(.caption)
                        if let note = overlapNote(rule, overlaps) {
                            Label(note, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
            }
            if plan.rules.contains(where: \.skipHolidays) { holidayPicker }
        }
        .padding(14)
    }

    private var holidayPicker: some View {
        HStack(spacing: 8) {
            Text("Calendário de feriados").font(.caption)
            Picker("", selection: Binding(get: { plan.holidayCalendar ?? "" }, set: { name in edit { $0.holidayCalendar = name.isEmpty ? nil : name } })) {
                Text("Nenhum").tag("")
                ForEach(Array(Set(agenda.calendarNames + [plan.holidayCalendar].compactMap { $0 })).sorted(), id: \.self) { Text(verbatim: $0).tag($0) }
            }
            .labelsHidden()
            .frame(maxWidth: 220)
            if plan.holidayCalendar == nil {
                Text("Assine um calendário de feriados no app Calendário (Arquivo › Nova Assinatura de Calendário).")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func overlapNote(_ rule: ScheduleRule, _ overlaps: [ScheduleOverlap]) -> String? {
        guard let hit = overlaps.first(where: { $0.loser == rule.id }),
              let winner = plan.rules.first(where: { $0.id == hit.winner }) else { return nil }
        let name = model.profile(winner.profileID)?.name ?? "?"
        return String(localized: "No trecho em comum vale “\(name)” (\(clock(winner.start))–\(clock(winner.end % (24 * 60)))), a regra mais curta", bundle: .ui)
    }

    // MARK: - Fora das regras

    private var fallbackSection: some View {
        HStack(spacing: 8) {
            Text("Fora das regras")
            profilePicker(plan.fallbackProfile) { id in edit { $0.fallbackProfile = id } }
            Spacer()
        }
        .padding(14)
    }

    private var statusText: String? {
        let name = model.profile(model.activeProfile)?.name ?? ""
        switch automation.reason {
        case .manual:
            return automation.hasManualChoice ? String(localized: "Agora: “\(name)”, escolhido por você.", bundle: .ui) : nil
        case .fallback:
            return String(localized: "Agora: “\(name)”, fora das regras.", bundle: .ui)
        case .wifi(let rule):
            return String(localized: "Agora: “\(name)”, pelo Wi-Fi \(rule.ssid).", bundle: .ui)
        case .rule(_, let until):
            return String(localized: "Agora: “\(name)”, por regra até \(until.formatted(date: .omitted, time: .shortened)).", bundle: .ui)
        case .meeting(let span):
            return String(localized: "Agora: “\(name)”, em reunião até \(span.end.formatted(date: .omitted, time: .shortened)).", bundle: .ui)
        }
    }

    // MARK: - Peças

    private func profilePicker(_ id: String, _ set: @escaping (String) -> Void) -> some View {
        Picker("", selection: Binding(get: { id }, set: set)) {
            ForEach(model.profiles) { Text(verbatim: $0.name).tag($0.id) }
        }
        .labelsHidden()
        .frame(maxWidth: 160)
    }


    private func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    private func edit(_ change: (inout ProfileSchedule) -> Void) {
        var next = plan
        change(&next)
        model.updateSchedule(next)
    }

    private func editWifi(_ id: String, _ change: (inout WifiRule) -> Void) {
        edit { plan in
            guard let i = plan.wifiRules.firstIndex(where: { $0.id == id }) else { return }
            change(&plan.wifiRules[i])
        }
    }

    private func editRule(_ id: String, _ change: (inout ScheduleRule) -> Void) {
        edit { plan in
            guard let i = plan.rules.firstIndex(where: { $0.id == id }) else { return }
            change(&plan.rules[i])
        }
    }
}

/// Os sete dias como botões de liga/desliga, na ordem da semana do sistema.
struct WeekdayToggles: View {
    @Binding var days: [Int]

    var body: some View {
        let calendar = Calendar.current
        let symbols = calendar.veryShortWeekdaySymbols
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        HStack(spacing: 2) {
            ForEach(order, id: \.self) { day in
                let on = days.contains(day)
                Button {
                    days = on ? days.filter { $0 != day } : (days + [day]).sorted()
                } label: {
                    Text(verbatim: symbols[day - 1])
                        .font(.caption.weight(.semibold))
                        .frame(width: 20, height: 20)
                        .background(on ? Color.accentColor : Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Hora do dia, em minutos desde a meia-noite.
struct MinutesPicker: View {
    let minutes: Int
    let set: (Int) -> Void

    var body: some View {
        let day = Calendar.current.startOfDay(for: Date())
        DatePicker("", selection: Binding(
            get: { day.addingTimeInterval(Double(minutes) * 60) },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                set((c.hour ?? 0) * 60 + (c.minute ?? 0))
            }
        ), displayedComponents: .hourAndMinute)
        .labelsHidden()
        .frame(width: 70)
    }
}
