import AppKit
import ServiceManagement
import ThunkCore

private final class SensorState: @unchecked Sendable {
    static let traceLength = 200
    let lock = NSLock()
    var detector = KnockDetector()
    var ignoreInput = true
    var trace = [Double](repeating: 0, count: traceLength)
    private var bucketEnd = 0.0, bucketMax = 0.0

    func process(_ s: MotionSample) -> [KnockDetector.Event] {
        lock.lock(); defer { lock.unlock() }
        let events = detector.process(s)
        bucketMax = max(bucketMax, detector.level)
        if s.t >= bucketEnd {
            trace.removeFirst(); trace.append(bucketMax)
            bucketMax = 0; bucketEnd = s.t + 0.01
        }
        return events
    }

    func suppress(for seconds: Double) {
        lock.lock(); defer { lock.unlock() }
        if ignoreInput { detector.suppress(until: ProcessInfo.processInfo.systemUptime + seconds) }
    }
}

extension Zone {
    var title: String {
        switch self {
        case .screenLeft: "Screen left"
        case .screenRight: "Screen right"
        case .palmLeft: "Trackpad left"
        case .palmRight: "Trackpad right"
        }
    }
}

struct Lesson: Equatable {
    static let perZone = 8
    var examples: [Zone: [KnockShape]] = [:]
    var base: [Zone: Int] = [:]
    var zone: Zone? = Zone.allCases.first
    var pausing = false
    var result: [Zone: (right: Int, total: Int)]?

    var progress: Int { zone.map { (examples[$0]?.count ?? 0) - (base[$0] ?? 0) } ?? 0 }
    static func == (a: Lesson, b: Lesson) -> Bool {
        a.examples == b.examples && a.zone == b.zone && a.pausing == b.pausing && (a.result == nil) == (b.result == nil)
    }
}

struct Hit: Identifiable { let id = UUID(); let zone: Zone?; let date = Date(); let strength: Double }

@MainActor final class Engine: ObservableObject {
    struct Settings: Codable, Equatable {
        var enabled = true
        var threshold = 0.06
        var maxGap = 0.40
        var maxTail = KnockDetector.Config.usualTail
        var ignoreInput = true
        var everywhere = [Action(), Action(kind: .muteOutput), Action(kind: .reaction)]
        var zones: [String: [Action]] = [:]
    }
    enum Status: Equatable { case listening, paused, failed(String) }

    @Published var settings: Settings { didSet { if settings != oldValue { settingsChanged(from: oldValue) } } }
    @Published var selected: Zone?
    @Published private(set) var status = Status.paused
    @Published private(set) var lastEvent = "Waiting for a knock"
    @Published private(set) var problem: String?
    @Published private(set) var fired: (zone: Zone?, row: Int)?
    @Published private(set) var hits: [Hit] = []
    @Published private(set) var lesson: Lesson?
    @Published private(set) var taught = false
    @Published private(set) var lastKnocks: [KnockShape] = []
    @Published var correcting = false
    @Published var visible = true
    private var incoming: [KnockShape] = []
    private var incomingDate = Date.distantPast
    @Published private(set) var trusted = AXIsProcessTrusted()

    @Published private(set) var profiles = [Profile(id: Profile.mainID, name: "Me", emoji: "🙂")]
    @Published private(set) var activeID = Profile.mainID
    var profile: Profile { profiles.first { $0.id == activeID } ?? profiles[0] }

    private static func key(_ id: String) -> String { id == Profile.mainID ? "settings2" : "settings2.\(id)" }
    private let sensor = MotionSensor()
    private let state = SensorState()
    private var examples: [Zone: [KnockShape]] = [:]

    private let demo: Bool

    private static let keys: NSEvent.EventTypeMask = [.keyDown, .keyUp, .flagsChanged]
    private static let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp]
    private var monitors: [Any] = []

    private func watchInput() {
        monitors.forEach(NSEvent.removeMonitor)
        let state = state
        func quiet(_ e: NSEvent) { state.suppress(for: Self.keys.contains(.init(type: e.type)) ? 1.0 : 0.3) }
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: Self.keys.union(Self.clicks), handler: quiet),
            NSEvent.addLocalMonitorForEvents(matching: Self.keys.union(Self.clicks)) { quiet($0); return $0 },
        ].compactMap { $0 }
    }

    init(demo: ((Engine) -> Void)? = nil) {
        self.demo = demo != nil
        if let demo { settings = Settings(); demo(self); return }
        let d = UserDefaults.standard
        if let saved = d.data(forKey: "profiles").flatMap({ try? JSONDecoder().decode([Profile].self, from: $0) }), !saved.isEmpty {
            profiles = saved
            let last = d.string(forKey: "activeProfile")
            activeID = saved.contains { $0.id == last } ? last! : saved[0].id
        }
        settings = Settings()
        settings = Self.loadSettings(activeID) ?? Settings()
        examples = Self.loadExamples(activeID)
        teach()

        let state = state
        sensor.onSample = { [weak self] s in
            let events = state.process(s)
            if !events.isEmpty { DispatchQueue.main.async { self?.handle(events) } }
        }
        pushConfig()
        watchInput()
        updateSensor()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateSensor() }
        }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                let now = AXIsProcessTrusted()
                if self?.trusted != now { self?.trusted = now; self?.watchInput(); if now { self?.problem = nil } }
            }
        }
    }

    func actions(for zone: Zone?) -> [Action] {
        guard let zone, let own = settings.zones[zone.rawValue], own.count == 3 else { return settings.everywhere }
        return own
    }
    func setAction(_ a: Action, row: Int, zone: Zone?) {
        var list = actions(for: zone)
        list[row] = a
        if let zone { settings.zones[zone.rawValue] = list } else { settings.everywhere = list }
    }
    func test(_ row: Int, zone: Zone?) { problem = ActionRunner.run(actions(for: zone)[row], from: zone) }

    var needsPermission: Bool { !trusted }
    func requestPermission() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    var trace: [Double] { state.lock.lock(); defer { state.lock.unlock() }; return state.trace }
    var liveThreshold: Double { lesson == nil ? settings.threshold : Self.lessonThreshold }
    func shutdown() { sensor.stop() }

    @Published private(set) var launchesAtLogin = false
    func readLaunchAtLogin() {
        Task.detached {
            let on = SMAppService.mainApp.status == .enabled
            await MainActor.run { self.launchesAtLogin = on }
        }
    }
    func setLaunchAtLogin(_ on: Bool) {
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister(); launchesAtLogin = on }
        catch { problem = "Could not change the login setting: \(error.localizedDescription)" }
    }

    #if DEBUG
    func pretendKnock() {
        hit(.palmLeft, 0.2)
        lastEvent = "test \(Date.now.timeIntervalSince1970)"
        fired = (.screenLeft, 0)
        lastKnocks = [KnockShape(rows: [], peak: 0.2, tail: 0.1)]
        problem = nil
    }
    func fakeKnock() { lastKnocks = [KnockShape(rows: [], peak: 0.2, tail: 0.1)] }
    func fakeProfiles(_ p: [Profile]) { profiles = p; activeID = p[0].id }
    var exampleCount: Int { examples.values.reduce(0) { $0 + $1.count } }
    func fakeExamples(_ e: [Zone: [KnockShape]]) { examples = e; Self.saveExamples(e, activeID); teach(); pushConfig() }
    func fake(taught: Bool = false, lesson: Lesson? = nil, hit: Zone? = nil, trace: [Double] = []) {
        self.taught = taught; self.lesson = lesson; status = .listening; trusted = true
        if taught { selected = hit ?? .screenLeft }
        if let hit { hits = [Hit(zone: hit, strength: 0.8)]; lastEvent = "\(hit.title), double knock"; fired = (hit, 1) }
        if !trace.isEmpty { state.trace = trace }
    }
    #endif

    private static let lessonThreshold = 0.024

    func startLesson(addingToEarlier: Bool = false) {
        if !settings.enabled { settings.enabled = true }
        var l = Lesson()
        if addingToEarlier {
            l.examples = lesson?.examples ?? examples
            l.base = l.examples.mapValues(\.count)
        }
        lesson = l
        problem = nil
        correcting = false
        pushConfig()
    }
    func undoLastKnock() {
        guard var l = lesson, let z = l.zone, l.progress > 0 else { return }
        l.examples[z]!.removeLast()
        lesson = l
    }
    func cancelLesson() { lesson = nil; pushConfig() }

    func acceptLesson() {
        guard let l = lesson, l.result != nil else { return }
        examples = l.examples.mapValues { Array($0.suffix(Self.mostExamples)) }
        Self.saveExamples(examples, activeID)
        let medians = examples.values.map { v in v.map(\.peak).sorted()[v.count / 2] }
        settings.threshold = min(max((medians.min() ?? 0.12) * 0.5, 0.024), 0.4)
        let tails = examples.values.flatMap { $0 }.map(\.tail).sorted()
        settings.maxTail = min(max(tails[tails.count * 9 / 10] * 1.2, KnockDetector.Config.usualTail), KnockDetector.Config.loosestTail)
        lesson = nil
        teach()
        selected = Zone.allCases.first
        pushConfig()
    }
    func correct(to zone: Zone) {
        correcting = false
        guard taught, lesson == nil, !lastKnocks.isEmpty else { return }
        examples[zone] = Array((examples[zone, default: []] + lastKnocks).suffix(Self.mostExamples))
        lastKnocks = []
        Self.saveExamples(examples, activeID)
        teach()
        pushConfig()
        hit(zone, settings.threshold * 4)
        lastEvent = "Learned: \(zone.title)"
        Journal.note("corrected to \(zone.rawValue)")
    }
    private static let mostExamples = 32

    func forgetZones() {
        lastKnocks = []
        examples = [:]
        try? FileManager.default.removeItem(at: Self.examplesFile(activeID))
        selected = nil
        teach()
        pushConfig()
    }

    private func teach() {
        let c = ZoneClassifier(examples)
        taught = c != nil
        if taught, selected == nil { selected = Zone.allCases.first }
        state.lock.lock(); defer { state.lock.unlock() }
        state.detector.classifier = c
    }

    private func learn(_ shape: KnockShape) {
        guard var l = lesson, let z = l.zone, !l.pausing else { return }
        l.examples[z, default: []].append(shape)
        hit(z, shape.peak)
        if l.progress >= Lesson.perZone {
            l.pausing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.nextZone(after: z) }
        }
        lesson = l
    }
    private func nextZone(after z: Zone) {
        guard var l = lesson, l.zone == z, l.pausing else { return }
        l.pausing = false
        let i = Zone.allCases.firstIndex(of: z)! + 1
        if i < Zone.allCases.count { l.zone = Zone.allCases[i] } else {
            l.zone = nil
            l.result = ZoneClassifier.crossValidate(l.examples)
        }
        lesson = l
    }

    func use(_ id: String) {
        guard id != activeID, lesson == nil, profiles.contains(where: { $0.id == id }) else { return }
        var next = Self.loadSettings(id) ?? Settings()
        next.enabled = settings.enabled
        activeID = id
        settings = next
        examples = Self.loadExamples(id)
        selected = nil
        problem = nil
        correcting = false
        lastKnocks = []
        teach()
        pushConfig()
        lastEvent = "\(profile.emoji) \(profile.name) is active"
        saveProfiles()
    }

    func addProfile(_ p: Profile, copying: Bool) {
        guard lesson == nil else { return }
        if copying {
            Self.saveSettings(settings, p.id)
            Self.saveExamples(examples, p.id)
        } else { Self.saveSettings(Settings(), p.id) }
        profiles.append(p)
        use(p.id)
    }

    func updateProfile(_ p: Profile) {
        guard let i = profiles.firstIndex(where: { $0.id == p.id }) else { return }
        profiles[i] = p
        saveProfiles()
    }

    func deleteProfile(_ id: String) {
        guard profiles.count > 1, lesson == nil, let i = profiles.firstIndex(where: { $0.id == id }) else { return }
        if id == activeID { use(profiles[i == 0 ? 1 : 0].id) }
        profiles.remove(at: i)
        UserDefaults.standard.removeObject(forKey: Self.key(id))
        try? FileManager.default.removeItem(at: Self.examplesFile(id))
        saveProfiles()
    }

    private func saveProfiles() {
        guard !demo, let data = try? JSONEncoder().encode(profiles) else { return }
        UserDefaults.standard.set(data, forKey: "profiles")
        UserDefaults.standard.set(activeID, forKey: "activeProfile")
    }

    private static func loadSettings(_ id: String) -> Settings? {
        UserDefaults.standard.data(forKey: key(id)).flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }
    }
    private static func saveSettings(_ s: Settings, _ id: String) {
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: key(id)) }
    }

    private static func examplesFile(_ id: String) -> URL {
        let folder = Bundle.main.bundleIdentifier == "local.thunk" ? "Thunk" : "Thunk-Dev"
        return URL.applicationSupportDirectory.appending(path: "\(folder)/\(id == Profile.mainID ? "zones" : "zones-\(id)").json")
    }
    private static func loadExamples(_ id: String) -> [Zone: [KnockShape]] {
        guard let data = try? Data(contentsOf: examplesFile(id)),
              let raw = try? JSONDecoder().decode([String: [KnockShape]].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: raw.compactMap { k, v in Zone(rawValue: k).map { ($0, v) } })
    }
    private static func saveExamples(_ e: [Zone: [KnockShape]], _ id: String) {
        guard !e.isEmpty else { return }
        let file = examplesFile(id)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let raw = Dictionary(uniqueKeysWithValues: e.map { ($0.key.rawValue, $0.value) })
        try? JSONEncoder().encode(raw).write(to: file, options: .atomic)
    }

    private func hit(_ zone: Zone?, _ peak: Double) {
        hits.removeAll { Date.now.timeIntervalSince($0.date) > 2 }
        hits.append(Hit(zone: zone, strength: min(1, peak / (settings.threshold * 4))))
    }

    private func handle(_ events: [KnockDetector.Event]) {
        guard settings.enabled else { return }
        for event in events {
            switch event {
            case .knock(let shape, let zone):
                if lesson == nil {
                    if Date.now.timeIntervalSince(incomingDate) > 1.2 { incoming = [] }
                    incoming.append(shape)
                    incomingDate = .now
                }
                if lesson != nil { learn(shape) } else if zone != nil || !taught { hit(zone, shape.peak) }
            case .pattern(let count, let zone):
                guard lesson == nil else { continue }
                let knocks = incoming
                incoming = []
                if trusted || !settings.ignoreInput { perform(count, zone, knocks) } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
                        let ago = types.map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? 10
                        if ago > 2.2 { self?.perform(count, zone, knocks) }
                    }
                }
            }
        }
    }

    private func perform(_ count: Int, _ zone: Zone?, _ knocks: [KnockShape]) {
        guard settings.enabled, lesson == nil else { return }
        lastKnocks = knocks
        Journal.note("pattern \(count) zone \(zone?.rawValue ?? "unsure") peaks \(knocks.map { Self.format($0.peak) }.joined(separator: " "))")
        let row = min(count, 3) - 1
        let name = ["Single", "Double", "Triple"][row] + " knock"
        if taught, zone == nil {
            lastEvent = "\(name), but the place was unclear"
            return
        }
        lastEvent = zone.map { "\($0.title), \(name.lowercased())" } ?? name
        fired = (zone, row)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.fired = nil }
        let action = actions(for: zone)[row]
        Journal.note("action \(action.kind.rawValue)")
        problem = ActionRunner.run(action, from: zone)
    }

    static func format(_ g: Double) -> String { g.formatted(.number.precision(.fractionLength(2))) }

    private func settingsChanged(from old: Settings) {
        if demo { return }
        Self.saveSettings(settings, activeID)
        pushConfig()
        if old.enabled != settings.enabled {
            if !settings.enabled { lesson = nil }
            updateSensor()
        }
    }

    private func pushConfig() {
        func highest(_ a: [Action]) -> Int { (a.lastIndex { $0.kind != .none } ?? 2) + 1 }
        let teaching = lesson != nil
        let perZone = Dictionary(uniqueKeysWithValues: Zone.allCases.map { ($0, highest(actions(for: $0))) })
        state.lock.lock(); defer { state.lock.unlock() }
        var c = KnockDetector.Config()
        c.threshold = teaching ? Self.lessonThreshold : settings.threshold
        c.maxGap = settings.maxGap
        c.maxTail = teaching ? KnockDetector.Config.loosestTail
            : taught ? settings.maxTail : KnockDetector.Config.usualTail
        c.teaching = teaching
        c.maxCount = taught ? 3 : highest(settings.everywhere)
        c.zoneMaxCount = teaching || !taught ? [:] : perZone
        state.detector.config = c
        state.detector.reset()
        state.ignoreInput = settings.ignoreInput
    }

    private func updateSensor() {
        guard settings.enabled else { sensor.stop(); status = .paused; return }
        do { try sensor.start(); status = .listening }
        catch MotionSensor.Failure.notFound { status = .failed("No motion sensor found on this Mac.") }
        catch { status = .failed("Could not open the sensor (\(error)).") }
    }
}
