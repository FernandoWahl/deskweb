import DeskWebCore
import SwiftUI

/// Miniatura do Céu ao vivo (cena de pôr do sol do design), em escala da tela de 1440 pt.
struct SkyPreview: View {
    let settings: PageSettings
    let meta: String

    static let sunsetColors = [Color(hex: 0x241F4D), Color(hex: 0x6A3767), Color(hex: 0xD4605A), Color(hex: 0xF6A85C), Color(hex: 0xFBD38A)]
    private static let ridgeColors: [UInt32] = [0x7A3C5A, 0x4F2747, 0x2B1730]

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 1440
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: Self.sunsetColors, startPoint: .top, endPoint: .bottom)
                Circle()
                    .fill(Color(hex: 0xFFD08A))
                    .frame(width: 76 * scale, height: 76 * scale)
                    .shadow(color: Color(hex: 0xFF9650).opacity(0.7), radius: 40 * scale)
                    .position(x: 1308 * scale, y: geo.size.height - 320 * scale)
                let layers = PreviewLandscape.layers(settings.landscape)
                ForEach(0..<layers.count, id: \.self) { i in
                    Ridge(points: layers[i].points, smooth: layers[i].smooth)
                        .fill(Color(hex: Self.ridgeColors[min(i, 2)]))
                        .frame(height: 340 * scale)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                VStack(alignment: .leading, spacing: 4 * scale) {
                    if settings.skyClock {
                        Text("18:40").font(.system(size: 112 * scale, weight: .ultraLight)).tracking(-4 * scale)
                    }
                    if settings.skyDate {
                        Text("quinta-feira, 10 de dezembro").font(.system(size: 20 * scale, weight: .light)).padding(.top, 6 * scale)
                    }
                    if settings.skyPlace {
                        Text("\(settings.city) · Pôr do sol").font(.system(size: 14 * scale)).opacity(0.8)
                    }
                    if settings.skyContext && !meta.isEmpty {
                        Text(meta)
                            .font(.system(size: 12 * scale))
                            .padding(.horizontal, 12 * scale)
                            .padding(.vertical, 5 * scale)
                            .background(.white.opacity(0.12), in: Capsule())
                            .padding(.top, 8 * scale)
                    }
                }
                .foregroundStyle(.white)
                .padding(.leading, 64 * scale)
                .padding(.top, 56 * scale)
                if settings.info {
                    HStack(spacing: 48 * scale) {
                        ForEach([String(localized: "NASCER 05:14", bundle: .ui), String(localized: "PÔR 18:46", bundle: .ui), String(localized: "LUA · NOVA 4%", bundle: .ui)], id: \.self) { Text($0) }
                        Spacer()
                        Text("Hora dourada · pôr em 6 min").opacity(0.75)
                    }
                    .font(.system(size: 13 * scale, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 64 * scale)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, CGFloat(settings.infoBottom) * scale)
                }
            }
            .opacity(settings.opacity)
        }
        .background(LinearGradient(colors: [Color(red: 0.23, green: 0.36, blue: 0.48), Color(red: 0.42, green: 0.32, blue: 0.5)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }
}

/// Montanha do design: pontos num quadro de 1440×340, fechada até a base.
private struct Ridge: Shape {
    let points: [CGPoint]
    var smooth = false

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 1440, sy = rect.height / 340
        let pts = points.map { CGPoint(x: $0.x * sx, y: $0.y * sy) }
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: first)
        for i in 1..<max(pts.count, 1) {
            guard smooth else { path.addLine(to: pts[i]); continue }
            // Catmull-Rom, igual à página (smoothLine em landscapes.ts).
            let p0 = pts[max(i - 2, 0)], p1 = pts[i - 1], p2 = pts[i], p3 = pts[min(i + 1, pts.count - 1)]
            path.addCurve(to: p2,
                          control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Escolha da paisagem do Céu, com uma linha sobre o que ela tem.
struct LandscapeRow: View {
    @Binding var selection: SkyLandscape

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Paisagem")
                Text(selection.summary).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Paisagem", selection: $selection) {
                ForEach(SkyLandscape.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

/// Silhuetas simplificadas das paisagens para a prévia (o desenho completo, com animações, está na página).
/// Pontos num quadro de 1440×340, do fundo para a frente.
private enum PreviewLandscape {
    typealias Layer = (points: [CGPoint], smooth: Bool)

    static func layers(_ landscape: SkyLandscape) -> [Layer] {
        switch landscape {
        case .mountains:
            return mountains.map { ($0, false) }
        case .hills:
            return [curve([(0, 110), (240, 70), (520, 105), (800, 60), (1100, 100), (1440, 75)]),
                    curve([(0, 150), (300, 105), (640, 145), (960, 110), (1260, 140), (1440, 120)]),
                    curve([(0, 185), (360, 150), (760, 180), (1120, 150), (1440, 175)])]
        case .dunes:
            return [curve([(0, 140), (420, 108), (900, 140), (1300, 104), (1440, 118)]),
                    curve([(0, 172), (520, 136), (1020, 168), (1440, 142)]),
                    curve([(0, 190), (640, 160), (1200, 188), (1440, 176)])]
        case .field:
            return [curve([(0, 150), (360, 128), (760, 150), (1120, 124), (1440, 145)]),
                    curve([(0, 176), (420, 154), (900, 180), (1440, 160)]),
                    curve([(0, 198), (500, 182), (1000, 198), (1440, 188)])]
        case .sea:
            return [curve([(0, 112), (110, 100), (240, 124), (360, 146), (430, 150), (1440, 150)]),
                    wave(top: 196, amplitude: 4, wavelength: 180),
                    wave(top: 232, amplitude: 6, wavelength: 240)]
        case .lake:
            return [(mountains[0], false), (mountains[1], false), (points([(0, 200), (1440, 200)]), false)]
        case .city:
            return [skyline(seed: 3, width: 28...70, top: 60...135),
                    skyline(seed: 5, width: 40...90, top: 100...165),
                    skyline(seed: 9, width: 60...140, top: 172...200)]
        case .forest:
            return [trees(base: 150, height: 40, step: 16), trees(base: 182, height: 60, step: 24), trees(base: 205, height: 80, step: 34)]
        case .station:
            return [skyline(seed: 11, width: 32...68, top: 76...142),
                    curve([(0, 186), (520, 186), (620, 152), (720, 138), (820, 152), (920, 186), (1440, 186)]),
                    (points([(0, 204), (1440, 204)]), false)]
        }
    }

    private static let mountains: [[CGPoint]] = [
        points([(0, 120), (140, 70), (260, 110), (420, 40), (560, 100), (700, 60), (860, 120), (1010, 50), (1180, 105), (1310, 70), (1440, 100)]),
        points([(0, 140), (180, 90), (330, 130), (500, 75), (690, 135), (860, 95), (1040, 140), (1220, 90), (1440, 130)]),
        points([(0, 190), (220, 150), (460, 185), (720, 155), (980, 190), (1200, 160), (1440, 185)]),
    ]

    private static func points(_ list: [(CGFloat, CGFloat)]) -> [CGPoint] { list.map { CGPoint(x: $0.0, y: $0.1) } }
    private static func curve(_ list: [(CGFloat, CGFloat)]) -> Layer { (points(list), true) }

    private static func wave(top: CGFloat, amplitude: CGFloat, wavelength: CGFloat) -> Layer {
        let pts = stride(from: CGFloat(0), through: 1440, by: wavelength / 4).map {
            CGPoint(x: $0, y: top + amplitude * sin($0 / wavelength * 2 * .pi))
        }
        return (pts, true)
    }

    /// Prédios em degraus; sorteio fixo para a prévia não mudar a cada redesenho.
    private static func skyline(seed: UInt64, width: ClosedRange<CGFloat>, top: ClosedRange<CGFloat>) -> Layer {
        var state = seed
        func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(state >> 33) / CGFloat(UInt32.max >> 1)
        }
        var pts: [CGPoint] = [], x: CGFloat = 0
        while x < 1440 {
            let w = width.lowerBound + next() * (width.upperBound - width.lowerBound)
            let y = top.lowerBound + next() * (top.upperBound - top.lowerBound)
            pts += [CGPoint(x: x, y: y), CGPoint(x: min(x + w, 1440), y: y)]
            x += w
        }
        return (pts, false)
    }

    /// Serra de triângulos sobre uma base, como fileiras de pinheiros.
    private static func trees(base: CGFloat, height: CGFloat, step: CGFloat) -> Layer {
        var pts = [CGPoint(x: 0, y: base)], x: CGFloat = 0, i = 0
        while x < 1440 {
            let h = height * (i % 3 == 0 ? 1 : i % 3 == 1 ? 0.75 : 0.88)
            pts += [CGPoint(x: x + step / 2, y: base - h), CGPoint(x: x + step, y: base)]
            x += step; i += 1
        }
        return (pts, false)
    }
}

/// Miniatura do Painel do Mac: relógio e os cartões ligados, na disposição escolhida.
struct PanelPreview: View {
    let settings: PageSettings

    static let background = LinearGradient(colors: [Color(red: 0.07, green: 0.08, blue: 0.11), Color(red: 0.03, green: 0.04, blue: 0.06)],
                                           startPoint: .top, endPoint: .bottom)

    var body: some View {
        GeometryReader { geo in
            let column = settings.panelLayout == .column
            ZStack(alignment: column ? .topTrailing : .center) {
                Self.background
                if column && settings.panelClock {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("18:40").font(.system(size: 26, weight: .ultraLight)).foregroundStyle(.white)
                        Text("sexta-feira, 11 de dezembro").font(.system(size: 6)).foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.leading, 12)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                VStack(alignment: column ? .leading : .center, spacing: 6) {
                    if settings.panelClock && !column {
                        Text("18:40").font(.system(size: column ? 16 : 22, weight: .ultraLight)).foregroundStyle(.white)
                    }
                    if settings.panelGroups.isEmpty {
                        Text("Nenhum cartão ligado").font(.caption2).foregroundStyle(.white.opacity(0.5))
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(column ? 76 : 50), spacing: 4),
                                                 count: column ? 1 : Self.columns(settings.panelGroups.count)),
                                  spacing: 4) {
                            ForEach(settings.panelGroups) { group in
                                card(group, compact: column)
                            }
                        }
                    }
                }
                .padding(column ? EdgeInsets(top: 24, leading: 0, bottom: 0, trailing: 12) : EdgeInsets())
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
        .opacity(settings.opacity)
    }

    /// O mesmo da página: até 4 numa linha, 5 e 6 em 3 colunas, 7 e 8 em 4.
    static func columns(_ count: Int) -> Int {
        count <= 4 ? max(1, count) : count <= 6 ? 3 : 4
    }

    private func card(_ group: MetricGroup, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(group.title).font(.system(size: 6, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 0)
            if settings.panelCharts {
                Path { path in
                    let ys: [CGFloat] = [0.6, 0.4, 0.55, 0.3, 0.45, 0.2, 0.35]
                    for (i, y) in ys.enumerated() {
                        let point = CGPoint(x: CGFloat(i) * 7, y: y * 10)
                        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }
                .stroke(group.tint, lineWidth: 1)
                .frame(height: 10)
            } else {
                Capsule().fill(group.tint).frame(width: 24, height: 2)
            }
        }
        .padding(4)
        .frame(height: compact ? 36 : 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 3))
    }
}

struct PagePreview: View {
    let settings: PageSettings
    let meta: String

    var body: some View {
        ZStack {
            // simula o papel de parede do macOS por trás
            LinearGradient(colors: [Color(red: 0.23, green: 0.36, blue: 0.48), Color(red: 0.42, green: 0.32, blue: 0.5)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            ZStack {
                Color(red: 0.055, green: 0.067, blue: 0.086)
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    VStack(spacing: 6) {
                        if settings.context && !meta.isEmpty {
                            Text(meta)
                                .font(.system(size: 10))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if settings.clock {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(timeline.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                                    .font(.system(size: 52, weight: .ultraLight))
                                if settings.seconds {
                                    Text(timeline.date, format: .dateTime.second(.twoDigits))
                                        .font(.system(size: 18, weight: .light))
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }
                            .monospacedDigit()
                        }
                        if settings.date {
                            Text(timeline.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "pt_BR"))).capitalizedFirst)
                                .font(.system(size: 12, weight: .light))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .foregroundStyle(.white)
                }
            }
            .opacity(settings.opacity)
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Monitoramento
