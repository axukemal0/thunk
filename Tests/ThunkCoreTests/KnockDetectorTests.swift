import XCTest
@testable import ThunkCore

final class KnockDetectorTests: XCTestCase {
    typealias Motion = (Double) -> (SIMD3<Double>, SIMD3<Double>)

    private func run(_ seconds: Double, config: KnockDetector.Config = .init(), classifier: ZoneClassifier? = nil,
                     keys: [Double] = [], motion: Motion) -> (patterns: [Int], zones: [Zone?], shapes: [KnockShape]) {
        var d = KnockDetector(); d.config = config; d.classifier = classifier
        var patterns: [Int] = [], zones: [Zone?] = [], shapes: [KnockShape] = []
        for i in 0..<Int(seconds * 800) {
            let t = Double(i) / 800
            let (a, g) = motion(t)
            if keys.contains(where: { $0 <= t && $0 > t - 1.0 / 800 }) { d.suppress(until: 100 + t + 1) }
            let s = MotionSample(t: 100 + t, a: SIMD3(0, 0, -1) + a + noise(0.006), g: g + noise(0.3))
            for e in d.process(s) {
                switch e {
                case .knock(let shape, _): shapes.append(shape)
                case .pattern(let n, let z): patterns.append(n); zones.append(z)
                }
            }
        }
        return (patterns, zones, shapes)
    }
    private func noise(_ r: Double) -> SIMD3<Double> {
        SIMD3(Double.random(in: -r...r), Double.random(in: -r...r), Double.random(in: -r...r))
    }
    private func ring(_ t: Double, at t0: Double, hz: Double = 120, tau: Double = 0.012) -> Double {
        t < t0 ? 0 : exp(-(t - t0) / tau) * sin(2 * .pi * hz * (t - t0))
    }
    private func knocks(_ times: [Double], g: Double = 0.25) -> Motion {
        { t in (SIMD3(0, 0, g * times.reduce(0) { $0 + self.ring(t, at: $1) }), .zero) }
    }

    func testSingle() { XCTAssertEqual(run(3, motion: knocks([1])).patterns, [1]) }
    func testDouble() { XCTAssertEqual(run(3, motion: knocks([1, 1.2])).patterns, [2]) }
    func testTriple() { XCTAssertEqual(run(3, motion: knocks([1, 1.2, 1.42])).patterns, [3]) }
    func testSlowKnocksAreSeparate() { XCTAssertEqual(run(5, motion: knocks([1, 3])).patterns, [1, 1]) }
    func testTeachingCountsEveryKnock() {
        var c = KnockDetector.Config(); c.maxGap = 0.7; c.teaching = true
        for pace in [0.5, 0.8, 1.0, 1.15] {
            XCTAssertEqual(run(10, config: c, motion: knocks((1...8).map { Double($0) * pace })).shapes.count, 8, "\(pace) s")
        }
    }
    func testSilence() { XCTAssertEqual(run(10) { _ in (.zero, .zero) }.patterns, []) }
    func testWeakTapIgnored() { XCTAssertEqual(run(3, motion: knocks([1], g: 0.03)).patterns, []) }
    func testCarryingIgnored() {
        XCTAssertEqual(run(5) { (SIMD3(0, 0, 0.5 * sin(2 * .pi * 1.5 * $0)), .zero) }.patterns, [])
    }
    func testContinuousShakingIgnored() {
        var c = KnockDetector.Config(); c.maxTail = KnockDetector.Config.loosestTail
        for hz in [20.0, 30, 45, 70] {
            XCTAssertEqual(run(3, config: c) { (SIMD3(0, 0, $0 < 1 ? 0 : 0.2 * sin(2 * .pi * hz * $0)), .zero) }.patterns, [], "\(hz) Hz")
        }
    }
func testTypingIgnored() {
        let strokes = stride(from: 1.0, to: 4, by: 0.21).map { $0 }
        XCTAssertEqual(run(6, keys: strokes.map { $0 + 0.02 }, motion: knocks(strokes)).patterns, [])
    }
    func testKeyCancelsWaitingKnock() { XCTAssertEqual(run(3, keys: [1.2], motion: knocks([1])).patterns, []) }
    func testKnockWorksAfterTyping() { XCTAssertEqual(run(5, keys: [1], motion: knocks([1, 2.5, 2.7])).patterns, [2]) }
    func testUnfamiliarKnockIgnored() throws {
        let classifier = try XCTUnwrap(ZoneClassifier(examples(8)))
        var c = KnockDetector.Config(); c.maxTail = KnockDetector.Config.loosestTail; c.threshold = 0.024
        let odd: Motion = { t in (SIMD3(0.3 * self.ring(t, at: 1, hz: 200), 0, 0), SIMD3(0, 0, 20 * self.ring(t, at: 1, hz: 60))) }
        XCTAssertEqual(run(3, config: c, classifier: classifier, motion: odd).patterns, [])
    }
    func testExtraKnockDoesNotFireAgain() {
        var c = KnockDetector.Config(); c.maxCount = 2
        XCTAssertEqual(run(4, config: c, motion: knocks([1, 1.2, 1.4])).patterns, [2])
    }

    private func zoneKnocks(_ z: Zone, _ times: [Double]) -> Motion {
        let side = z == .screenLeft || z == .palmLeft ? -1.0 : 1.0
        let lid = z == .screenLeft || z == .screenRight
        let force = times.map { _ in Double.random(in: 0.12...0.6) }
        let wobble = times.map { _ in Double.random(in: 0.75...1.25) }
        return { t in
            var a = SIMD3<Double>.zero, g = SIMD3<Double>.zero
            for (i, t0) in times.enumerated() {
                let r = force[i] * self.ring(t, at: t0, hz: (lid ? 70 : 120) * wobble[i], tau: lid ? 0.02 : 0.012)
                let slow = force[i] * self.ring(t, at: t0, hz: 25 * wobble[i], tau: 0.02)
                a += lid ? SIMD3(0.2 * side * wobble[i], 0.8, 0.5) * r : SIMD3(0.2 * side, 0.1 * wobble[i], 1) * r
                g += (lid ? SIMD3(6, 4 * side, 2 * side) : SIMD3(2 * wobble[i], 9 * side, 1)) * slow
            }
            return (a, g)
        }
    }
    private func examples(_ n: Int) -> [Zone: [KnockShape]] {
        var c = KnockDetector.Config(); c.maxTail = KnockDetector.Config.loosestTail
        return Dictionary(uniqueKeysWithValues: Zone.allCases.map { z in
            (z, run(Double(n) + 1, config: c, motion: zoneKnocks(z, (1...n).map(Double.init))).shapes)
        })
    }

    func testZonesAreLearned() throws {
        let taught = examples(8)
        XCTAssertEqual(taught.mapValues(\.count), Dictionary(uniqueKeysWithValues: Zone.allCases.map { ($0, 8) }))
        let score = ZoneClassifier.crossValidate(taught).values.reduce(0) { $0 + $1.right }
        XCTAssertGreaterThanOrEqual(score, 30, "of 32")

        let classifier = try XCTUnwrap(ZoneClassifier(taught))
        var c = KnockDetector.Config(); c.maxTail = KnockDetector.Config.loosestTail
        for z in Zone.allCases {
            let r = run(3, config: c, classifier: classifier, motion: zoneKnocks(z, [1, 1.22]))
            XCTAssertEqual(r.patterns, [2]); XCTAssertEqual(r.zones, [z])
        }
    }
    func testZoneLimitFiresEarly() throws {
        let classifier = try XCTUnwrap(ZoneClassifier(examples(8)))
        var c = KnockDetector.Config(); c.maxTail = KnockDetector.Config.loosestTail; c.zoneMaxCount = [.palmLeft: 1]
        XCTAssertEqual(run(3, config: c, classifier: classifier, motion: zoneKnocks(.palmLeft, [1, 1.22])).patterns, [1])
        XCTAssertEqual(run(3, config: c, classifier: classifier, motion: zoneKnocks(.palmRight, [1, 1.22])).patterns, [2])
    }
    func testLearningIsRepeatable() throws {
        let taught = examples(6)
        let probe = try XCTUnwrap(taught[.palmLeft]?.first)
        XCTAssertEqual(ZoneClassifier(taught)?.scores(probe), ZoneClassifier(taught)?.scores(probe))
    }
    func testCorrectionTeachesNewKnock() throws {
        var taught = examples(8)
        let moved = try XCTUnwrap(taught[.palmRight])
        taught[.palmRight] = nil
        taught[.palmRight] = Array(examples(8)[.screenRight]!.prefix(3))
        taught[.screenRight] = nil
        let before = try XCTUnwrap(ZoneClassifier(taught))
        let missed = moved.filter { ZoneClassifier.best(before.scores($0))?.zone != .palmRight }.count
        taught[.palmRight]! += moved.prefix(4)
        let after = try XCTUnwrap(ZoneClassifier(taught))
        let stillMissed = moved.suffix(4).filter { ZoneClassifier.best(after.scores($0))?.zone != .palmRight }.count
        XCTAssertGreaterThanOrEqual(missed, stillMissed)
        XCTAssertEqual(stillMissed, 0)
    }
    func testTooFewExamples() { XCTAssertNil(ZoneClassifier([.palmLeft: [], .palmRight: []])) }
}
