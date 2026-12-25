#if DEBUG
import AppKit
import SwiftUI
import ThunkCore

enum DevTools {
    static func run(_ args: [String]) -> Bool {
        let value = args.count > 2 ? args[2] : ""
        switch args.dropFirst().first {
        case "--monitor": monitor(seconds: Double(value) ?? 10)
        case "--watch": watch(seconds: Double(value) ?? 30)
        case "--evaluate": evaluate()
        case "--window": MainActor.assumeIsolated { windowCheck() }
        case "--snapshots": MainActor.assumeIsolated { snapshots(to: value) }
        default: return false
        }
        return true
    }
}

func monitor(seconds: Double) {
    let sensor = MotionSensor()
    var detector = KnockDetector()
    detector.config.threshold = UserDefaults.standard.object(forKey: "monitorThreshold") as? Double ?? 0.06
    var samples = 0, levels: [Double] = [], spin = 0.0
    sensor.onSample = { sample in
        samples += 1
        for e in detector.process(sample) {
            switch e {
            case .knock(let s, _): print(String(format: "knock peak=%.3f tail=%.2f rows=%d", s.peak, s.tail, s.rows.count))
            case .pattern(let n, _): print("pattern", n)
            }
        }
        spin = max(spin, abs(sample.g.x), abs(sample.g.y), abs(sample.g.z))
        levels.append(detector.level)
    }
    do { try sensor.start() } catch { print("sensor:", error); exit(1) }
    Thread.sleep(forTimeInterval: seconds)
    sensor.stop()
    levels.sort()
    print(String(format: "gyro max=%.2f deg/s", spin))
    guard !levels.isEmpty else { print("no samples"); exit(1) }
    print(String(format: "samples=%d (%.0f Hz) median=%.4f g p99=%.4f g max=%.4f g", samples, Double(samples) / seconds,
                 levels[levels.count / 2], levels[levels.count * 99 / 100], levels.last!))
}

@MainActor func windowCheck() {
    NSApplication.shared.setActivationPolicy(.accessory)
    let engine = Engine(demo: { $0.fake() })
    var pressed: [String] = []
    let size = CGSize(width: 440, height: 560)
    let w = AppDelegate.makeWindow(SetupView(engine: engine, teach: { pressed.append("teach") }, finish: { pressed.append("finish") }), size: size)
    w.orderFrontRegardless()
    RunLoop.main.run(until: .now + 0.5)
    func click(_ x: Double, _ y: Double) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            NSApp.postEvent(e, atStart: false)
        }
        let end = Date.now + 0.4
        while let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) }
    }
    click(379, 391)
    click(220, 522)
    print("pressed", pressed)
    for y in [10.0, 40, 120, 200] {
        let v = w.contentView?.superview?.hitTest(NSPoint(x: 220, y: size.height - y))
        print("y", y, v.map { "\(type(of: $0)) drags=\($0.mouseDownCanMoveWindow)" } ?? "nil")
    }
    print("movable", w.isMovable, "byBackground", w.isMovableByWindowBackground)
}

func evaluate() {
    let file = URL.applicationSupportDirectory.appending(path: "Thunk/zones.json")
    guard let data = try? Data(contentsOf: file), let raw = try? JSONDecoder().decode([String: [KnockShape]].self, from: data) else { print("no taught knocks"); return }
    let all = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Zone(rawValue: k).map { ($0, v) } })
    for zone in Zone.allCases {
        for (i, shape) in (all[zone] ?? []).enumerated() {
            var rest = all; rest[zone]!.remove(at: i)
            guard let c = ZoneClassifier(rest), let b = ZoneClassifier.best(c.scores(shape)) else { continue }
            let d = c.distance(shape, to: b.zone)
            print(b.zone == zone ? "ok   " : "WRONG", c.recognises(shape, as: b.zone) ? "kept   " : "DROPPED", String(format: "dist=%.1f/%.1f", d.value, d.limit), zone, "->", b.zone, String(format: "conf=%.2f peak=%.3f tail=%.2f", b.confidence, shape.peak, shape.tail))
        }
    }
}

func watch(seconds: Double) {
    let sensor = MotionSensor()
    var d = KnockDetector()
    d.config.threshold = 0.024; d.config.maxTail = KnockDetector.Config.loosestTail; d.config.maxCount = .max
    let file = URL.applicationSupportDirectory.appending(path: "Thunk/zones.json")
    let raw = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String: [KnockShape]].self, from: $0) } ?? [:]
    let taught = ZoneClassifier(Dictionary(uniqueKeysWithValues: raw.map { (Zone(rawValue: $0)!, $1) }))
    func ago(_ t: [CGEventType]) -> Double { t.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min()! }
    sensor.onSample = { s in
        for case .knock(let k, _) in d.process(s) {
            if let c = taught, let b = ZoneClassifier.best(c.scores(k)) {
                let far = c.distance(k, to: b.zone)
                print(c.recognises(k, as: b.zone) ? "PASSES" : "dropped", b.zone, String(format: "dist=%.1f/%.1f", far.value, far.limit), terminator: " ")
            }
            print(String(format: "t=%.2f peak=%.3f tail=%.2f key=%.2f click=%.2f scroll/move=%.2f", s.t.truncatingRemainder(dividingBy: 1000), k.peak, k.tail,
                         ago([.keyDown, .keyUp, .flagsChanged]), ago([.leftMouseDown, .leftMouseUp]), ago([.mouseMoved, .scrollWheel, .leftMouseDragged])))
        }
    }
    do { try sensor.start() } catch { print("sensor:", error); return }
    var keys = 0, last = 0.0
    let end = Date.now + seconds
    while Date.now < end {
        let at = ProcessInfo.processInfo.systemUptime - ago([.keyDown])
        if at - last > 0.03 { keys += 1; last = at }
        Thread.sleep(forTimeInterval: 0.01)
    }
    sensor.stop()
    print("key presses seen:", keys - 1)
}

@MainActor func snapshots(to folder: String) {
    NSApplication.shared.setActivationPolicy(.accessory)
    func save(_ rep: NSBitmapImageRep, _ name: String) {
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }
    let trace = (0..<200).map { i -> Double in
        func bump(_ at: Int, _ g: Double) -> Double { i > at ? g * exp(-Double(i - at) / 5) : 0 }
        let noise: Double = 0.004 + 0.003 * abs(sin(Double(i) * 1.7))
        return noise + bump(120, 0.11) + bump(142, 0.13)
    }
    var half = Lesson(); half.zone = .palmLeft
    half.examples[.palmLeft] = (0..<5).map { _ in KnockShape(rows: [], peak: 0.2, tail: 0.1) }
    var done = Lesson(); done.zone = nil
    done.result = [.screenLeft: (8, 8), .screenRight: (7, 8), .palmLeft: (8, 8), .palmRight: (8, 8)]
    let states: [(String, ColorScheme, (Engine) -> Void)] = [
        ("1-ilk", .light, { $0.fake(trace: trace) }),
        ("2-bolgeler", .dark, { e in
            e.fake(taught: true, hit: .screenLeft, trace: trace)
            e.setAction(Action(kind: .playPause), row: 0, zone: .screenLeft)
            e.setAction(Action(kind: .nextTrack), row: 1, zone: .screenRight)
            e.setAction(Action(kind: .lockScreen), row: 2, zone: .palmLeft)
        }),
        ("3-ders", .light, { $0.fake(lesson: half, trace: trace) }),
        ("4-sonuc", .dark, { $0.fake(lesson: done, trace: trace) }),
    ]
    for (name, scheme, setup) in states {
        let engine = Engine(demo: setup)
        let host = NSHostingView(rootView: SettingsView(engine: engine).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme))
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsView.size), styleMask: [.borderless], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        w.contentView = host
        w.orderBack(nil)
        RunLoop.main.run(until: .now + 0.35)
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        save(rep, name)
        w.orderOut(nil)
    }
    let setupHost = NSHostingView(rootView: SetupView(engine: Engine(demo: { $0.fake(trace: trace) }), teach: {}, finish: {}).background(Color(nsColor: .windowBackgroundColor)))
    let sw = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 560), styleMask: [.borderless], backing: .buffered, defer: false)
    sw.appearance = NSAppearance(named: .aqua); sw.contentView = setupHost; sw.orderBack(nil)
    RunLoop.main.run(until: .now + 0.4)
    let setupRep = setupHost.bitmapImageRepForCachingDisplay(in: setupHost.bounds)!
    setupHost.cacheDisplay(in: setupHost.bounds, to: setupRep)
    save(setupRep, "0-kurulum")
    let size = CGSize(width: 1512, height: 982), zones: [Zone?] = [.palmLeft, .screenLeft, .screenRight, .palmRight, .screenLeft, .palmLeft]
    let sheet = VStack(spacing: 6) {
        ForEach(Array(EffectStyle.allCases.dropLast().enumerated()), id: \.offset) { i, style in
            let scene = EffectScene(style, emoji: style == .peek ? "👻" : "🎉🥳🎊", zone: zones[i], size: size, seed: 7)
            HStack(spacing: 6) {
                ForEach([0.15, 0.38, 0.62, 0.86], id: \.self) { k in
                    Canvas { ctx, _ in
                        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0x35506B)))
                        scene.draw(ctx, k * style.duration)
                    }
                    .frame(width: size.width, height: size.height).clipped()
                    .scaleEffect(0.3).frame(width: size.width * 0.3, height: size.height * 0.3)
                }
            }
        }
    }
    if let image = ImageRenderer(content: sheet).cgImage { save(NSBitmapImageRep(cgImage: image), "5-efektler") }
}

#endif
