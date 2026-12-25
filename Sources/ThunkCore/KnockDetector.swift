import Foundation
import simd

public struct KnockDetector {
    public struct Config {
        public var threshold = 0.06
        public var maxGap = 0.40
        public var maxTail = Config.usualTail
        public static let usualTail = 0.60
        public static let loosestTail = 0.75
        public var maxCount = 3
        public var teaching = false
        public var zoneMaxCount: [Zone: Int] = [:]
        public init() {}
    }

    public enum Event {
        case knock(KnockShape, zone: Zone?)
        case pattern(count: Int, zone: Zone?)
    }

    public var config = Config()
    public var classifier: ZoneClassifier?
    public private(set) var level = 0.0

    private static let gravityTau = 0.02
    private static let peakWindow = 0.025
    private static let tailStart = 0.060
    private static let confirmAfter = 0.090
    private static let cooldown = 0.5
    private static let minConfidence = 0.85

    private var gravity: SIMD3<Double>?
    private var lastTime = 0.0
    private var warmUntil = 0.0
    private var history: [(s: MotionSample, level: Double)] = []

    private struct Candidate { var start, peak, before, tail: Double }
    private var candidate: Candidate?

    private var count = 0
    private var familiar = 0
    private var zoneScores: [Zone: Double] = [:]
    private var lastKnock = 0.0
    private var mutedUntil = 0.0
    private var quietUntil = 0.0

    public init() {}

    public mutating func reset() { candidate = nil; count = 0; familiar = 0; zoneScores = [:] }

    public mutating func suppress(until t: Double) {
        reset()
        quietUntil = max(quietUntil, t)
    }

    public mutating func process(_ s: MotionSample) -> [Event] {
        let t = s.t
        guard let g = gravity, t - lastTime < 0.25, t >= lastTime else {
            gravity = s.a
            lastTime = t
            warmUntil = t + 0.2
            history.removeAll(keepingCapacity: true)
            reset()
            level = 0
            return []
        }
        let still = g + (s.a - g) * (1 - exp(-(t - lastTime) / Self.gravityTau))
        gravity = still
        lastTime = t
        level = simd_length(s.a - still)

        history.append((s, level))
        if history.count > 400 { history.removeFirst(200) }
        if t < warmUntil { return [] }

        var events: [Event] = []

        if var c = candidate {
            let age = t - c.start
            if age <= Self.peakWindow { c.peak = max(c.peak, level) }
            if age >= Self.tailStart { c.tail = max(c.tail, level) }
            candidate = c
            if age >= Self.confirmAfter {
                candidate = nil
                let tail = c.tail / c.peak
                if c.before < 0.5 * c.peak, tail < config.maxTail, c.start >= quietUntil {
                    if config.teaching {
                        events.append(.knock(shape(start: c.start, peak: c.peak, tail: tail), zone: nil))
                    } else if c.start < mutedUntil {
                        mutedUntil = t + Self.cooldown
                    } else {
                        let shape = self.shape(start: c.start, peak: c.peak, tail: tail)
                        let scores = classifier?.scores(shape) ?? [:]
                        let known = classifier.map { c in ZoneClassifier.best(scores).map { c.recognises(shape, as: $0.zone) } ?? false } ?? true
                        if known { familiar += 1 }
                        let weight = count == 0 ? 1 : 0.4
                        zoneScores.merge(scores.mapValues { $0 * weight }, uniquingKeysWith: +)
                        events.append(.knock(shape, zone: known ? Self.confident(scores) : nil))
                        count += 1
                        lastKnock = c.start
                        let limit = Self.confident(zoneScores).flatMap { config.zoneMaxCount[$0] } ?? config.maxCount
                        if count >= max(1, limit) { events += fire(at: t) }
                    }
                }
            }
        } else if level >= config.threshold {
            let before = history.reversed().lazy.prefix { t - $0.s.t <= 0.05 }
                .filter { t - $0.s.t > 0.012 }.map(\.level).max() ?? 0
            candidate = Candidate(start: t, peak: level, before: before, tail: 0)
        }

        if count > 0, candidate == nil, t - lastKnock > config.maxGap { events += fire(at: t) }
        return events
    }

    private static func confident(_ scores: [Zone: Double]) -> Zone? {
        ZoneClassifier.best(scores).flatMap { $0.confidence >= minConfidence ? $0.zone : nil }
    }

    private func shape(start: Double, peak: Double, tail: Double) -> KnockShape {
        let contact = history.first { $0.s.t >= start - 0.012 && $0.level >= 0.15 * peak }?.s.t ?? start
        let rest = history.filter { $0.s.t >= contact - 0.050 && $0.s.t < contact - 0.004 }
        let n = Double(max(1, rest.count))
        let a0 = rest.reduce(SIMD3<Double>.zero) { $0 + $1.s.a } / n
        let g0 = rest.reduce(SIMD3<Double>.zero) { $0 + $1.s.g } / n
        let rows = history.filter { $0.s.t >= contact - 0.004 && $0.s.t < contact + 0.085 }.map { h -> [Float] in
            let a = h.s.a - a0, g = h.s.g - g0
            return [h.s.t - contact, a.x, a.y, a.z, g.x, g.y, g.z].map { Float($0) }
        }
        return KnockShape(rows: rows, peak: peak, tail: tail)
    }

    private mutating func fire(at t: Double) -> [Event] {
        defer { count = 0; familiar = 0; zoneScores = [:] }
        guard familiar * 2 >= count else { return [] }
        mutedUntil = t + Self.cooldown
        return [.pattern(count: count, zone: Self.confident(zoneScores))]
    }
}
