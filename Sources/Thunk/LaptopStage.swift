import SwiftUI
import ThunkCore

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let brass = Color(hex: 0xF2C46B)
    static let ink = Color(hex: 0x06282B)
}

extension Zone {
    var color: Color {
        switch self {
        case .screenLeft: Color(hex: 0xFF8370)
        case .screenRight: Color(hex: 0xFFC857)
        case .palmLeft: Color(hex: 0x5CD6F5)
        case .palmRight: Color(hex: 0xBCA2FF)
        }
    }
}

private enum Laptop {
    static let size = CGSize(width: 560, height: 440)
    static let lid = CGRect(x: 76, y: 6, width: 408, height: 270)
    static let display = lid.insetBy(dx: 9, dy: 9)
    static let deckTop = 284.0, deckBottom = 400.0

    static func left(_ y: Double) -> Double { 66 - 48 * (y - deckTop) / (deckBottom - deckTop) }
    static func onDeck(_ x0: Double, _ x1: Double, _ y0: Double, _ y1: Double, radius: Double) -> Path {
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: left(y) + x * (size.width - 2 * left(y)), y: y) }
        let c = [p(x0, y0), p(x1, y0), p(x1, y1), p(x0, y1)]
        var path = Path()
        path.move(to: CGPoint(x: (c[0].x + c[1].x) / 2, y: c[0].y))
        for i in [1, 2, 3, 0] { path.addArc(tangent1End: c[i], tangent2End: c[(i + 1) % 4], radius: radius) }
        path.closeSubpath()
        return path
    }
    static func zone(_ z: Zone) -> Path {
        let half = display.width / 2 - 2
        switch z {
        case .screenLeft:
            return UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 4, bottomTrailingRadius: 3, topTrailingRadius: 3)
                .path(in: CGRect(x: display.minX, y: display.minY, width: half, height: display.height))
        case .screenRight:
            return UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 4, topTrailingRadius: 9)
                .path(in: CGRect(x: display.maxX - half, y: display.minY, width: half, height: display.height))
        case .palmLeft: return onDeck(0.025, 0.325, 346, 394, radius: 7)
        case .palmRight: return onDeck(0.675, 0.975, 346, 394, radius: 7)
        }
    }
    static func centre(_ z: Zone?) -> CGPoint {
        guard let z else { return CGPoint(x: size.width / 2, y: 371) }
        let b = zone(z).boundingRect
        return CGPoint(x: b.midX, y: b.midY)
    }
}

private struct ZoneShape: Shape {
    let zone: Zone
    func path(in rect: CGRect) -> Path { Laptop.zone(zone) }
}

struct LaptopStage: View {
    @ObservedObject var engine: Engine

    private var teachingZone: Zone? { engine.lesson?.zone }
    private var live: Bool { engine.taught || engine.lesson != nil }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in drawBody(ctx) }
                ForEach(Zone.allCases, id: \.self) { zoneButton($0) }
                if live, engine.lesson == nil {
                    screenText(.screenLeft); screenText(.screenRight)
                } else if engine.lesson == nil {
                    wholeText
                }
                pulses.allowsHitTesting(false)
            }
            .frame(width: Laptop.size.width, height: Laptop.size.height)

            HStack(alignment: .top) {
                palmText(.palmLeft)
                Spacer()
                palmText(.palmRight)
            }
            .padding(.horizontal, 22)
            .frame(width: Laptop.size.width, height: 56, alignment: .top)
            .opacity(engine.taught && engine.lesson == nil ? 1 : 0)
        }
    }

    private func drawBody(_ ctx: GraphicsContext) {
        let shadow = Path(ellipseIn: CGRect(x: 26, y: 386, width: 508, height: 30))
        var soft = ctx; soft.addFilter(.blur(radius: 12)); soft.fill(shadow, with: .color(.black.opacity(0.45)))

        let metal = Gradient(colors: [Color(hex: 0xD6DEDC), Color(hex: 0x9FB0AE)])
        ctx.fill(Path(roundedRect: Laptop.lid, cornerRadius: 17), with: .color(Color(hex: 0xA9B8B6)))
        ctx.fill(Path(roundedRect: Laptop.lid.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 15.5), with: .color(.black))
        ctx.fill(Path(roundedRect: Laptop.display, cornerRadius: 9),
                 with: .linearGradient(Gradient(colors: [Color(hex: 0x0D3A3F), Color(hex: 0x07252A)]),
                                       startPoint: Laptop.display.origin, endPoint: CGPoint(x: 280, y: 276)))
        ctx.fill(Path(CGRect(x: 90, y: 276, width: 380, height: 8)), with: .color(Color(hex: 0x3E4C4B)))
        let lip = Laptop.onDeck(0, 1, Laptop.deckTop, Laptop.deckBottom + 7, radius: 9)
        ctx.fill(lip, with: .color(Color(hex: 0x6F8280)))
        ctx.fill(Laptop.onDeck(0, 1, Laptop.deckTop, Laptop.deckBottom, radius: 8),
                 with: .linearGradient(metal, startPoint: CGPoint(x: 0, y: 284), endPoint: CGPoint(x: 0, y: 400)))
        ctx.fill(Laptop.onDeck(0.075, 0.925, 289, 340, radius: 5), with: .color(Color(hex: 0x2A3534)))
        for row in 0..<5 {
            let y0 = 291.5 + Double(row) * 9.6, y1 = y0 + 7.8
            let keys: [Double] = row == 4 ? [1, 1, 1, 1.2, 5.6, 1.2, 1, 1, 1, 1] : [Double](repeating: 1, count: row == 0 ? 14 : 13)
            let unit = 0.834 / keys.reduce(0, +)
            var x = 0.083
            for k in keys {
                ctx.fill(Laptop.onDeck(x + 0.0025, x + k * unit - 0.0025, y0, y1, radius: 1.6), with: .color(Color(hex: 0x0E1615)))
                x += k * unit
            }
        }
        ctx.fill(Laptop.onDeck(0.345, 0.655, 346, 394, radius: 6), with: .color(Color(hex: 0xBECAC8)))
        ctx.stroke(Laptop.onDeck(0.345, 0.655, 346, 394, radius: 6), with: .color(.black.opacity(0.18)), lineWidth: 1)
    }

    private var pulses: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: engine.status != .listening)) { context in
            let trace = engine.trace, limit = engine.liveThreshold, hits = engine.hits
            Canvas { ctx, _ in
                let d = Laptop.display
                var inside = ctx
                inside.clip(to: Path(roundedRect: d, cornerRadius: 9))
                let top = max(limit * 2.4, trace.max() ?? 0), height = 46.0
                func y(_ g: Double) -> Double { d.maxY - 7 - g / top * height }
                var wave = Path()
                for (i, g) in trace.enumerated() {
                    let p = CGPoint(x: d.minX + d.width * Double(i) / Double(trace.count - 1), y: y(g))
                    i == 0 ? wave.move(to: p) : wave.addLine(to: p)
                }
                inside.stroke(wave, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                var line = Path()
                line.move(to: CGPoint(x: d.minX, y: y(limit))); line.addLine(to: CGPoint(x: d.maxX, y: y(limit)))
                inside.stroke(line, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))

                for h in hits {
                    let age = context.date.timeIntervalSince(h.date)
                    guard age >= 0, age < 1.1 else { continue }
                    let c = Laptop.centre(h.zone), flat = h.zone == .palmLeft || h.zone == .palmRight || h.zone == nil ? 0.42 : 1
                    for ring in 0..<3 {
                        let k = age - Double(ring) * 0.11
                        guard k > 0 else { continue }
                        let r = (1 - exp(-3.2 * k)) * (80 + 110 * h.strength)
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * flat, width: 2 * r, height: 2 * r * flat)),
                                   with: .color((h.zone?.color ?? .brass).opacity(max(0, 1 - k / 0.95))), lineWidth: 5 - 1.3 * Double(ring))
                    }
                }
                ctx.fill(UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5)
                    .path(in: CGRect(x: 252, y: d.minY - 1, width: 56, height: 11)), with: .color(.black))
            }
        }
        .accessibilityHidden(true)
    }

    private func zoneButton(_ z: Zone) -> some View {
        let teaching = engine.lesson != nil
        let on = teaching ? teachingZone == z : engine.taught ? engine.selected == z : false
        let lit = engine.fired.map { $0.zone == z } ?? false
        let color = live ? z.color : Color.brass
        let isScreen = z == .screenLeft || z == .screenRight
        return Button { engine.selected = z } label: {
            ZoneShape(zone: z)
                .fill(color.opacity(on ? (isScreen ? 0.34 : 0.95) : lit ? 0.6 : isScreen ? 0.07 : live ? 0.42 : 0.3))
                .overlay { ZoneShape(zone: z).stroke(color.opacity(on ? 1 : live ? 0.55 : 0), lineWidth: on ? 2.5 : 1) }
                .contentShape(ZoneShape(zone: z))
        }
        .buttonStyle(.plain)
        .disabled(teaching || !engine.taught)
        .opacity(teaching && !on ? 0.35 : 1)
        .animation(.snappy(duration: 0.2), value: on)
        .accessibilityLabel(z.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func screenText(_ z: Zone) -> some View {
        let b = Laptop.zone(z).boundingRect
        return VStack(alignment: .leading, spacing: 9) {
            Text(z.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(z.color)
            summaries(engine.actions(for: z), zone: z)
        }
        .padding(.horizontal, 14).padding(.top, 24)
        .frame(width: b.width, height: b.height - 60, alignment: .topLeading)
        .offset(x: b.minX, y: b.minY)
        .allowsHitTesting(false)
    }
    private func palmText(_ z: Zone) -> some View {
        Button { engine.selected = z } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(z.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(z.color)
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { row in
                        let a = engine.actions(for: z)[row]
                        HStack(spacing: 5) { KnockDots(count: row + 1); Image(systemName: a.kind.symbol).font(.system(size: 12)) }
                            .foregroundStyle(.white.opacity(a.kind == .none ? 0.4 : 0.9))
                            .help(a.summary)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func summaries(_ actions: [Action], zone: Zone?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 8) {
                    KnockDots(count: row + 1).frame(width: 22, alignment: .leading)
                    Text(actions[row].summary).font(.system(size: 13)).lineLimit(1)
                }
                .foregroundStyle(.white.opacity(actions[row].kind == .none ? 0.45 : 0.95))
            }
        }
    }
    private var wholeText: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Her yer").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.brass)
            summaries(engine.settings.everywhere, zone: nil)
        }
        .frame(width: Laptop.display.width - 52, height: 150, alignment: .topLeading)
        .offset(x: Laptop.display.minX + 26, y: Laptop.display.minY + 34)
        .allowsHitTesting(false)
    }
}

struct KnockDots: View {
    let count: Int
    var size = 5.0
    var body: some View {
        HStack(spacing: size * 0.6) { ForEach(0..<count, id: \.self) { _ in Circle().frame(width: size, height: size) } }
            .accessibilityHidden(true)
    }
}
