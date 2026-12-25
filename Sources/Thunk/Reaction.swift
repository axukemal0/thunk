import AppKit
import SwiftUI
import ThunkCore

enum EffectStyle: String, Codable, CaseIterable, Identifiable {
    case fireworks, crack, peek, vortex, bounce, wave, surprise
    var id: String { rawValue }
    var title: String {
        switch self {
        case .fireworks: "Havai fişek"
        case .crack: "Cam çatlağı"
        case .peek: "Kim o?"
        case .vortex: "Girdap"
        case .bounce: "Zıplayanlar"
        case .wave: "Tribün dalgası"
        case .surprise: "Sürpriz"
        }
    }
    var symbol: String {
        switch self {
        case .fireworks: "fireworks"
        case .crack: "burst"
        case .peek: "eyes"
        case .vortex: "hurricane"
        case .bounce: "basketball"
        case .wave: "water.waves"
        case .surprise: "dice"
        }
    }
    var duration: Double {
        switch self {
        case .fireworks: 2.9
        case .crack: 2.6
        case .peek: 2.6
        case .vortex: 2.4
        case .bounce: 3.4
        case .wave: 2.8
        case .surprise: 0
        }
    }
}

private struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func r(_ range: ClosedRange<Double>) -> Double { .random(in: range, using: &self) }
}

struct EffectScene {
    let style: EffectStyle
    let emoji: [String]
    let zone: Zone?
    let size: CGSize
    let seed: UInt64

    init(_ style: EffectStyle, emoji text: String, zone: Zone?, size: CGSize, seed: UInt64 = .random(in: 0 ... .max)) {
        self.style = style == .surprise ? EffectStyle.allCases.filter { $0 != .surprise }.randomElement()! : style
        let list = text.filter { !$0.isWhitespace }.map(String.init)
        emoji = list.isEmpty ? ["🎉"] : list
        self.zone = zone; self.size = size; self.seed = seed
    }

    var origin: CGPoint {
        switch zone {
        case .screenLeft: CGPoint(x: size.width * 0.05, y: size.height * 0.42)
        case .screenRight: CGPoint(x: size.width * 0.95, y: size.height * 0.42)
        case .palmLeft: CGPoint(x: size.width * 0.2, y: size.height)
        case .palmRight: CGPoint(x: size.width * 0.8, y: size.height)
        case nil: CGPoint(x: size.width * 0.5, y: size.height)
        }
    }
    private var fromRight: Bool { zone == .screenRight || zone == .palmRight }
    private var unit: Double { size.height / 980 }

    func draw(_ ctx: GraphicsContext, _ t: Double) {
        guard t >= 0, t <= style.duration else { return }
        let glyphs = emoji.map { ctx.resolve(Text($0).font(.system(size: 100))) }
        var dice = Dice(state: seed)
        let pen = Pen(ctx: ctx, glyphs: glyphs)
        switch style {
        case .fireworks: fireworks(pen, t, &dice)
        case .crack: crack(pen, t, &dice)
        case .peek: peek(pen, t)
        case .vortex: vortex(pen, t, &dice)
        case .bounce: bounce(pen, t, &dice)
        case .wave: wave(pen, t)
        case .surprise: break
        }
    }

    private struct Pen {
        let ctx: GraphicsContext
        let glyphs: [GraphicsContext.ResolvedText]
        func stamp(_ i: Int, at p: CGPoint, size: Double, angle: Double = 0, squash: Double = 1, opacity: Double = 1) {
            guard opacity > 0.01, size > 1 else { return }
            var c = ctx
            c.opacity = min(1, opacity)
            c.translateBy(x: p.x, y: p.y)
            c.scaleBy(x: size / 100 * (2 - squash), y: size / 100 * squash)
            c.rotate(by: .radians(angle))
            c.draw(glyphs[i % glyphs.count], at: .zero)
        }
    }

    private func fireworks(_ pen: Pen, _ t: Double, _ d: inout Dice) {
        for rocket in 0..<4 {
            d = Dice(state: seed &+ UInt64(rocket) &* 7919)
            let start = Double(rocket) * 0.32
            let flight = 0.55
            let target = CGPoint(x: size.width * (0.18 + 0.213 * Double((rocket * 2 + 1) % 4)) + d.r(-60...60) * unit,
                                 y: size.height * d.r(0.2...0.42))
            let hue = d.r(0...1)
            let count = 14
            let reach = d.r(190...270) * unit
            let twist = d.r(0...6.28)
            let u = t - start
            if u < 0 { continue }
            func path(_ k: Double) -> CGPoint {
                let e = 1 - pow(1 - k, 2.2)
                return CGPoint(x: origin.x + (target.x - origin.x) * k, y: origin.y + (target.y - origin.y) * e)
            }
            if u < flight {
                for s in 0..<14 {
                    let k = u / flight - Double(s) * 0.022
                    guard k > 0 else { continue }
                    let p = path(k), r = (7 - Double(s) * 0.45) * unit
                    pen.ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(Color(hue: hue, saturation: 0.5, brightness: 1).opacity(0.8 - Double(s) * 0.055)))
                }
                pen.stamp(rocket, at: path(u / flight), size: 56 * unit)
            } else {
                let b = u - flight, life = 1.35
                guard b < life else { continue }
                if b < 0.18 {
                    let r = (60 + 900 * b) * unit
                    pen.ctx.fill(Path(ellipseIn: CGRect(x: target.x - r, y: target.y - r, width: 2 * r, height: 2 * r)),
                                 with: .radialGradient(Gradient(colors: [.white.opacity(0.9 * (1 - b / 0.18)), .clear]),
                                                       center: target, startRadius: 0, endRadius: r))
                }
                let out = 1 - exp(-4.5 * b), fall = 210 * b * b * unit, fade = min(1, (life - b) / 0.45)
                for ring in 0..<2 {
                    let n = ring == 0 ? count : count / 2, rr = reach * (ring == 0 ? 1 : 0.5)
                    for i in 0..<n {
                        let a = twist + Double(i) / Double(n) * 2 * .pi + Double(ring) * 0.3
                        let p = CGPoint(x: target.x + cos(a) * rr * out, y: target.y + sin(a) * rr * out + fall)
                        pen.stamp(rocket + ring, at: p, size: (ring == 0 ? 46 : 34) * unit * (0.4 + 0.6 * out),
                                  angle: a + .pi / 2 + b * 1.5, opacity: fade)
                    }
                }
                for i in 0..<26 {
                    let a = d.r(0...6.28), v = d.r(0.5...1.35), tw = d.r(0...6.28)
                    let p = CGPoint(x: target.x + cos(a) * reach * v * out, y: target.y + sin(a) * reach * v * out + fall * 1.3)
                    let r = 3.2 * unit
                    pen.ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(Color(hue: hue + Double(i % 3) * 0.06, saturation: 0.45, brightness: 1)
                                    .opacity(fade * (0.55 + 0.45 * sin(b * 22 + tw)))))
                }
            }
        }
    }

    private func crack(_ pen: Pen, _ t: Double, _ d: inout Dice) {
        var c = origin
        if zone == nil { c = CGPoint(x: size.width / 2, y: size.height * 0.45) }
        if zone == .palmLeft || zone == .palmRight { c.y = size.height * 0.86 }
        c.x += fromRight ? -70 * unit : zone == nil ? 0 : 70 * unit
        let grow = min(1, t / 0.11), heal = min(1, max(0, (style.duration - t) / 0.5))
        let arms = 13
        var spokes: [[CGPoint]] = []
        for i in 0..<arms {
            let base = (Double(i) + d.r(-0.3...0.3)) / Double(arms) * 2 * .pi
            let length = d.r(260...620) * unit
            var p = c, a = base, line = [c]
            for _ in 0..<7 {
                a = base + d.r(-0.28...0.28)
                p = CGPoint(x: p.x + cos(a) * length / 7, y: p.y + sin(a) * length / 7)
                line.append(p)
            }
            spokes.append(line)
        }
        var glass = Path()
        for line in spokes {
            let shown = grow * Double(line.count - 1)
            glass.move(to: c)
            for i in 1..<line.count where Double(i) <= shown + 0.001 { glass.addLine(to: line[i]) }
        }
        if grow >= 1 {
            for ring in [1, 2, 4] {
                for i in 0..<arms where d.r(0...1) < 0.8 {
                    glass.move(to: spokes[i][ring]); glass.addLine(to: spokes[(i + 1) % arms][ring])
                }
            }
        }
        var under = pen.ctx; under.translateBy(x: 1.5, y: 2)
        under.stroke(glass, with: .color(.black.opacity(0.55 * heal)), lineWidth: 4.5 * unit)
        pen.ctx.stroke(glass, with: .color(.white.opacity(0.95 * heal)), lineWidth: 2.8 * unit)
        if t < 0.2 {
            let r = 260 * unit
            pen.ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                         with: .radialGradient(Gradient(colors: [.white.opacity(1 - t / 0.2), .clear]), center: c, startRadius: 0, endRadius: r))
        }
        let hole = 34 * unit * grow * heal
        pen.ctx.fill(Path(ellipseIn: CGRect(x: c.x - hole, y: c.y - hole, width: 2 * hole, height: 2 * hole)), with: .color(.black.opacity(0.85 * heal)))
        let inward = zone == nil ? 0 : fromRight ? -1.0 : 1.0
        for i in 0..<34 {
            let u = t - 0.22 - Double(i) * 0.028
            let vx = (inward * 330 + d.r(-420...420)) * unit, vy = -d.r(420...1050) * unit
            let s = d.r(40...78) * unit, spin = d.r(-5...5)
            guard u > 0 else { continue }
            let p = CGPoint(x: c.x + vx * u, y: c.y + vy * u + 1100 * unit * u * u)
            pen.stamp(i, at: p, size: s * min(1, 0.2 + u * 5), angle: spin * u)
        }
    }

    private func peek(_ pen: Pen, _ t: Double) {
        let big = 420 * unit
        func ease(_ x: Double) -> Double { let k = min(1, max(0, x)); return k * k * (3 - 2 * k) }
        let pop = t < 0.45 ? 1 - pow(1 - t / 0.45, 3) * cos(t * 9) : 1
        let shown = pop * (1 - ease((t - 2.1) / 0.4))
        let look = 0.16 * sin(max(0, t - 0.6) * 5.2) * (t > 0.6 && t < 2.1 ? 1 : 0)
        switch zone {
        case .screenLeft, .screenRight:
            let s = zone == .screenLeft ? 1.0 : -1.0
            let edge = zone == .screenLeft ? 0 : size.width
            pen.stamp(0, at: CGPoint(x: edge + s * (-big * 0.6 + big * 0.92 * shown), y: size.height * 0.45 + look * 160 * unit),
                      size: big, angle: s * (0.45 + look))
        default:
            let x = zone == nil ? size.width / 2 : origin.x
            pen.stamp(0, at: CGPoint(x: x + look * 260 * unit, y: size.height + big * 0.6 - big * 0.98 * shown), size: big, angle: look)
        }
        for i in 0..<5 {
            let u = t - 0.75 - Double(i) * 0.12
            guard u > 0, t < 2.45 else { continue }
            let hop = abs(sin(min(u, 1.3) * 6)) * exp(-u * 1.2)
            let side = fromRight ? -1.0 : 1.0
            let start = zone == nil ? size.width / 2 + big * 0.7 : zone == .screenLeft || zone == .screenRight ? (fromRight ? size.width - 90 * unit : 90 * unit) : origin.x + side * big * 0.65
            let y = size.height - (46 + hop * 170) * unit + ease((t - 2.05) / 0.35) * 160 * unit
            pen.stamp(i + 1, at: CGPoint(x: start + side * Double(i) * 105 * unit, y: y), size: 84 * unit * min(1, u * 6), angle: hop * 0.4 * side)
        }
    }

    private func vortex(_ pen: Pen, _ t: Double, _ d: inout Dice) {
        let centre = CGPoint(x: size.width / 2, y: size.height * 0.46)
        let collapse = 1.75
        let arms = 3, n = 54
        if t < collapse {
            let k = t / collapse
            for i in 0..<n {
                let lag = Double(i / arms) / Double(n / arms)
                let jitter = d.r(0.92...1.08)
                let enter = min(1, max(0, (t - lag * 0.45) / 0.5))
                guard enter > 0 else { continue }
                let e = 1 - pow(1 - enter, 3)
                let r = (90 + 400 * lag) * unit * jitter * (1 - pow(k, 5))
                let a = Double(i % arms) / Double(arms) * 2 * .pi + lag * 4.2 + (fromRight ? -1 : 1) * (t * 3 + pow(k, 4) * 9)
                let onRing = CGPoint(x: centre.x + cos(a) * r * 1.25, y: centre.y + sin(a) * r * 0.82)
                let p = CGPoint(x: origin.x + (onRing.x - origin.x) * e, y: origin.y + (onRing.y - origin.y) * e)
                pen.stamp(i, at: p, size: (34 + 40 * lag) * unit * (1 - 0.6 * pow(k, 5)), angle: a + .pi / 2, opacity: enter * 1.5)
            }
        } else {
            let u = t - collapse, fade = 1 - u / (style.duration - collapse)
            let r = (40 + 1500 * u) * unit
            pen.ctx.stroke(Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r)),
                           with: .color(.white.opacity(0.7 * fade)), lineWidth: 14 * unit * fade)
            pen.stamp(0, at: centre, size: 330 * unit * (1 + 0.25 * sin(min(1, u * 5) * .pi)) * min(1, u * 9), opacity: fade * 2)
            for i in 0..<20 {
                let a = Double(i) / 20 * 2 * .pi, rr = 640 * unit * (1 - exp(-5 * u))
                pen.stamp(i, at: CGPoint(x: centre.x + cos(a) * rr * 1.2, y: centre.y + sin(a) * rr * 0.8), size: 50 * unit, angle: a + u * 6, opacity: fade * 1.4)
            }
        }
    }

    private func bounce(_ pen: Pen, _ t: Double, _ d: inout Dice) {
        let gravity = 2600 * unit
        for i in 0..<26 {
            let s = d.r(54...112) * unit
            let direction = zone == nil ? (i % 2 == 0 ? 1.0 : -1.0) : fromRight ? -1 : 1
            let vx = direction * d.r(120...820) * unit
            let up = d.r(900...1750) * unit
            var u = t - Double(i) * 0.045
            guard u > 0 else { continue }
            let floor = size.height - s * 0.5
            let y0 = min(origin.y, floor)
            let x = origin.x + vx * u
            var v = up, y = y0, squash = 1.0
            let first = (up + (up * up + 2 * gravity * (floor - y0)).squareRoot()) / gravity
            if u < first { y = y0 - v * u + 0.5 * gravity * u * u } else {
                u -= first
                v = (gravity * first - up) * 0.62
                while v > 60 * unit, u > 2 * v / gravity { u -= 2 * v / gravity; v *= 0.62 }
                y = v > 60 * unit ? floor - v * u + 0.5 * gravity * u * u : floor
                let near = min(u, max(0, 2 * v / gravity - u))
                squash = 1 - 0.3 * max(0, 1 - near / 0.05) * min(1, v / (700 * unit))
            }
            let fade = min(1, (style.duration - t) / 0.4)
            pen.stamp(i, at: CGPoint(x: x, y: y + (1 - squash) * s * 0.5), size: s, angle: vx * (t - Double(i) * 0.045) / (s * 1.4), squash: squash, opacity: fade)
        }
    }

    private func wave(_ pen: Pen, _ t: Double) {
        let step = 74 * unit, columns = Int(size.width / step) + 2
        let enter = min(1, t / 0.3), leave = min(1, max(0, (style.duration - t) / 0.35))
        for row in 0..<3 {
            for i in 0..<columns {
                let x = (Double(i) + (row % 2 == 0 ? 0 : 0.5)) * step
                let distance = zone == nil ? abs(x - size.width / 2) * 2 : fromRight ? size.width - x : x
                var lift = 0.0
                for pass in 0..<2 {
                    let front = (t - 0.25 - Double(pass) * 0.95) * size.width * 1.15
                    let q = (front - distance) / (330 * unit)
                    lift = max(lift, exp(-q * q))
                }
                let base = size.height + 90 * unit - Double(2 - row) * 46 * unit - 70 * unit * enter * leave
                pen.stamp(i + row, at: CGPoint(x: x, y: base - lift * 230 * unit + (1 - enter * leave) * 160 * unit),
                          size: (70 + 22 * lift) * unit, angle: lift * 0.25 * sin(t * 18 + Double(i)))
            }
        }
    }
}

struct EffectView: View {
    let scene: EffectScene
    let start = Date()
    var body: some View {
        TimelineView(.animation) { context in
            Canvas { ctx, _ in scene.draw(ctx, context.date.timeIntervalSince(start)) }
        }
    }
}

@MainActor enum Reaction {
    private static var windows: [NSWindow] = []

    static func play(_ style: EffectStyle, emoji: String, from zone: Zone?) {
        let builtIn = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID).map { CGDisplayIsBuiltin($0) != 0 } ?? false
        }
        guard windows.count < 3, let screen = builtIn ?? NSScreen.main else { return }
        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.level = .statusBar
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let scene = EffectScene(style, emoji: emoji, zone: zone, size: screen.frame.size)
        var life = scene.style.duration
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            life = 1.2
            w.contentView = NSHostingView(rootView: Text(scene.emoji[0]).font(.system(size: 160)).frame(maxWidth: .infinity, maxHeight: .infinity))
        } else {
            w.contentView = NSHostingView(rootView: EffectView(scene: scene).ignoresSafeArea())
        }
        w.setFrame(screen.frame, display: true)
        windows.append(w)
        w.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + life + 0.05) {
            w.close()
            windows.removeAll { $0 === w }
        }
    }
}
