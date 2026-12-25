import SwiftUI
import ThunkCore
import UniformTypeIdentifiers

struct SettingsView: View {
    static let size = CGSize(width: 980, height: 640)
    @ObservedObject var engine: Engine
    @State private var shortcuts: [String] = []
    @State private var showsSettings = false

    var body: some View {
        HStack(spacing: 0) {
            stage.frame(width: 620)
            panel.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
        .task { shortcuts = await Self.loadShortcuts() }
    }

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
                    Menu("Yanlış yer mi?") {
                        Section("Aslında nereye vurdun?") {
                            ForEach(Zone.allCases, id: \.self) { z in Button(z.title) { engine.correct(to: z) } }
                        }
                    }
                    .menuStyle(.button).buttonStyle(.bordered).fixedSize()
                    .disabled(engine.lastKnocks.isEmpty)
                    .help("Son vuruşun doğru yerini seç, Thunk öğrensin")
                }
                Toggle("Dinle", isOn: $engine.settings.enabled).toggleStyle(.switch).tint(.brass)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 28).padding(.bottom, 22)
        }
        .padding(.top, 38)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { ProfileMenu(engine: engine).padding(16) }
        .background {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x1A6B69), Color(hex: 0x0B3B40), Color(hex: 0x06282B)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [glow.opacity(0.34), .clear], center: UnitPoint(x: glowX, y: 0.36), startRadius: 0, endRadius: 380)
                    .animation(.easeInOut(duration: 0.45), value: engine.selected)
            }
            .contentShape(.rect)
            .gesture(WindowDragGesture())
            .allowsWindowActivationEvents(true)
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
        case .listening: engine.lesson == nil ? engine.lastEvent : "Öğreniyor"
        case .paused: "Duraklatıldı"
        case .failed(let why): why
        }
    }

    @ViewBuilder private var panel: some View {
        if let lesson = engine.lesson { LessonPanel(engine: engine, lesson: lesson) } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(showsSettings ? "Ayarlar" : engine.taught ? engine.selected?.title ?? "" : "Her yer")
                        .font(.system(size: 24, weight: .bold)).fontWidth(.expanded)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Button { showsSettings.toggle() } label: {
                        Image(systemName: showsSettings ? "xmark" : "slider.horizontal.3").frame(width: 18, height: 18)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.circle)
                    .help(showsSettings ? "Kapat" : "Ayarlar").accessibilityLabel(showsSettings ? "Ayarları kapat" : "Ayarlar")
                }
                .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 14)
                .background { Color.clear.contentShape(.rect).gesture(WindowDragGesture()) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { if showsSettings { settings } else { actions } }
                        .padding(.horizontal, 24).padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    @ViewBuilder private var actions: some View {
        let zone = engine.taught ? engine.selected : nil
        if !engine.taught {
            VStack(alignment: .leading, spacing: 10) {
                Text("Ekranın ve trackpad'in iki yanına ayrı eylemler verebilirsin. Önce Thunk'a nereye vurduğunu göster, yaklaşık bir dakika sürer.")
                    .fixedSize(horizontal: false, vertical: true)
                Button("Dört bölgeyi öğret") { engine.startLesson() }.buttonStyle(.borderedProminent).tint(Color(hex: 0x1A6B69)).controlSize(.large)
            }
            .padding(.bottom, 20)
        }
        if engine.needsPermission {
            HStack {
                Label("Tuş göndermek ve yazarken susmak için izin gerekiyor", systemImage: "hand.raised.fill").foregroundStyle(.orange)
                Spacer()
                Button("İzin ver…") { engine.requestPermission() }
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
                         shortcuts: shortcuts) { engine.test(row, zone: zone) }
                .id("\(zone?.rawValue ?? "all")\(row)")
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 22) {
            slider("Vuruş sertliği", value: $engine.settings.threshold, in: 0.024...0.4, low: "Hafif", high: "Sert",
                   note: "\(Engine.format(engine.settings.threshold)) g üstü vuruş sayılır")
            slider("Vuruş arası süre", value: $engine.settings.maxGap, in: 0.25...0.7, low: "Hızlı", high: "Yavaş",
                   note: "\(Int(engine.settings.maxGap * 1000)) ms içinde gelen vuruşlar birleşir")
            Divider()
            toggle("Yazarken ve tıklarken yok say", $engine.settings.ignoreInput)
            toggle("Mac açılınca başlat", Binding(get: { engine.launchAtLogin }, set: { engine.launchAtLogin = $0 }))
            if engine.taught {
                Divider()
                HStack {
                    Button("Daha çok örnek ekle") { showsSettings = false; engine.startLesson(addingToEarlier: true) }
                    Button("Yeniden öğret") { showsSettings = false; engine.startLesson() }
                    Button("Unut", role: .destructive) { showsSettings = false; engine.forgetZones() }
                }
                Text("Yanlış bildiği vuruşu pencerenin altındaki “Yanlış yer mi?” ile düzeltirsen ondan öğrenir.").font(.callout).foregroundStyle(.secondary)
            }
        }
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
        Text(lesson.pausing ? "Tamam" : zone.title).font(.system(size: 24, weight: .bold)).fontWidth(.expanded)
        Text(lesson.pausing ? "Sıradaki bölge geliyor." : hint(zone)).fixedSize(horizontal: false, vertical: true)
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
        .accessibilityElement().accessibilityLabel("\(lesson.progress) / \(Lesson.perZone) vuruş")
        Text("Bölge \(Zone.allCases.firstIndex(of: zone)! + 1) / \(Zone.allCases.count)").foregroundStyle(.secondary)
        Spacer()
        HStack {
            Button("Vazgeç") { engine.cancelLesson() }
            Spacer()
            Button("Son vuruşu sil") { engine.undoLastKnock() }.disabled(lesson.progress == 0 || lesson.pausing)
        }
        .controlSize(.large)
    }

    private func hint(_ z: Zone) -> String {
        switch z {
        case .screenLeft: "Ekranın sol kenarına parmağınla tek tek vur. Her seferinde biraz farklı bir noktaya vur."
        case .screenRight: "Şimdi ekranın sağ kenarına vur. Noktayı ve sertliği biraz değiştir."
        case .palmLeft: "Trackpad'in soluna, avucunu koyduğun yere vur. Trackpad'e değil, noktayı biraz değiştir."
        case .palmRight: "Son bölge: trackpad'in sağındaki boş alan. Noktayı biraz değiştir."
        }
    }

    @ViewBuilder private func summary(_ result: [Zone: (right: Int, total: Int)]) -> some View {
        let right = result.values.reduce(0) { $0 + $1.right }, total = max(1, result.values.reduce(0) { $0 + $1.total })
        let share = Double(right) / Double(total)
        Text(share >= 0.9 ? "Bölgeleri ayırt ediyor" : share >= 0.7 ? "Çoğunu ayırt ediyor" : "Bölgeler karışıyor")
            .font(.system(size: 24, weight: .bold)).fontWidth(.expanded).fixedSize(horizontal: false, vertical: true)
        Text(share >= 0.9 ? "Vuruşlarını tek tek sınadım, sonuç aşağıda."
             : "Karışan bölgelere her seferinde aynı noktadan vurmayı dene ya da örnek ekle.").fixedSize(horizontal: false, vertical: true)
        VStack(spacing: 14) {
            ForEach(Zone.allCases, id: \.self) { z in
                let r = result[z] ?? (0, 0)
                VStack(alignment: .leading, spacing: 6) {
                    HStack { Text(z.title); Spacer(); Text("\(r.right) / \(r.total) doğru").monospacedDigit().foregroundStyle(.secondary) }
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
            Button { engine.acceptLesson() } label: { Text("Bölgeleri kullan").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(Color(hex: 0x1A6B69))
            HStack {
                Button("Vazgeç") { engine.cancelLesson() }
                Spacer()
                Button("Örnek ekle") { engine.startLesson(addingToEarlier: true) }
                Button("Baştan") { engine.startLesson() }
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
    let test: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                KnockDots(count: row + 1, size: 8).foregroundStyle(fired ? accent : .primary)
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(accent.opacity(fired ? 0.35 : 0.22), in: .capsule)
                Text(["Tek vuruş", "Çift vuruş", "Üçlü vuruş"][row]).font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Dene", action: test).disabled(action.kind == .none)
            }
            Picker("Eylem", selection: $action.kind) {
                ForEach(ActionKind.groups.indices, id: \.self) { g in
                    if g > 0 { Divider() }
                    ForEach(ActionKind.groups[g]) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
            }
            .labelsHidden().controlSize(.large).buttonSizing(.flexible)
            detail
        }
        .animation(.easeOut(duration: 0.15), value: fired)
    }

    @ViewBuilder private var detail: some View {
        switch action.kind {
        case .keyShortcut: ShortcutRecorder(action: $action)
        case .openApp:
            HStack {
                Text(action.appPath.isEmpty ? "Uygulama seçilmedi" : FileManager.default.displayName(atPath: action.appPath))
                    .foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("Seç…", action: chooseApp)
            }
        case .openURL:
            TextField("Adres", text: $action.url, prompt: Text("ornek.com")).textFieldStyle(.roundedBorder)
        case .runShortcut:
            Picker("Kestirme", selection: $action.shortcutName) {
                Text("Kestirme seç").tag("")
                if !action.shortcutName.isEmpty, !shortcuts.contains(action.shortcutName) { Text(action.shortcutName).tag(action.shortcutName) }
                ForEach(shortcuts, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
        case .shell:
            TextField("Komut", text: $action.command, prompt: Text("say merhaba")).textFieldStyle(.roundedBorder).font(.body.monospaced())
        case .reaction: ReactionEditor(action: $action, accent: accent)
        default: EmptyView()
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        if panel.runModal() == .OK, let url = panel.url { action.appPath = url.path }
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
                Button { action.effect = e } label: {
                    VStack(spacing: 5) {
                        Image(systemName: e.symbol).font(.system(size: 17)).frame(height: 20)
                        Text(e.title).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .foregroundStyle(chosen == e ? Color.ink : .primary)
                    .background(chosen == e ? AnyShapeStyle(accent) : AnyShapeStyle(.primary.opacity(0.06)), in: .rect(cornerRadius: 10))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen == e ? .isSelected : [])
            }
        }
        HStack(spacing: 8) {
            TextField("Emojiler", text: $action.emoji, prompt: Text("🎉")).textFieldStyle(.roundedBorder).controlSize(.large)
            Button("Emoji seç…") { picking = true }.controlSize(.large)
                .popover(isPresented: $picking, arrowEdge: .leading) { EmojiPicker(text: $action.emoji, accent: accent) }
        }
    }
}

private struct ShortcutRecorder: View {
    @Binding var action: Action
    @State private var monitor: Any?

    var body: some View {
        Button(monitor != nil ? "Tuşlara bas (Esc: vazgeç)" : action.keyCode == nil ? "Kısayol kaydet…" : action.keyLabel) {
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
        let names: [UInt16: String] = [36: "↩", 48: "⇥", 49: "Boşluk", 51: "⌫", 53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"]
        let key = names[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "?").uppercased()
        return (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "")
            + (m.contains(.shift) ? "⇧" : "") + (m.contains(.command) ? "⌘" : "") + key
    }
}
