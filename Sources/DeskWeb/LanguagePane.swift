import AppKit
import DeskWebCore
import SwiftUI

/// Ajustes › Idioma e formatos: idioma do app, região, data, hora, temperatura e primeiro dia da semana.
struct LanguagePane: View {
    @ObservedObject var model: SettingsModel

    private var formats: Binding<FormatSettings> { $model.page.formats }
    private var resolved: ResolvedFormat { model.page.formats.resolved(system: .current) }
    private var systemResolved: ResolvedFormat { FormatSettings().resolved(system: .current) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Valem para os Ajustes, o menu da barra e as páginas padrão (Céu ao vivo, Painel do Mac, Relógio clássico). As páginas por URL e os widgets recebem a escolha para seguir o mesmo formato.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Idioma")
                Card {
                    row("Idioma do app", "Tudo muda ao salvar: Ajustes, menu da barra e textos das páginas padrão.") {
                        Picker("Idioma do app", selection: formats.language) {
                            Text("Igual ao sistema (\(Self.languageName(systemResolved.language)))").tag(AppLanguage.system)
                            Divider()
                            ForEach(AppLanguage.choices.filter { $0 != .system }) { language in
                                Text(verbatim: language.nativeName).tag(language)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Formatos")
                Card {
                    row("Região", "Ordem da data, separador decimal e primeiro dia da semana.") {
                        Picker("Região", selection: formats.region) {
                            Text("Automática (\(Self.regionName(resolvedRegion(for: nil))))").tag(String?.none)
                            Divider()
                            ForEach(FormatSettings.regions, id: \.self) { code in
                                Text(verbatim: Self.regionName(code)).tag(String?.some(code))
                            }
                        }
                    }
                    Divider()
                    row("Data", nil) {
                        Picker("Data", selection: formats.date) {
                            ForEach(DateStyle.allCases) { style in
                                Text("\(Self.dateStyleName(style)) · \(FormatPreview(resolved: withDate(style)).date(.now, place: .panel))").tag(style)
                            }
                        }
                    }
                    Divider()
                    row("Hora", nil) {
                        HStack(spacing: 10) {
                            Text(FormatPreview(resolved: resolved).time(.now))
                                .font(.system(.callout, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Picker("Hora", selection: formats.hour) {
                                Text("Igual ao sistema").tag(HourCycle.system)
                                Text("24 h").tag(HourCycle.h24)
                                Text("12 h").tag(HourCycle.h12)
                            }
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                    }
                    Divider()
                    row("Temperatura", "O vento acompanha: km/h com °C, mph com °F.") {
                        Picker("Temperatura", selection: formats.temperature) {
                            Text("°C Celsius").tag(TemperatureUnit.celsius)
                            Text("°F Fahrenheit").tag(TemperatureUnit.fahrenheit)
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                    Divider()
                    row("Primeiro dia da semana", "Para calendários (widgets e páginas).") {
                        Picker("Primeiro dia da semana", selection: formats.firstWeekday) {
                            Text("Automático (\(Self.weekdayName(regionFirstWeekday, locale: resolved.locale)))").tag(Int?.none)
                            Divider()
                            ForEach(1...7, id: \.self) { day in
                                Text(verbatim: Self.weekdayName(day, locale: resolved.locale)).tag(Int?.some(day))
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Prévia")
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    FormatPreviewBoard(preview: FormatPreview(resolved: resolved), now: timeline.date, city: model.page.city)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(text: "Para páginas e widgets")
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "format.locale = \"\(resolved.locale)\" · .hourCycle = \"\(resolved.hourCycle)\" · .temperatureUnit = \"\(resolved.temperatureUnit)\"")
                    Text(verbatim: resolved.queryItems.map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&"))
                        .foregroundStyle(.secondary)
                    Text("window.deskweb.format nas páginas e props.format nos widgets (com format.time(), .date() e .temperature()); na URL, como deskweb_*.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
            }
        }
    }

    private func row<Control: View>(_ title: LocalizedStringKey, _ subtitle: LocalizedStringKey?, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            control().labelsHidden().fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func withDate(_ style: DateStyle) -> ResolvedFormat {
        var copy = resolved
        copy.dateStyle = style.rawValue
        return copy
    }

    private func resolvedRegion(for region: String?) -> String {
        var settings = model.page.formats
        settings.region = region
        return String(settings.resolved(system: .current).locale.split(separator: "-").last ?? "BR")
    }

    private var regionFirstWeekday: Int {
        var settings = model.page.formats
        settings.firstWeekday = nil
        return settings.resolved(system: .current).firstWeekday
    }

    // MARK: Nomes

    static func languageName(_ code: String) -> String {
        AppLanguage(code).nativeName
    }

    static func regionName(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }

    static func weekdayName(_ day: Int, locale: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale)
        let names = formatter.standaloneWeekdaySymbols ?? []
        return names.indices.contains(day - 1) ? names[day - 1].capitalized(with: formatter.locale) : String(day)
    }

    static func dateStyleName(_ style: DateStyle) -> String {
        switch style {
        case .auto: return String(localized: "Automática", bundle: .ui)
        case .short: return String(localized: "Curta", bundle: .ui)
        case .medium: return String(localized: "Média", bundle: .ui)
        case .long: return String(localized: "Longa", bundle: .ui)
        case .iso: return "ISO 8601"
        }
    }
}

/// Formata como as páginas vão formatar (mesmas regras do `format` do JavaScript), para a prévia.
struct FormatPreview {
    enum Place { case sky, panel }
    let resolved: ResolvedFormat

    private var locale: Locale { Locale(identifier: resolved.locale) }

    func time(_ date: Date) -> String {
        formatter(template: resolved.hourCycle == "h12" ? "hmma" : "HHmm").string(from: date)
    }

    func date(_ date: Date, place: Place) -> String {
        switch resolved.dateStyle {
        case "short": return formatter(style: .short).string(from: date)
        case "medium": return formatter(style: .medium).string(from: date)
        case "long": return formatter(template: "EEEEdMMMMyyyy").string(from: date)
        case "iso": return formatter(fixed: "yyyy-MM-dd").string(from: date)
        default: return formatter(template: place == .sky ? "EEEEdMMMM" : "EEEdMMM").string(from: date)
        }
    }

    func temperature(celsius: Double) -> String {
        let unit = TemperatureUnit(rawValue: resolved.temperatureUnit) ?? .celsius
        return "\(Int(unit.convert(celsius: celsius).rounded()))°"
    }

    private func formatter(template: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: locale)
        return f
    }

    private func formatter(style: DateFormatter.Style) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.dateStyle = style
        return f
    }

    private func formatter(fixed: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = fixed
        return f
    }
}

/// Céu ao vivo, Painel do Mac e dois widgets com os formatos escolhidos.
private struct FormatPreviewBoard: View {
    let preview: FormatPreview
    let now: Date
    let city: String

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(red: 0.18, green: 0.44, blue: 0.71), Color(red: 0.42, green: 0.65, blue: 0.86), Color(red: 0.79, green: 0.87, blue: 0.94)],
                               startPoint: .top, endPoint: .bottom)
                VStack(spacing: 2) {
                    Text(preview.time(now)).font(.system(size: 30, weight: .ultraLight))
                    Text(preview.date(now, place: .sky)).font(.system(size: 11))
                    Text(verbatim: "\(city) · \(preview.temperature(celsius: 23))").font(.system(size: 10)).opacity(0.85)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 4)
                .padding(.top, 16)
                caption("Céu ao vivo")
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            ZStack(alignment: .topLeading) {
                Color(red: 0.04, green: 0.05, blue: 0.07)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(preview.time(now)).font(.system(size: 24, weight: .ultraLight))
                    Text(preview.date(now, place: .panel)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                }
                .foregroundStyle(.white)
                .padding(12)
                caption("Painel do Mac")
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [Color(red: 0.11, green: 0.14, blue: 0.2), Color(red: 0.05, green: 0.06, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(alignment: .leading, spacing: 8) {
                    widgetCard {
                        Text(preview.temperature(celsius: 23)).font(.system(size: 24, weight: .ultraLight))
                        Text("Poucas nuvens").font(.system(size: 10))
                    }
                    widgetCard {
                        Text(preview.date(now.addingTimeInterval(35 * 86_400), place: .panel)).font(.system(size: 11))
                        Text("daqui a 35 dias").font(.system(size: 9)).foregroundStyle(.white.opacity(0.6))
                    }
                }
                .foregroundStyle(.white)
                .padding(10)
                caption("Widgets")
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .frame(height: 140)
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
    }

    private func caption(_ text: LocalizedStringKey) -> some View {
        VStack {
            Spacer()
            HStack {
                Text(text).font(.system(size: 9)).foregroundStyle(.white.opacity(0.7))
                Spacer()
            }
        }
        .padding(8)
    }

    private func widgetCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 8) { content() }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.1)))
    }
}
