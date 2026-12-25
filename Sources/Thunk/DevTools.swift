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
        case "--profiles": MainActor.assumeIsolated { profileCheck() }
        case "--probe": MainActor.assumeIsolated { probe(value) }
        case "--ui": MainActor.assumeIsolated { uiCheck(value) }
        case "--overlay": MainActor.assumeIsolated { overlayCheck() }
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

@MainActor func profileCheck() {
    _ = NSApplication.shared
    let d = UserDefaults.standard
    func wipe() { for k in d.dictionaryRepresentation().keys where k.hasPrefix("settings2") || k == "profiles" || k == "activeProfile" { d.removeObject(forKey: k) } }
    func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name) }
    wipe()
    let shapes = Dictionary(uniqueKeysWithValues: Zone.allCases.enumerated().map { i, z in
        (z, (0..<4).map { n in KnockShape(rows: (0..<60).map { r in [Float(r) / 800, Float(i), Float(n) * 0.1, Float(r % 3), Float(i * 2), 1, Float(r % (i + 2))] }, peak: 0.2, tail: 0.3) })
    })
    let e = Engine()
    check("starts with one profile", e.profiles.count == 1)
    e.fakeExamples(shapes)
    e.setAction(Action(kind: .lockScreen), row: 0, zone: .palmLeft)
    let copy = Profile(name: "Copy", emoji: "🦊"), empty = Profile(name: "Empty", emoji: "🐼")
    e.addProfile(copy, copying: true)
    check("copy is active with knocks and actions", e.profile.name == "Copy" && e.taught && e.exampleCount == 16 && e.actions(for: .palmLeft)[0].kind == .lockScreen)
    e.setAction(Action(kind: .playPause), row: 0, zone: .palmLeft)
    e.addProfile(empty, copying: false)
    check("empty profile starts clean", !e.taught && e.exampleCount == 0 && e.settings.zones.isEmpty)
    e.use(Profile.mainID)
    check("first profile kept its own action", e.taught && e.actions(for: .palmLeft)[0].kind == .lockScreen)
    e.settings.enabled = false
    e.use(copy.id)
    check("pause carries over", !e.settings.enabled && e.actions(for: .palmLeft)[0].kind == .playPause)
    e.shutdown()
    let again = Engine()
    check("active profile survives restart", again.profile.id == copy.id && again.profiles.count == 3 && again.actions(for: .palmLeft)[0].kind == .playPause)
    again.deleteProfile(copy.id)
    check("deleting active falls back", again.profile.id == Profile.mainID && again.profiles.count == 2 && again.taught)
    again.deleteProfile(empty.id)
    again.deleteProfile(Profile.mainID)
    check("last profile cannot be deleted", again.profiles.count == 1 && again.exampleCount == 16)
    again.shutdown()
    wipe()
    try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Thunk-Dev"))
}

@MainActor func probe(_ script: String) {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let engine = Engine()
    let w = AppDelegate.makeWindow(SettingsView(engine: engine), size: SettingsView.size)
    w.orderFrontRegardless()
    engine.selected = .screenLeft
    var when = 2.0, out = ""
    for word in script.split(separator: " ").map(String.init) {
        when += 0.7
        RunLoop.main.add(Timer(timeInterval: when, repeats: false) { _ in
            if word == "knock" { engine.pretendKnock(); return }
            if word == "zone?" { out += " selected=\(engine.selected?.rawValue ?? "-")"; return }
            if word == "profiles?" { out += " profiles=\(engine.profiles.count)"; return }
            if word == "type" {
                for c in "Home" {
                    for down in [true, false] {
                        app.postEvent(NSEvent.keyEvent(with: down ? .keyDown : .keyUp, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                                                       context: nil, characters: String(c), charactersIgnoringModifiers: String(c), isARepeat: false, keyCode: 0)!, atStart: false)
                    }
                }
                return
            }
            if word == "fix?" { out += " correcting=\(engine.correcting)"; return }
            let xy = word.split(separator: ",").compactMap { Double($0) }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                app.postEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: xy[0], y: w.frame.height - xy[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
            }
        }, forMode: .common)
    }
    RunLoop.main.add(Timer(timeInterval: when + 0.7, repeats: false) { _ in print(script, "=>", out, "active", app.isActive); engine.shutdown(); exit(0) }, forMode: .common)
    app.run()
}

@MainActor func uiCheck(_ folder: String) {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let engine = Engine()
    let w = AppDelegate.makeWindow(SettingsView(engine: engine), size: SettingsView.size)
    w.orderFrontRegardless()
    let start = Date()
    var last = Date(), longest = 0.0, when = 0.5
    RunLoop.main.add(Timer(timeInterval: 0.01, repeats: true) { _ in longest = max(longest, Date.now.timeIntervalSince(last)); last = .now }, forMode: .common)
    func step(_ wait: Double, _ run: @escaping () -> Void) { when += wait; RunLoop.main.add(Timer(timeInterval: when, repeats: false) { _ in run() }, forMode: .common) }
    func check(_ name: String, _ ok: Bool) {
        print(ok ? "ok  " : "FAIL", name, String(format: "(stall %.2fs, t %.1f)", longest, Date.now.timeIntervalSince(start))); longest = 0; fflush(stdout)
    }
    func click(_ x: Double, _ y: Double) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            app.postEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: w.frame.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                             windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
        }
    }
    func picture(_ name: String) {
        guard !folder.isEmpty, let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }
    engine.selected = .screenLeft
    engine.setAction(Action(), row: 0, zone: .screenLeft)
    step(1.6) { check("taught and idle", engine.taught); click(795, 125) }
    step(0.8) { picture("a-action"); for i in 0..<4 { RunLoop.main.add(Timer(timeInterval: Double(i) * 0.1, repeats: false) { _ in engine.pretendKnock() }, forMode: .common) }; }
    step(0.6) { click(875, 201) }
    step(0.7) { check("chose an action while knocks arrive: \(engine.actions(for: .screenLeft)[0].kind)", engine.actions(for: .screenLeft)[0].kind != .none) }
    step(0.1) { engine.setAction(Action(kind: .reaction), row: 0, zone: .screenLeft); engine.setAction(Action(), row: 1, zone: .screenLeft) }
    step(0.6) { click(905, 288) }
    step(0.8) { picture("b-emoji"); click(790, 560) }
    step(0.6) { check("picked emoji: \(engine.actions(for: .screenLeft)[0].emoji)", engine.actions(for: .screenLeft)[0].emoji != "🎉") }
    step(0.1) { click(560, 32) }
    step(0.7) { picture("c-profiles"); click(459, 145) }
    step(0.7) { picture("d-new-profile"); click(459, 122) }
    step(0.4) { w.makeFirstResponder(w.firstResponder); (w.firstResponder as? NSText)?.insertText("Home") }
    step(0.4) { click(530, 372) }
    step(0.8) { check("profile created: \(engine.profiles.map(\.name))", engine.profiles.count == 2 && engine.profile.name == "Home"); picture("d2-profile") }
    step(0.1) { engine.use(Profile.mainID); engine.selected = .screenLeft }
    step(0.5) { click(560, 32) }
    step(0.1) { click(100, 500) }
    step(0.6) { engine.pretendKnock() }
    step(0.3) { print("knocks", engine.lastKnocks.count, "hit", w.contentView?.hitTest(NSPoint(x: 440, y: 34)).map { String(describing: type(of: $0)) } ?? "nil"); click(440, 606) }
    step(0.15) { print("right after click, correcting", engine.correcting) }
    step(0.55) { check("correction mode on", engine.correcting); picture("e-correct"); click(145, 437) }
    step(0.6) { check("correction accepted: \(engine.lastEvent)", !engine.correcting && engine.lastKnocks.isEmpty) }
    step(0.1) { click(490, 220) }
    step(0.7) { check("zone chosen on laptop", engine.selected == .screenRight); click(943, 48) }
    step(0.8) { check("settings shown", true); picture("f-settings") }
    step(0.3) { engine.shutdown(); exit(0) }
    app.run()
}

@MainActor func overlayCheck() {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
        Reaction.play(.peek, emoji: "👻", from: .screenLeft)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            let numbers = Reaction.windows.map(\.windowNumber)
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
            let shown = list.contains { numbers.contains($0["kCGWindowNumber"] as? Int ?? -1) }
            let full = list.contains { $0["kCGWindowOwnerName"] as? String == "full" && ($0["kCGWindowBounds"] as? [String: Double])?["Width"] == Double(NSScreen.screens[0].frame.width) }
            print("full screen app on screen:", full, "| effect visible:", shown, "| front:", NSWorkspace.shared.frontmostApplication?.localizedName ?? "-")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { exit(0) }
    }
    app.run()
}

func evaluate() {
    let file = URL.applicationSupportDirectory.appending(path: "Thunk/zones.json")
    guard let data = try? Data(contentsOf: file), let raw = try? JSONDecoder().decode([String: [KnockShape]].self, from: data) else { print("no taught knocks"); return }
    let all = Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Zone(rawValue: k).map { ($0, v) } })
    let start = Date()
    print(ZoneClassifier.crossValidate(all).map { "\($0.key) \($0.value.right)/\($0.value.total)" }.sorted())
    guard let c = ZoneClassifier(all) else { return }
    let many = Date()
    _ = ZoneClassifier(all.mapValues { Array(repeating: $0, count: 4).flatMap { $0 } })
    print(String(format: "with 32 per zone %.2f s", Date().timeIntervalSince(many)))
    print(String(format: "teaching takes %.2f s", Date().timeIntervalSince(start)))
    for zone in Zone.allCases {
        for shape in all[zone] ?? [] {
            let b = ZoneClassifier.best(c.scores(shape))!
            let far = c.distance(shape, to: b.zone)
            if b.zone != zone || b.confidence < 0.85 || !c.recognises(shape, as: zone) {
                print("not accepted:", zone, "->", b.zone, String(format: "conf %.2f dist %.1f/%.1f", b.confidence, far.value, far.limit))
            }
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
        ("1-first", .light, { $0.fake(trace: trace) }),
        ("2-zones", .dark, { e in
            e.fake(taught: true, hit: .screenLeft, trace: trace)
            e.fakeKnock()
            e.fakeProfiles([Profile(name: "Home", emoji: "😎"), Profile(name: "Work", emoji: "💼")])
            e.setAction(Action(kind: .playPause), row: 0, zone: .screenLeft)
            e.setAction(Action(kind: .nextTrack), row: 1, zone: .screenRight)
            e.setAction(Action(kind: .lockScreen), row: 2, zone: .palmLeft)
        }),
        ("6-choose", .light, { $0.fake(taught: true, trace: trace); $0.fakeKnock() }),
        ("7-profiles", .dark, { $0.fake(taught: true, trace: trace); $0.fakeProfiles([Profile(name: "Home", emoji: "😎"), Profile(name: "Office", emoji: "💼"), Profile(name: "Games", emoji: "🎮")]) }),
        ("8-correct", .dark, { $0.fake(taught: true, trace: trace); $0.fakeKnock(); $0.correcting = true }),
        ("3-lesson", .light, { $0.fake(lesson: half, trace: trace) }),
        ("4-result", .dark, { $0.fake(lesson: done, trace: trace) }),
    ]
    for (name, scheme, setup) in states {
        let engine = Engine(demo: setup)
        let host = NSHostingView(rootView: SettingsView(engine: engine, openRow: name.contains("choose") ? 0 : nil, showsProfiles: name.contains("profil")).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme))
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsView.size), styleMask: [.borderless], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        w.contentView = host
        w.orderBack(nil)
        RunLoop.main.run(until: .now + 3.2)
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
    save(setupRep, "0-setup")
    let size = CGSize(width: 1512, height: 982), zones: [Zone?] = [.palmLeft, .screenLeft, .screenRight, .palmRight, .screenLeft, .palmLeft]
    let scale = 0.3, moments = [0.15, 0.38, 0.62, 0.86], styles = EffectStyle.allCases.dropLast()
    let cell = CGSize(width: size.width * scale, height: size.height * scale)
    let sheet = CGContext(data: nil, width: Int(cell.width + 6) * moments.count, height: Int(cell.height + 6) * styles.count, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (row, style) in styles.enumerated() {
        let view = EffectNSView(scene: EffectScene(style, emoji: style == .peek ? "👻" : "🎉🥳🎊", zone: zones[row], size: size, seed: 7))
        for (column, k) in moments.enumerated() {
            view.show(at: k * style.duration)
            sheet.saveGState()
            sheet.translateBy(x: Double(column) * (cell.width + 6), y: Double(styles.count - 1 - row) * (cell.height + 6))
            sheet.clip(to: CGRect(origin: .zero, size: cell))
            sheet.setFillColor(CGColor(srgbRed: 0.21, green: 0.31, blue: 0.42, alpha: 1)); sheet.fill(CGRect(origin: .zero, size: cell))
            sheet.scaleBy(x: scale, y: scale)
            view.layer?.render(in: sheet)
            sheet.restoreGState()
        }
    }
    if let image = sheet.makeImage() { save(NSBitmapImageRep(cgImage: image), "5-effects") }
}

#endif
