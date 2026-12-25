import SwiftUI

struct SetupView: View {
    @ObservedObject var engine: Engine
    let teach: () -> Void
    let finish: () -> Void
    @State private var installed = Installer.isInstalled
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                Text("Thunk").font(.system(size: 30, weight: .bold)).fontWidth(.expanded).foregroundStyle(.white)
                Text("Knock on your MacBook. It does the rest.").foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity).padding(.top, 40).padding(.bottom, 26)
            .background(WindowHandle())
            .background(LinearGradient(colors: [Color(hex: 0x1A6B69), Color(hex: 0x0B3B40)], startPoint: .top, endPoint: .bottom))

            VStack(spacing: 20) {
                step(1, "Copy to Applications", "Optional. It also works from here.", done: installed, button: "Copy") {
                    problem = Installer.install()
                    installed = Installer.isInstalled
                }
                step(2, "Allow", "Turn on Thunk in the list. Lets it send keys and stay quiet while you type.", done: engine.trusted, button: "Allow") {
                    engine.requestPermission()
                }
                step(3, "Teach the zones", "Knock eight times in each of four places.", done: engine.taught, button: "Start", action: teach)
                if let problem { Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(28)
            Spacer(minLength: 0)
            Button(action: finish) { Text("Done").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(Color(hex: 0x1A6B69)).controlSize(.large)
                .padding(.horizontal, 28).padding(.bottom, 24)
        }
        .frame(width: 440, height: 560)
    }

    private func step(_ n: Int, _ title: String, _ note: String, done: Bool, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(done ? Color(hex: 0x1A6B69) : Color.brass)
                if done { Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.white) } else {
                    Text("\(n)").fontWeight(.bold).foregroundStyle(Color.ink)
                }
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !done { Button(button, action: action).controlSize(.large) }
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor enum Installer {
    private static let target = URL(fileURLWithPath: "/Applications/Thunk.app")

    static var isInstalled: Bool { Bundle.main.bundleURL.path.hasPrefix("/Applications/") }

    static func install() -> String? {
        let files = FileManager.default
        do {
            if files.fileExists(atPath: target.path) { try files.trashItem(at: target, resultingItemURL: nil) }
            try files.copyItem(at: Bundle.main.bundleURL, to: target)
        } catch { return "Could not copy: \(error.localizedDescription)" }
        let options = NSWorkspace.OpenConfiguration()
        options.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: target, configuration: options) { app, _ in
            if app != nil { DispatchQueue.main.async { NSApp.terminate(nil) } }
        }
        return nil
    }
}
