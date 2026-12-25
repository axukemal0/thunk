import SwiftUI

struct Profile: Codable, Identifiable, Equatable {
    static let mainID = "main"
    var id = UUID().uuidString
    var name: String
    var emoji: String
}

struct ProfileButton: View {
    @ObservedObject var engine: Engine
    @Binding var open: Bool

    var body: some View {
        Button { withAnimation(.snappy(duration: 0.28)) { open.toggle() } } label: {
            HStack(spacing: 8) {
                Text(engine.profile.emoji)
                Text(engine.profile.name).fontWeight(.medium).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(open ? 180 : 0))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14).frame(height: 32)
            .background(.white.opacity(open ? 0.24 : 0.14), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(Press())
        .disabled(engine.lesson != nil)
        .accessibilityLabel("Profile: \(engine.profile.name)")
    }
}

struct ProfileCard: View {
    static let faces = ["🙂", "😎", "🤓", "🥳", "🤠", "🦊", "🐼", "🦁", "🐸", "🦄", "🐙", "🚀", "🎮", "🎧", "💼", "🏠", "🎬", "⚽️"]
    enum Page: Equatable { case list, edit(Profile, isNew: Bool), delete(Profile) }
    @ObservedObject var engine: Engine
    let close: () -> Void
    @State var page = Page.list
    @State private var copies = true

    var body: some View {
        Group {
            switch page {
            case .list: list
            case .edit(let p, let isNew): editor(p, isNew)
            case .delete(let p): removal(p)
            }
        }
        .padding(14)
        .frame(width: 290)
        .background(Color(hex: 0x0B3338), in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.14)) }
        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private func go(_ p: Page) { withAnimation(.snappy(duration: 0.25)) { page = p } }

    private var list: some View {
        VStack(spacing: 4) {
            ForEach(engine.profiles) { p in
                let on = p.id == engine.profile.id
                HStack(spacing: 10) {
                    Button {
                        engine.use(p.id)
                        close()
                    } label: {
                        HStack(spacing: 10) {
                            Text(p.emoji).font(.system(size: 20)).frame(width: 36, height: 36).background(.white.opacity(0.1), in: .circle)
                            Text(p.name).fontWeight(on ? .semibold : .regular).lineLimit(1)
                            Spacer()
                            if on { Image(systemName: "checkmark").foregroundStyle(Color.brass).fontWeight(.bold) }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
                    icon("pencil", "Edit \(p.name)") { go(.edit(p, isNew: false)) }
                    if engine.profiles.count > 1 { icon("trash", "Delete \(p.name)") { go(.delete(p)) } }
                }
                .padding(6)
                .background(on ? .white.opacity(0.1) : .clear, in: .rect(cornerRadius: 12))
            }
            wide("New profile", filled: false) { go(.edit(Profile(name: "", emoji: "🙂"), isNew: true)) }.padding(.top, 6)
        }
    }

    private func editor(_ p: Profile, _ isNew: Bool) -> some View {
        let name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 14) {
            Text(isNew ? "New profile" : "Edit profile").font(.system(size: 16, weight: .semibold))
            TextField("Name", text: Binding(get: { p.name }, set: { page = .edit(Profile(id: p.id, name: String($0.prefix(24)), emoji: p.emoji), isNew: isNew) }), prompt: Text("Name"))
                .textFieldStyle(.plain).padding(.horizontal, 12).frame(height: 36).background(.white.opacity(0.1), in: .rect(cornerRadius: 10))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(Self.faces, id: \.self) { e in
                    Button { page = .edit(Profile(id: p.id, name: p.name, emoji: e), isNew: isNew) } label: {
                        Text(e).font(.system(size: 19)).frame(width: 36, height: 36)
                            .background(p.emoji == e ? Color.brass : .white.opacity(0.1), in: .circle)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(p.emoji == e ? .isSelected : [])
                }
            }
            if isNew {
                Toggle("Copy current profile", isOn: $copies).toggleStyle(.switch).tint(.brass)
                Text(copies ? "Keeps the actions and taught knocks." : "Starts empty. Best for someone else, who can teach their own knocks.")
                    .font(.callout).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                wide("Cancel", filled: false) { go(.list) }
                wide(isNew ? "Create" : "Save", filled: true) {
                    let done = Profile(id: p.id, name: name, emoji: p.emoji)
                    if isNew { engine.addProfile(done, copying: copies); close() } else { engine.updateProfile(done); go(.list) }
                }
                .disabled(name.isEmpty).opacity(name.isEmpty ? 0.4 : 1)
            }
        }
    }

    private func removal(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Delete \(p.name)?").font(.system(size: 16, weight: .semibold))
            Text("Its actions and taught knocks are deleted too. This cannot be undone.").foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            HStack {
                wide("Cancel", filled: false) { go(.list) }
                wide("Delete", filled: true) { engine.deleteProfile(p.id); go(.list) }
            }
        }
    }

    private func icon(_ symbol: String, _ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).font(.system(size: 13)).frame(width: 28, height: 28).contentShape(.rect) }
            .buttonStyle(Press()).foregroundStyle(.white.opacity(0.65)).help(label).accessibilityLabel(label)
    }
    private func wide(_ title: String, filled: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).fontWeight(.medium).frame(maxWidth: .infinity).frame(height: 34)
                .foregroundStyle(filled ? Color.ink : .white)
                .background(filled ? Color.brass : .white.opacity(0.12), in: .rect(cornerRadius: 10))
                .contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
