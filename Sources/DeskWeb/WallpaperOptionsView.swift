import DeskWebCore
import SwiftUI

/// Renderiza dinamicamente os controles nativos das `options` declaradas no bloco `<wallpaper>`
/// (toggle, select, range, number, text, multiselect, city, color), respeitando `group` e `when`.
struct WallpaperOptionsView: View {
    let manifest: WallpaperManifest
    @Binding var values: [String: WallpaperOptionValue]

    private var resolved: [String: WallpaperOptionValue] {
        manifest.resolvedOptions(from: values)
    }

    private var groups: [(name: String?, specs: [WallpaperOptionSpec])] {
        let visible = manifest.options.filter { $0.isVisible(with: resolved) }
        var order: [String?] = []
        var map: [String?: [WallpaperOptionSpec]] = [:]
        for spec in visible {
            if map[spec.group] == nil { order.append(spec.group) }
            map[spec.group, default: []].append(spec)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                VStack(alignment: .leading, spacing: 10) {
                    if let name = group.name {
                        Text(name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(group.specs) { spec in
                            optionRow(spec)
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    @ViewBuilder
    private func optionRow(_ spec: WallpaperOptionSpec) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            switch spec.type {
            case .toggle:
                Toggle(spec.label, isOn: boolBinding(for: spec))
            case .text:
                HStack {
                    Text(spec.label)
                    Spacer()
                    TextField(spec.placeholder ?? "", text: stringBinding(for: spec))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                }
            case .number:
                HStack {
                    Text(spec.label)
                    Spacer()
                    TextField("", value: doubleBinding(for: spec), format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    if let unit = spec.unit {
                        Text(unit).font(.caption).foregroundStyle(.secondary)
                    }
                }
            case .range:
                let lo = spec.min ?? 0
                let hi = spec.max ?? 100
                let current = doubleBinding(for: spec).wrappedValue
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(spec.label)
                        Spacer()
                        Text(verbatim: "\(Int(current.rounded()))\(spec.unit.map { " \($0)" } ?? "")")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if let step = spec.step, step > 0 {
                        Slider(value: doubleBinding(for: spec), in: lo...hi, step: step)
                    } else {
                        Slider(value: doubleBinding(for: spec), in: lo...hi)
                    }
                }
            case .select:
                HStack {
                    Text(spec.label)
                    Spacer()
                    Picker(spec.label, selection: stringBinding(for: spec)) {
                        ForEach(spec.choices ?? [], id: \.value) { choice in
                            Text(choice.label).tag(choice.value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            case .multiselect:
                VStack(alignment: .leading, spacing: 6) {
                    Text(spec.label)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 6) {
                        ForEach(spec.choices ?? [], id: \.value) { choice in
                            Toggle(choice.label, isOn: multiBinding(for: spec, value: choice.value))
                        }
                    }
                }
            case .city:
                WallpaperCityField(label: spec.label, value: cityBinding(for: spec))
            case .color:
                HStack {
                    Text(spec.label)
                    Spacer()
                    TextField(text: stringBinding(for: spec), prompt: Text(verbatim: "#ffffff")) {
                        EmptyView()
                    }
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                }
            }
            if let help = spec.help {
                Text(help).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func boolBinding(for spec: WallpaperOptionSpec) -> Binding<Bool> {
        Binding(
            get: { resolved[spec.key]?.bool ?? spec.default.bool ?? false },
            set: { values[spec.key] = .bool($0) }
        )
    }

    private func stringBinding(for spec: WallpaperOptionSpec) -> Binding<String> {
        Binding(
            get: { resolved[spec.key]?.string ?? spec.default.string ?? "" },
            set: { values[spec.key] = .string($0) }
        )
    }

    private func doubleBinding(for spec: WallpaperOptionSpec) -> Binding<Double> {
        Binding(
            get: { resolved[spec.key]?.number ?? spec.default.number ?? spec.min ?? 0 },
            set: { values[spec.key] = .number($0) }
        )
    }

    private func multiBinding(for spec: WallpaperOptionSpec, value item: String) -> Binding<Bool> {
        Binding(
            get: { (resolved[spec.key]?.list ?? spec.default.list ?? []).contains(item) },
            set: { on in
                var list = resolved[spec.key]?.list ?? spec.default.list ?? []
                if on {
                    if !list.contains(item) { list.append(item) }
                } else {
                    list.removeAll { $0 == item }
                }
                values[spec.key] = .list(list)
            }
        )
    }

    private func currentCity(for spec: WallpaperOptionSpec) -> WallpaperCityValue {
        resolved[spec.key]?.city ?? spec.default.city ?? WallpaperCityValue(city: "São Paulo", lat: -23.5505, lon: -46.6333)
    }

    private func cityBinding(for spec: WallpaperOptionSpec) -> Binding<WallpaperCityValue> {
        Binding(
            get: { currentCity(for: spec) },
            set: { values[spec.key] = .city($0) }
        )
    }
}

private struct WallpaperCityField: View {
    let label: String
    @Binding var value: WallpaperCityValue
    @StateObject private var search = CitySearch()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
            HStack(spacing: 8) {
                TextField("Cidade", text: $search.query, prompt: Text("Cidade, bairro ou endereço"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { search.search() }
                Button("Buscar") { search.search() }
                    .disabled(search.query.trimmingCharacters(in: .whitespaces).isEmpty)
                if search.searching { ProgressView().controlSize(.small) }
            }
            if !search.results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(search.results.enumerated()), id: \.element.id) { offset, result in
                        if offset > 0 { Divider() }
                        Button {
                            value = WallpaperCityValue(city: result.city, lat: result.latitude, lon: result.longitude)
                            search.clear()
                            search.query = ""
                        } label: {
                            HStack {
                                Text(result.label)
                                Spacer()
                                Text(Self.coordinates(result.latitude, result.longitude))
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.separator))
            }
            if let message = search.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(.secondary)
                Text(value.city).fontWeight(.medium)
                Text(Self.coordinates(value.lat, value.lon))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private static func coordinates(_ lat: Double, _ lon: Double) -> String {
        let ns = lat >= 0 ? "N" : "S"
        let ew = lon >= 0 ? "E" : "W"
        return String(format: "%.2f° %@, %.2f° %@", abs(lat), ns, abs(lon), ew)
    }
}
