import SwiftUI
import ThunkCore
import UniformTypeIdentifiers

struct SettingsView: View {
    static let size = CGSize(width: 980, height: 640)
    @ObservedObject var engine: Engine
    @State private var shortcuts: [String] = []
    @State private var showsSettings = false
    @State private var openRow: Int?
    @State private var showsProfiles = false

    init(engine: Engine, openRow: Int? = nil, showsProfiles: Bool = false) {
        self.engine = engine
        _openRow = State(initialValue: openRow)
        _showsProfiles = State(initialValue: showsProfiles)
    }

    var body: some View {
        HStack(spacing: 0) {
            stage.frame(width: 620)
            panel.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay {
            if showsProfiles {
                Button(action: closeProfiles) { Color.black.opacity(0.18).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Close profiles")
            }
        }
        .overlay(alignment: .topLeading) {
            if showsProfiles {
                ProfileCard(engine: engine, close: closeProfiles)
                    .padding(.leading, 620 - 290 - 16).padding(.top, 56)
                    .transition(.scale(scale: 0.9, anchor: .topTrailing).combined(with: .opacity))
            }
        }
        .ignoresSafeArea()
        .onChange(of: engine.selected) { openRow = nil }
        .onChange(of: engine.activeID) { openRow = nil }
        .task { shortcuts = await Self.loadShortcuts() }
    }

    private func closeProfiles() { withAnimation(.snappy(duration: 0.22)) { showsProfiles = false } }

    private var stage: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            LaptopStage(engine: engine)
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                Text(statusText).font(.system(size: 13)).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                    .contentTransition(.opacity)
                Spacer()
                if engine.lesson == nil, engine.taught {
                    Button(engine.correcting ? "Cancel" : "Wrong place?") { withAnimation(.snappy) { engine.correcting.toggle() } }
                        .buttonStyle(.bordered)
                        .disabled(engine.lastKnocks.isEmpty)
                        .help("Show where the last knock really was, and Thunk learns from it")
                }
                Toggle("Listen", isOn: $engine.settings.enabled).toggleStyle(.switch).tint(.brass)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 28).padding(.bottom, 22)
        }
        .padding(.top, 38)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { ProfileButton(engine: engine, open: $showsProfiles).padding(16) }
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x1A6B69), Color(hex: 0x0B3B40), Color(hex: 0x06282B)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [glow.opacity(0.34), .clear], center: UnitPoint(x: glowX, y: 0.36), startRadius: 0, endRadius: 380)
                    .animation(.easeInOut(duration: 0.45), value: engine.selected)
                WindowHandle()
            }
        }
        .environment(\.colorScheme, .dark)
    }
    private var focus: Zone? { engine.lesson.map(\.zone) ?? (engine.taught ? engine.selected : nil) }
    private var glow: Color { focus?.color ?? .brass }
    private var glowX: Double {
        switch focus {
        case .screenLeft, .palmLeft: 0.25
        case .screenRight, .palmRight: 0.75
        case nil: 0.5
        }
    }
    private var statusText: String {
        switch engine.status {
        case .listening: engine.correcting ? "Where did you really knock? Click it on the laptop" : engine.lesson == nil ? engine.lastEvent : "Learning"
        case .paused: "Paused"
        case .failed(let why): why
        }
    }

    @ViewBuilder private var panel: some View {
        if let lesson = engine.lesson { LessonPanel(engine: engine, lesson: lesson) } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(showsSettings ? "Settings" : engine.taught ? engine.selected?.title ?? "" : "Anywhere")
                        .font(.system(size: 24, weight: .bold)).fontWidth(.expanded)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .id(showsSettings ? "settings" : engine.selected?.rawValue ?? "all").transition(.blurReplace)
                    Spacer()
                    Button { withAnimation(.snappy(duration: 0.3)) { showsSettings.toggle() } } label: {
                        Image(systemName: showsSettings ? "xmark" : "slider.horizontal.3").contentTransition(.symbolEffect(.replace)).frame(width: 18, height: 18)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.circle)
                    .help(showsSettings ? "Close" : "Settings").accessibilityLabel(showsSettings ? "Close settings" : "Settings")
                }
                .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 14)
                .background(WindowHandle())
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if showsSettings { settings.transition(.blurReplace) } else {
                            VStack(alignment: .leading, spacing: 0) { actions }
                                .id(engine.selected?.rawValue ?? "all").transition(.blurReplace)
                        }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .animation(.snappy(duration: 0.3), value: engine.selected)
        }
    }

    @ViewBuilder private var actions: some View {
        let zone = engine.taught ? engine.selected : nil
        if !engine.taught {
            VStack(alignment: .leading, spacing: 10) {
                Text("Each side of the screen and trackpad can have its own actions. First show Thunk where you knock. It takes about a minute.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Teach the four zones") { engine.startLesson() }.buttonStyle(.borderedProminent).tint(Color(hex: 0x1A6B69)).controlSize(.large)
            }
            .padding(.bottom, 20)
        }
        if engine.needsPermission {
            HStack {
                Label("Permission is needed to send keys and stay quiet while you type", systemImage: "hand.raised.fill").foregroundStyle(.orange)
                Spacer()
                Button("Allow…") { engine.requestPermission() }
            }
            .padding(.bottom, 16)
        }
        if let problem = engine.problem {
            Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 16)
        }
        ForEach(0..<3, id: \.self) { row in
            if row > 0 { Divider().padding(.vertical, 16) }
            ActionEditor(row: row, accent: zone?.color ?? .brass,
                         action: Binding(get: { engine.actions(for: zone)[row] }, set: { engine.setAction($0, row: row, zone: zone) }),
                         fired: engine.fired.map { $0.row == row && $0.zone == zone } ?? false,
                         shortcuts: shortcuts,
                         open: Binding(get: { openRow == row }, set: { openRow = $0 ? row : nil })) { engine.test(row, zone: zone) }
                .id("\(zone?.rawValue ?? "all")\(row)")
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 22) {
            slider("Knock strength", value: $engine.settings.threshold, in: 0.024...0.4, low: "Soft", high: "Hard",
                   note: "Counts knocks above \(Engine.format(engine.settings.threshold)) g")
            slider("Time between knocks", value: $engine.settings.maxGap, in: 0.25...0.7, low: "Fast", high: "Slow",
                   note: "Knocks within \(Int(engine.settings.maxGap * 1000)) ms belong together")
            Divider()
            toggle("Ignore while typing and clicking", $engine.settings.ignoreInput)
            toggle("Open at login", Binding(get: { engine.launchesAtLogin }, set: { engine.setLaunchAtLogin($0) }))
            if engine.taught {
                Divider()
                HStack {
                    Button("Add examples") { showsSettings = false; engine.startLesson(addingToEarlier: true) }
                    Button("Teach again") { showsSettings = false; engine.startLesson() }
                    Button("Forget", role: .destructive) { showsSettings = false; engine.forgetZones() }
                }
                Text("Correct a misplaced knock with “Wrong place?” at the bottom of the window, and Thunk learns from it.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { engine.readLaunchAtLogin() }
    }
    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, low: String, high: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).fontWeight(.semibold)
            Slider(value: value, in: range) { Text(title) } minimumValueLabel: { Text(low) } maximumValueLabel: { Text(high) }.labelsHidden()
            Text(note).font(.callout).foregroundStyle(.secondary)
        }
    }
    private func toggle(_ title: String, _ value: Binding<Bool>) -> some View {
        HStack { Text(title); Spacer(); Toggle(title, isOn: value).labelsHidden().toggleStyle(.switch) }
    }

    private static func loadShortcuts() async -> [String] {
        await Task.detached {
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["list"]
            p.standardOutput = pipe
            guard (try? p.run()) != nil else { return [] }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).sorted()
        }.value
    }
}

private struct LessonPanel: View {
    @ObservedObject var engine: Engine
    let lesson: Lesson

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let zone = lesson.zone { knocking(zone) } else if let result = lesson.result { summary(result) }
        }
        .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func knocking(_ zone: Zone) -> some View {
        Text(lesson.pausing ? "Done" : zone.title).font(.system(size: 24, weight: .bold)).fontWidth(.expanded)
        Text(lesson.pausing ? "Next zone coming up." : hint(zone)).fixedSize(horizontal: false, vertical: true)
            .frame(height: 66, alignment: .topLeading)
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(58), spacing: 14), count: 4), alignment: .leading, spacing: 14) {
            ForEach(0..<Lesson.perZone, id: \.self) { i in
                let done = i < lesson.progress
                Circle().fill(done ? zone.color : Color.primary.opacity(0.08))
                    .overlay { if done { Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundStyle(Color.ink) } }
                    .frame(width: 58, height: 58)
                    .scaleEffect(done ? 1 : 0.86)
                    .animation(.bouncy(duration: 0.3), value: done)
            }
        }
        .accessibilityElement().accessibilityLabel("\(lesson.progress) of \(Lesson.perZone) knocks")
        Text("Zone \(Zone.allCases.firstIndex(of: zone)! + 1) of \(Zone.allCases.count)").foregroundStyle(.secondary)
        Spacer()
        HStack {
            Button("Cancel") { engine.cancelLesson() }
            Spacer()
            Button("Undo last knock") { engine.undoLastKnock() }.disabled(lesson.progress == 0 || lesson.pausing)
        }
        .controlSize(.large)
    }

    private func hint(_ z: Zone) -> String {
        switch z {
        case .screenLeft: "Knock on the left edge of the screen, one knock at a time. Move the spot a little each time."
        case .screenRight: "Now the right edge of the screen. Vary the spot and the strength a little."
        case .palmLeft: "Knock left of the trackpad, where your palm rests, not on the trackpad itself. Vary the spot a little."
        case .palmRight: "Last zone: the empty area right of the trackpad. Vary the spot a little."
        }
    }

    @ViewBuilder private func summary(_ result: [Zone: (right: Int, total: Int)]) -> some View {
        let right = result.values.reduce(0) { $0 + $1.right }, total = max(1, result.values.reduce(0) { $0 + $1.total })
        let share = Double(right) / Double(total)
        Text(share >= 0.9 ? "Zones are clear" : share >= 0.7 ? "Mostly clear" : "Zones get mixed up")
            .font(.system(size: 24, weight: .bold)).fontWidth(.expanded).fixedSize(horizontal: false, vertical: true)
        Text(share >= 0.9 ? "Each of your knocks was tested. Here is the result."
             : "For zones that get mixed up, add more examples or start over.").fixedSize(horizontal: false, vertical: true)
        VStack(spacing: 14) {
            ForEach(Zone.allCases, id: \.self) { z in
                let r = result[z] ?? (0, 0)
                VStack(alignment: .leading, spacing: 6) {
                    HStack { Text(z.title); Spacer(); Text("\(r.right) of \(r.total) right").monospacedDigit().foregroundStyle(.secondary) }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.primary.opacity(0.08))
                            Capsule().fill(z.color).frame(width: g.size.width * Double(r.right) / Double(max(1, r.total)))
                        }
                    }
                    .frame(height: 8)
                }
            }
        }
        Spacer()
        VStack(spacing: 10) {
            Button { engine.acceptLesson() } label: { Text("Use these zones").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(Color(hex: 0x1A6B69))
            HStack {
                Button("Cancel") { engine.cancelLesson() }
                Spacer()
                Button("Add examples") { engine.startLesson(addingToEarlier: true) }
                Button("Start over") { engine.startLesson() }
            }
        }
        .controlSize(.large)
    }
}

private struct ActionEditor: View {
    let row: Int
    let accent: Color
    @Binding var action: Action
    let fired: Bool
    let shortcuts: [String]
    @Binding var open: Bool
    let test: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                KnockDots(count: row + 1, size: 8).foregroundStyle(fired ? accent : .primary)
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(accent.opacity(fired ? 0.35 : 0.22), in: .capsule)
                Text(["Single knock", "Double knock", "Triple knock"][row]).font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Try", action: test).disabled(action.kind == .none)
            }
            Button { withAnimation(.snappy(duration: 0.3)) { open.toggle() } } label: {
                HStack(spacing: 10) {
                    Image(systemName: action.kind.symbol).contentTransition(.symbolEffect(.replace)).frame(width: 22)
                    Text(action.kind.title).lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.horizontal, 14).frame(height: 36)
                .background(.primary.opacity(open ? 0.12 : 0.07), in: .rect(cornerRadius: 11))
                .contentShape(.rect)
            }
            .buttonStyle(Press())
            .accessibilityLabel("Action: \(action.kind.title)")
            if open {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
                    ForEach(ActionKind.groups.flatMap { $0 }) { kind in
                        let on = action.kind == kind
                        Button { withAnimation(.snappy(duration: 0.3)) { action.kind = kind; open = false } } label: {
                            HStack(spacing: 7) {
                                Image(systemName: kind.symbol).font(.system(size: 12)).frame(width: 18)
                                Text(kind.title).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.75)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9).frame(height: 32)
                            .foregroundStyle(on ? Color.ink : .primary)
                            .background(on ? AnyShapeStyle(accent) : AnyShapeStyle(.primary.opacity(0.06)), in: .rect(cornerRadius: 9))
                            .contentShape(.rect)
                        }
                        .buttonStyle(Press())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
            }
            detail
        }
        .animation(.easeOut(duration: 0.15), value: fired)
    }

    @ViewBuilder private var detail: some View {
        switch action.kind {
        case .keyShortcut: ShortcutRecorder(action: $action)
        case .openApp:
            HStack {
                Text(action.appPath.isEmpty ? "No app chosen" : FileManager.default.displayName(atPath: action.appPath))
                    .foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("Choose…", action: chooseApp)
            }
        case .openURL:
            TextField("Address", text: $action.url, prompt: Text("example.com")).textFieldStyle(.roundedBorder)
        case .runShortcut:
            if shortcuts.isEmpty { Text("There are no Shortcuts in the Shortcuts app.").foregroundStyle(.secondary) } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(shortcuts, id: \.self) { name in
                            Button { action.shortcutName = name } label: {
                                HStack { Text(name).lineLimit(1); Spacer(); if action.shortcutName == name { Image(systemName: "checkmark").fontWeight(.bold) } }
                                    .padding(.horizontal, 10).frame(height: 28)
                                    .background(action.shortcutName == name ? accent.opacity(0.4) : .clear, in: .rect(cornerRadius: 7))
                                    .contentShape(.rect)
                            }
                            .buttonStyle(Press())
                        }
                    }
                }
                .frame(height: min(150, CGFloat(shortcuts.count) * 30))
            }
        case .shell:
            TextField("Command", text: $action.command, prompt: Text("say hello")).textFieldStyle(.roundedBorder).font(.body.monospaced())
        case .reaction: ReactionEditor(action: $action, accent: accent)
        default: EmptyView()
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.begin { if $0 == .OK, let url = panel.url { action.appPath = url.path } }
    }
}

private struct ReactionEditor: View {
    @Binding var action: Action
    let accent: Color
    @State private var picking = false

    var body: some View {
        let chosen = action.effect ?? .fireworks
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(EffectStyle.allCases) { e in
                Button { withAnimation(.snappy(duration: 0.2)) { action.effect = e } } label: {
                    VStack(spacing: 5) {
                        Image(systemName: e.symbol).font(.system(size: 17)).frame(height: 20)
                        Text(e.title).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .foregroundStyle(chosen == e ? Color.ink : .primary)
                    .background(chosen == e ? AnyShapeStyle(accent) : AnyShapeStyle(.primary.opacity(0.06)), in: .rect(cornerRadius: 10))
                    .contentShape(.rect)
                }
                .buttonStyle(Press())
                .accessibilityAddTraits(chosen == e ? .isSelected : [])
            }
        }
        HStack(spacing: 8) {
            TextField("Emoji", text: $action.emoji, prompt: Text("🎉")).textFieldStyle(.roundedBorder).controlSize(.large)
            Button(picking ? "Close" : "Pick emoji") { withAnimation(.snappy(duration: 0.3)) { picking.toggle() } }.controlSize(.large)
        }
        if picking { EmojiPicker(text: $action.emoji, accent: accent).transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity)) }
    }
}

private struct ShortcutRecorder: View {
    @Binding var action: Action
    @State private var monitor: Any?

    var body: some View {
        Button(monitor != nil ? "Press keys (Esc to cancel)" : action.keyCode == nil ? "Record shortcut…" : action.keyLabel) {
            monitor == nil ? start() : stop()
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
            if e.keyCode != 53 || !mods.isEmpty {
                action.keyCode = e.keyCode
                action.modifiers = e.modifierFlags.intersection([.command, .option, .control, .shift, .function]).rawValue
                action.keyLabel = Self.label(e, mods)
            }
            stop()
            return nil
        }
    }
    private func stop() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }

    private static func label(_ e: NSEvent, _ m: NSEvent.ModifierFlags) -> String {
        let names: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        let key = names[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "?").uppercased()
        return (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "")
            + (m.contains(.shift) ? "⇧" : "") + (m.contains(.command) ? "⌘" : "") + key
    }
}

