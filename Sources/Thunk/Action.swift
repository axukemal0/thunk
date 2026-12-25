import AppKit
import ApplicationServices
import ThunkCore

enum ActionKind: String, Codable, CaseIterable, Identifiable {
    case none, muteOutput, muteMic, playPause, nextTrack, previousTrack
    case screenshot, lockScreen, keyShortcut, openApp, openURL, runShortcut, shell, reaction
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Hiçbir şey yapma"
        case .muteOutput: "Sesi kapat / aç"
        case .muteMic: "Mikrofonu kapat / aç"
        case .playPause: "Oynat / duraklat"
        case .nextTrack: "Sonraki parça"
        case .previousTrack: "Önceki parça"
        case .screenshot: "Ekran görüntüsü aracı"
        case .lockScreen: "Ekranı kilitle"
        case .keyShortcut: "Klavye kısayolu"
        case .openApp: "Uygulama aç"
        case .openURL: "Web sayfası aç"
        case .runShortcut: "Kestirme çalıştır"
        case .shell: "Terminal komutu"
        case .reaction: "Emoji efekti"
        }
    }

    var symbol: String {
        switch self {
        case .none: "circle.dashed"
        case .muteOutput: "speaker.slash.fill"
        case .muteMic: "mic.slash.fill"
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.fill"
        case .previousTrack: "backward.fill"
        case .screenshot: "camera.viewfinder"
        case .lockScreen: "lock.fill"
        case .keyShortcut: "command"
        case .openApp: "app.fill"
        case .openURL: "globe"
        case .runShortcut: "square.stack.3d.up.fill"
        case .shell: "terminal.fill"
        case .reaction: "sparkles"
        }
    }

    var needsAccessibility: Bool {
        [.playPause, .nextTrack, .previousTrack, .lockScreen, .keyShortcut].contains(self)
    }

    static let groups: [[ActionKind]] = [
        [.none], [.muteOutput, .muteMic, .playPause, .nextTrack, .previousTrack],
        [.screenshot, .lockScreen, .openApp, .openURL], [.keyShortcut, .runShortcut, .shell], [.reaction],
    ]
}

struct Action: Codable, Equatable {
    var kind: ActionKind = .none
    var keyCode: UInt16?
    var modifiers: UInt = 0
    var keyLabel = ""
    var appPath = ""
    var url = ""
    var shortcutName = ""
    var command = ""
    var emoji = "🎉"
    var effect: EffectStyle?

    var summary: String {
        switch kind {
        case .none: "Boş"
        case .keyShortcut where keyCode != nil: keyLabel
        case .openApp where !appPath.isEmpty: FileManager.default.displayName(atPath: appPath)
        case .openURL where !url.isEmpty: url
        case .runShortcut where !shortcutName.isEmpty: shortcutName
        case .reaction: "\(emoji.prefix(2)) \((effect ?? .fireworks).title)"
        default: kind.title
        }
    }
}

enum ActionRunner {
    @MainActor static func run(_ a: Action, from zone: Zone? = nil) -> String? {
        if a.kind.needsAccessibility, !AXIsProcessTrusted() { return "Bu eylem için Erişilebilirlik izni gerekiyor." }
        switch a.kind {
        case .none: break
        case .muteOutput:
            return script("set volume output muted (not (output muted of (get volume settings)))")
        case .muteMic: return toggleMic()
        case .playPause: mediaKey(16)
        case .nextTrack: mediaKey(17)
        case .previousTrack: mediaKey(18)
        case .screenshot:
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"),
                                               configuration: .init())
        case .lockScreen: press(12, [.maskControl, .maskCommand])
        case .keyShortcut:
            guard let code = a.keyCode else { return "Önce bir kısayol kaydet." }
            press(code, cgFlags(a.modifiers))
        case .openApp:
            guard FileManager.default.fileExists(atPath: a.appPath) else { return "Önce bir uygulama seç." }
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: a.appPath), configuration: .init())
        case .openURL:
            let text = a.url.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, let url = URL(string: text.contains("://") ? text : "https://" + text) else {
                return "Geçerli bir adres yaz."
            }
            NSWorkspace.shared.open(url)
        case .runShortcut:
            guard !a.shortcutName.isEmpty else { return "Önce bir kestirme seç." }
            return launch("/usr/bin/shortcuts", ["run", a.shortcutName])
        case .shell:
            guard !a.command.isEmpty else { return "Önce bir komut yaz." }
            return launch("/bin/zsh", ["-lc", a.command])
        case .reaction: Reaction.play(a.effect ?? .fireworks, emoji: a.emoji, from: zone)
        }
        return nil
    }

    private static func launch(_ path: String, _ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        do { try p.run(); return nil } catch { return error.localizedDescription }
    }

    @discardableResult private static func script(_ source: String) -> String? {
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error?[NSAppleScript.errorMessage] as? String
    }

    private static func toggleMic() -> String? {
        let current = NSAppleScript(source: "input volume of (get volume settings)")?
            .executeAndReturnError(nil).int32Value ?? 0
        let d = UserDefaults.standard
        if current > 0 {
            d.set(Int(current), forKey: "micVolume")
            return script("set volume input volume 0")
        }
        let saved = d.integer(forKey: "micVolume")
        return script("set volume input volume \(saved > 0 ? saved : 75)")
    }

    private static func press(_ code: UInt16, _ flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    private static func cgFlags(_ raw: UInt) -> CGEventFlags {
        let m = NSEvent.ModifierFlags(rawValue: raw)
        var f: CGEventFlags = []
        if m.contains(.command) { f.insert(.maskCommand) }
        if m.contains(.option) { f.insert(.maskAlternate) }
        if m.contains(.control) { f.insert(.maskControl) }
        if m.contains(.shift) { f.insert(.maskShift) }
        if m.contains(.function) { f.insert(.maskSecondaryFn) }
        return f
    }

    private static func mediaKey(_ key: Int) {
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            NSEvent.otherEvent(with: .systemDefined, location: .zero,
                               modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: (key << 16) | (state << 8), data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
