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
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var opened = false

    private var teachingZone: Zone? { engine.lesson?.zone }
    private var live: Bool { engine.taught || engine.lesson != nil }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in drawBase(ctx) }.allowsHitTesting(false)
                ForEach([Zone.palmLeft, .palmRight], id: \.self) { zoneButton($0) }
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, _ in drawLid(ctx) }.allowsHitTesting(false)
                    ForEach([Zone.screenLeft, .screenRight], id: \.self) { zoneButton($0) }
                    if engine.lesson == nil, !engine.correcting {
                        if engine.taught { screenText(.screenLeft); screenText(.screenRight) } else { wholeText }
                    }
                    trace.allowsHitTesting(false)
                }
                .rotation3DEffect(.degrees(opened ? 0 : -86), axis: (x: 1, y: 0, z: 0), anchor: UnitPoint(x: 0.5, y: 280 / Laptop.size.height), perspective: 0.45)
                ForEach(engine.hits) { Ripple(hit: $0) }.allowsHitTesting(false)
            }
            .frame(width: Laptop.size.width, height: Laptop.size.height)
            .keyframeAnimator(initialValue: 0.0, trigger: engine.hits.last?.id) { view, push in
                view.rotationEffect(.degrees(push * side * 1.6), anchor: .bottom).offset(y: abs(push) * 7)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(calm ? 0 : 1, duration: 0.06)
                    SpringKeyframe(0, duration: 0.55, spring: .bouncy(duration: 0.4, extraBounce: 0.2))
                }
            }
            .onAppear { withAnimation(calm ? nil : .spring(duration: 0.9, bounce: 0.22).delay(0.12)) { opened = true } }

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

    private var side: Double {
        switch engine.hits.last?.zone {
        case .screenLeft, .palmLeft: -1
        case .screenRight, .palmRight: 1
        case nil: 0
        }
    }

    private func drawLid(_ ctx: GraphicsContext) {
        ctx.fill(Path(roundedRect: Laptop.lid, cornerRadius: 17), with: .color(Color(hex: 0xA9B8B6)))
        ctx.fill(Path(roundedRect: Laptop.lid.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 15.5), with: .color(.black))
        ctx.fill(Path(roundedRect: Laptop.display, cornerRadius: 9),
                 with: .linearGradient(Gradient(colors: [Color(hex: 0x0D3A3F), Color(hex: 0x07252A)]),
                                       startPoint: Laptop.display.origin, endPoint: CGPoint(x: 280, y: 276)))
    }

    private func drawBase(_ ctx: GraphicsContext) {
        let shadow = Path(ellipseIn: CGRect(x: 26, y: 386, width: 508, height: 30))
        var soft = ctx; soft.addFilter(.blur(radius: 12)); soft.fill(shadow, with: .color(.black.opacity(0.45)))

        let metal = Gradient(colors: [Color(hex: 0xD6DEDC), Color(hex: 0x9FB0AE)])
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

    private var trace: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: engine.status != .listening || !engine.visible)) { _ in
            TraceLine(values: engine.trace, limit: engine.liveThreshold)
        }
        .frame(width: Laptop.display.width, height: Laptop.display.height)
        .clipShape(.rect(cornerRadius: 9))
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5).fill(.black).frame(width: 56, height: 11).offset(y: -1)
        }
        .offset(x: Laptop.display.minX, y: Laptop.display.minY)
        .accessibilityHidden(true)
    }

    private func zoneButton(_ z: Zone) -> some View {
        let teaching = engine.lesson != nil
        let on = teaching ? teachingZone == z : engine.correcting ? false : engine.taught ? engine.selected == z : false
        let lit = engine.fired.map { $0.zone == z } ?? false
        let color = live ? z.color : Color.brass
        let isScreen = z == .screenLeft || z == .screenRight
        return Button { if engine.correcting { engine.correct(to: z) } else { engine.selected = z } } label: {
            ZoneShape(zone: z)
                .fill(color.opacity(on ? (isScreen ? 0.34 : 0.95) : lit ? 0.6 : isScreen ? 0.07 : live ? 0.42 : 0.3))
                .overlay { ZoneShape(zone: z).stroke(color.opacity(on ? 1 : live ? 0.55 : 0), lineWidth: on ? 2.5 : 1) }
                .overlay {
                    if engine.correcting || (teaching && on) {
                        ZoneShape(zone: z).fill(color).phaseAnimator([0.12, 0.5]) { $0.opacity($1) } animation: { _ in .easeInOut(duration: 0.7) }
                    }
                }
                .overlay { if engine.correcting, isScreen { Text(z.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).position(Laptop.centre(z)) } }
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
        Button { if engine.correcting { engine.correct(to: z) } else { engine.selected = z } } label: {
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
            Text("Anywhere").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.brass)
            summaries(engine.settings.everywhere, zone: nil)
        }
        .frame(width: Laptop.display.width - 52, height: 150, alignment: .topLeading)
        .offset(x: Laptop.display.minX + 26, y: Laptop.display.minY + 34)
        .allowsHitTesting(false)
    }
}

private struct TraceLine: View {
    let values: [Double]
    let limit: Double
    var body: some View {
        let top = max(limit * 2.4, values.max() ?? 0)
        ZStack {
            LineShape(values: values, top: top).stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            LineShape(values: [limit, limit], top: top).stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
    }
}

private struct LineShape: Shape {
    let values: [Double]
    let top: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        for (i, v) in values.enumerated() {
            let at = CGPoint(x: r.minX + r.width * Double(i) / Double(max(1, values.count - 1)), y: r.maxY - 7 - v / top * 46)
            i == 0 ? p.move(to: at) : p.addLine(to: at)
        }
        return p
    }
}

private struct Ripple: View {
    let hit: Hit
    @State private var grown = false
    var body: some View {
        let flat = hit.zone == .screenLeft || hit.zone == .screenRight ? 1 : 0.42
        let size = 170 + 200 * hit.strength
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Ellipse().stroke((hit.zone?.color ?? .brass), lineWidth: grown ? 1 : 6)
                    .frame(width: size, height: size * flat)
                    .scaleEffect(grown ? 1 : 0.05)
                    .opacity(grown ? 0 : 1)
                    .animation(.easeOut(duration: 0.95).delay(Double(i) * 0.11), value: grown)
            }
        }
        .position(Laptop.centre(hit.zone))
        .onAppear { grown = true }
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
