import AppKit
import SwiftUI
import ThunkCore

func drawKnocker(in r: CGRect, color: NSColor, line: CGFloat) {
    color.set()
    let u = r.width
    let plate = CGRect(x: r.midX - u * 0.13, y: r.minY + u * 0.70, width: u * 0.26, height: u * 0.26)
    NSBezierPath(ovalIn: plate).fill()
    let ring = NSBezierPath(ovalIn: CGRect(x: r.midX - u * 0.30, y: r.minY + u * 0.13, width: u * 0.60, height: u * 0.60))
    ring.lineWidth = line
    ring.stroke()
    NSBezierPath(ovalIn: CGRect(x: r.midX - u * 0.12, y: r.minY + u * 0.02, width: u * 0.24, height: u * 0.24)).fill()
}

func writeIcon(to path: String) {
    let px = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let door = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.10, green: 0.42, blue: 0.40, alpha: 1),
               ending: NSColor(srgbRed: 0.04, green: 0.25, blue: 0.26, alpha: 1))!.draw(in: door, angle: -90)
    drawKnocker(in: CGRect(x: 232, y: 225, width: 560, height: 560), color: NSColor(srgbRed: 0.94, green: 0.76, blue: 0.40, alpha: 1), line: 58)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private lazy var engine = Engine()
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var setup: NSWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        Journal.note("start \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
        Journal.watchForStalls()
        _ = engine
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { drawKnocker(in: $0, color: .black, line: 1.7); return true }
        icon.isTemplate = true
        icon.accessibilityDescription = "Thunk"
        statusItem.button?.image = icon
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        let main = NSMenu(), app = NSMenuItem(), edit = NSMenuItem()
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.submenu?.addItem(withTitle: "Quit Thunk", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        edit.submenu = NSMenu(title: "Edit")
        for (title, sel, key) in [("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.submenu?.addItem(withTitle: title, action: Selector(sel), keyEquivalent: key)
        }
        main.items = [app, edit]
        NSApp.mainMenu = main

        if !UserDefaults.standard.bool(forKey: "setupDone") { showSetup() }
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if setup != nil { showSetup() } else { showSettings() }
        return false
    }
    func applicationWillTerminate(_ n: Notification) { engine.shutdown() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let info = switch engine.status {
        case .listening: engine.lastEvent
        case .paused: "Paused"
        case .failed(let why): why
        }
        menu.addItem(withTitle: info, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        add(menu, engine.settings.enabled ? "Pause" : "Start Listening", #selector(toggle), "")
        let profiles = NSMenu()
        for p in engine.profiles {
            let item = NSMenuItem(title: "\(p.emoji) \(p.name)", action: #selector(chooseProfile), keyEquivalent: "")
            item.target = self
            item.representedObject = p.id
            item.state = p.id == engine.profile.id ? .on : .off
            profiles.addItem(item)
        }
        menu.addItem(withTitle: "Profile", action: nil, keyEquivalent: "").submenu = profiles
        add(menu, "Settings…", #selector(showSettings), ",")
        add(menu, "Setup…", #selector(showSetup), "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Thunk", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    private func add(_ menu: NSMenu, _ title: String, _ sel: Selector, _ key: String) {
        menu.addItem(withTitle: title, action: sel, keyEquivalent: key).target = self
    }

    func windowDidChangeOcclusionState(_ n: Notification) {
        guard let w = n.object as? NSWindow, w === window else { return }
        engine.visible = w.occlusionState.contains(.visible)
    }

    func windowWillClose(_ n: Notification) {
        if n.object as? NSWindow === setup {
            setup = nil
            UserDefaults.standard.set(true, forKey: "setupDone")
        } else { window = nil }
        if setup == nil, window == nil { NSApp.setActivationPolicy(.accessory) }
    }

    @objc private func chooseProfile(_ item: NSMenuItem) {
        if let id = item.representedObject as? String { engine.use(id) }
    }

    @objc private func toggle() { engine.settings.enabled.toggle() }

    @objc func showSettings() {
        if window == nil {
            engine.visible = true
            window = open(SettingsView(engine: engine), size: SettingsView.size)
        }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    @objc func showSetup() {
        if setup == nil {
            setup = open(SetupView(engine: engine, teach: { [weak self] in
                self?.finishSetup()
                self?.engine.startLesson()
            }, finish: { [weak self] in self?.finishSetup() }), size: CGSize(width: 440, height: 560))
        }
        NSApp.activate()
        setup?.makeKeyAndOrderFront(nil)
    }

    private func finishSetup() {
        showSettings()
        setup?.close()
    }

    private func open<V: View>(_ view: V, size: CGSize) -> NSWindow {
        let w = Self.makeWindow(view, size: size)
        w.delegate = self
        NSApp.setActivationPolicy(.regular)
        return w
    }

    static func makeWindow<V: View>(_ view: V, size: CGSize) -> NSWindow {
        let host = NSHostingView(rootView: view)
        host.safeAreaRegions = []
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "Thunk"
        w.contentView = host
        w.setContentSize(size)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }
}

let args = CommandLine.arguments
if args.count == 3, args[1] == "--write-icon" {
    writeIcon(to: args[2])
} else {
    #if DEBUG
    if DevTools.run(args) { exit(0) }
    #endif
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
