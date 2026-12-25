import Foundation

public enum Zone: String, Codable, CaseIterable, Hashable, Sendable {
    case screenLeft, screenRight, palmLeft, palmRight
}

public struct MotionSample: Sendable {
    public var t: Double
    public var a: SIMD3<Double>
    public var g: SIMD3<Double>
    public init(t: Double, a: SIMD3<Double>, g: SIMD3<Double> = .zero) { self.t = t; self.a = a; self.g = g }
}

public struct KnockShape: Codable, Equatable, Sendable {
    public var rows: [[Float]]
    public var peak: Double
    public var tail: Double
    public init(rows: [[Float]], peak: Double, tail: Double) { self.rows = rows; self.peak = peak; self.tail = tail }

    private static let edges: [Float] = [-0.004, 0.003, 0.008, 0.015, 0.028, 0.050, 0.086]

    public var features: [Double] {
        guard rows.count > 10 else { return [Double](repeating: 0, count: Self.featureCount) }
        let norm = [1...3, 4...6].map { group in
            max(1e-6, rows.reduce(0.0) { s, r in s + group.reduce(0.0) { $0 + Double(r[$1] * r[$1]) } }.squareRoot())
        }
        var out: [Double] = []
        for c in 1...6 {
            let n = norm[c <= 3 ? 0 : 1]
            for w in 1..<Self.edges.count {
                let part = rows.filter { $0[0] >= Self.edges[w - 1] && $0[0] < Self.edges[w] }
                out.append(part.reduce(0.0) { $0 + Double($1[c]) } / (n * Double(max(1, part.count)).squareRoot()))
            }
            out.append((rows.reduce(0.0) { $0 + Double($1[c] * $1[c]) }).squareRoot() / n)
            let crossings = zip(rows, rows.dropFirst()).filter { ($0[c] < 0) != ($1[c] < 0) }.count
            out.append(Double(crossings) / Double(rows.count))
        }
        for (i, group) in [1...3, 4...6].enumerated() {
            let early = rows.filter { $0[0] < 0.015 }.reduce(0.0) { s, r in s + group.reduce(0.0) { $0 + Double(r[$1] * r[$1]) } }
            out.append((early.squareRoot()) / norm[i])
        }
        out.append(log(norm[1] / norm[0]))
        return out
    }
    static let featureCount = 6 * 8 + 3

    func varied(_ dice: inout Dice) -> KnockShape {
        let gain = exp(dice.roll(-0.5...0.5)), stretch = dice.roll(0.9...1.11), shift = dice.roll(-0.0015...0.0015)
        let turn = dice.roll(-0.12...0.12), noise = dice.roll(0.5...1.5)
        let c = cos(turn), s = sin(turn)
        let changed = rows.map { r -> [Float] in
            let v = r.map(Double.init)
            let turned = [v[1] * c - v[2] * s, v[1] * s + v[2] * c, v[3], v[4] * c - v[5] * s, v[4] * s + v[5] * c, v[6]]
            return [Float(v[0] * stretch + shift)] + turned.enumerated().map { i, x in
                Float(x * gain + noise * dice.roll(i < 3 ? -0.0035...0.0035 : -0.26...0.26))
            }
        }
        return KnockShape(rows: changed, peak: peak * gain, tail: tail)
    }
}

struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func roll(_ range: ClosedRange<Double>) -> Double { .random(in: range, using: &self) }
}

public struct ZoneClassifier: Sendable {
    private var mean: [Double], scale: [Double]
    private var weights: [(zone: Zone, w: [Double], b: Double)] = []
    private var centres: [Zone: [Double]] = [:]
    private var factor: [[Double]] = []
    private var reach: [Zone: Double] = [:]
    private var minPeak: [Zone: Double] = [:]

    public init?(_ examples: [Zone: [KnockShape]]) {
        let bundles = Self.bundles(examples)
        self.init(features: bundles.mapValues { $0.flatMap { $0 } })
        let folds = Self.folds(bundles)
        for (zone, list) in bundles where list.count >= 4 {
            let distances = list.indices.compactMap { i in folds[i % folds.count]?.distance(list[i][0], to: zone) }
            reach[zone] = distances.sorted().dropLast().last.map { $0 * 1.8 }
            minPeak[zone] = 0.6 * (examples[zone]!.map(\.peak).min() ?? 0)
        }
    }

    private static let variations = 8

    private static func bundles(_ examples: [Zone: [KnockShape]]) -> [Zone: [[[Double]]]] {
        var dice = Dice(state: 1)
        var out: [Zone: [[[Double]]]] = [:]
        for zone in Zone.allCases {
            guard let list = examples[zone] else { continue }
            out[zone] = list.map { shape in [shape.features] + (0..<variations).map { _ in shape.varied(&dice).features } }
        }
        return out
    }

    private static func folds(_ bundles: [Zone: [[[Double]]]]) -> [ZoneClassifier?] {
        let count = max(2, min(8, bundles.values.map(\.count).max() ?? 0))
        return (0..<count).map { fold in
            ZoneClassifier(features: bundles.mapValues { list in
                list.enumerated().filter { $0.offset % count != fold }.flatMap(\.element)
            })
        }
    }

    public func recognises(_ shape: KnockShape, as zone: Zone) -> Bool {
        shape.peak >= minPeak[zone] ?? 0 && distance(shape.features, to: zone) <= reach[zone] ?? .infinity
    }

    public func distance(_ shape: KnockShape, to zone: Zone) -> (value: Double, limit: Double) {
        (distance(shape.features, to: zone), reach[zone] ?? .infinity)
    }

    private func distance(_ f: [Double], to zone: Zone) -> Double {
        guard let centre = centres[zone] else { return .infinity }
        var z = f.indices.map { (f[$0] - mean[$0]) * scale[$0] - centre[$0] }
        for i in z.indices {
            for k in 0..<i { z[i] -= factor[i][k] * z[k] }
            z[i] /= factor[i][i]
        }
        return z.reduce(0) { $0 + $1 * $1 }.squareRoot()
    }

    init?(features input: [Zone: [[Double]]]) {
        let groups = Zone.allCases.compactMap { z in input[z].flatMap { $0.count >= 3 ? (z, $0) : nil } }
        guard groups.count >= 2 else { return nil }
        let d = KnockShape.featureCount
        let total = Double(groups.reduce(0) { $0 + $1.1.count })
        func average(_ xs: [[Double]]) -> [Double] {
            (0..<d).map { i in xs.reduce(0) { $0 + $1[i] } / Double(xs.count) }
        }
        let means = groups.map { average($0.1) }
        mean = average(groups.flatMap(\.1))

        var variance = [Double](repeating: 0, count: d)
        for (g, m) in zip(groups, means) { for x in g.1 { for i in 0..<d { variance[i] += (x[i] - m[i]) * (x[i] - m[i]) } } }
        scale = variance.map { 1 / ($0 / max(1, total - Double(groups.count)) + 1e-4).squareRoot() }

        var cov = [[Double]](repeating: [Double](repeating: 0, count: d), count: d)
        for (g, m) in zip(groups, means) {
            for x in g.1 {
                let z = (0..<d).map { (x[$0] - m[$0]) * scale[$0] }
                for i in 0..<d { for j in 0...i { cov[i][j] += z[i] * z[j] } }
            }
        }
        let shrink = 0.5
        for i in 0..<d {
            for j in 0...i {
                cov[i][j] = cov[i][j] / max(1, total - Double(groups.count)) * (1 - shrink) + (i == j ? shrink : 0)
            }
        }
        for i in 0..<d {
            for j in 0...i {
                var s = cov[i][j]
                for k in 0..<j { s -= cov[i][k] * cov[j][k] }
                if i == j { guard s > 0 else { return nil }; cov[i][i] = s.squareRoot() } else { cov[i][j] = s / cov[j][j] }
            }
        }
        factor = cov
        for (g, m) in zip(groups, means) {
            let mu = (0..<d).map { (m[$0] - mean[$0]) * scale[$0] }
            centres[g.0] = mu
            var w = mu
            for i in 0..<d { for k in 0..<i { w[i] -= cov[i][k] * w[k] }; w[i] /= cov[i][i] }
            for i in stride(from: d - 1, through: 0, by: -1) {
                for k in (i + 1)..<max(i + 1, d) { w[i] -= cov[k][i] * w[k] }
                w[i] /= cov[i][i]
            }
            weights.append((g.0, w, -0.5 * zip(w, mu).reduce(0) { $0 + $1.0 * $1.1 }))
        }
    }

    public func scores(_ shape: KnockShape) -> [Zone: Double] { scores(shape.features) }

    func scores(_ f: [Double]) -> [Zone: Double] {
        var out: [Zone: Double] = [:]
        for c in weights {
            var s = c.b
            for i in 0..<f.count { s += c.w[i] * (f[i] - mean[i]) * scale[i] }
            out[c.zone] = s * 0.5
        }
        return out
    }

    public static func best(_ scores: [Zone: Double]) -> (zone: Zone, confidence: Double)? {
        guard let top = scores.max(by: { $0.value < $1.value }) else { return nil }
        return (top.key, 1 / scores.values.reduce(0) { $0 + exp($1 - top.value) })
    }

    public static func crossValidate(_ examples: [Zone: [KnockShape]]) -> [Zone: (right: Int, total: Int)] {
        let bundles = bundles(examples)
        let folds = folds(bundles)
        var out: [Zone: (right: Int, total: Int)] = [:]
        for (zone, list) in bundles {
            let right = list.indices.filter { i in
                folds[i % folds.count].flatMap { best($0.scores(list[i][0])) }?.zone == zone
            }.count
            out[zone] = (right, list.count)
        }
        return out
    }
}
