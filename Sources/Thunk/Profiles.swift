import SwiftUI

struct Profile: Codable, Identifiable, Equatable {
    static let mainID = "main"
    var id = UUID().uuidString
    var name: String
    var emoji: String
}

struct ProfileMenu: View {
    @ObservedObject var engine: Engine
    @State private var draft: ProfileDraft?
    @State private var deleting = false

    var body: some View {
        Menu {
            ForEach(engine.profiles) { p in
                Toggle("\(p.emoji) \(p.name)", isOn: Binding(get: { p.id == engine.profile.id }, set: { _ in engine.use(p.id) }))
            }
            Divider()
            Button("Yeni profil…") { draft = ProfileDraft(profile: Profile(name: "", emoji: "🙂"), isNew: true) }
            Button("Profili düzenle…") { draft = ProfileDraft(profile: engine.profile, isNew: false) }
            Button("Profili sil…", role: .destructive) { deleting = true }.disabled(engine.profiles.count < 2)
        } label: {
            Text("\(engine.profile.emoji)  \(engine.profile.name)")
        }
        .menuStyle(.button).buttonStyle(.bordered).controlSize(.large).fixedSize()
        .disabled(engine.lesson != nil)
        .help("Profil değiştir")
        .sheet(item: $draft) { ProfileEditor(engine: engine, draft: $0) }
        .confirmationDialog("\(engine.profile.name) silinsin mi?", isPresented: $deleting) {
            Button("Sil", role: .destructive) { engine.deleteProfile(engine.profile.id) }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("Eylemleri ve öğrettiğin vuruşlar da silinir. Geri alınamaz.") }
    }
}

struct ProfileDraft: Identifiable {
    var profile: Profile
    let isNew: Bool
    var id: String { profile.id }
}

struct ProfileEditor: View {
    static let faces = ["🙂", "😎", "🤓", "🥳", "🤠", "🦊", "🐼", "🦁", "🐸", "🦄", "🐙", "🚀", "🎮", "🎧", "💼", "🏠", "🎬", "⚽️"]
    @ObservedObject var engine: Engine
    @State var draft: ProfileDraft
    @State private var copies = true
    @Environment(\.dismiss) private var dismiss

    private var name: String { draft.profile.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(draft.isNew ? "Yeni profil" : "Profili düzenle").font(.system(size: 20, weight: .bold)).fontWidth(.expanded)
            TextField("Ad", text: $draft.profile.name, prompt: Text("Ad")).textFieldStyle(.roundedBorder).controlSize(.large).onSubmit(save)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 9), spacing: 6) {
                ForEach(Self.faces, id: \.self) { e in
                    Button { draft.profile.emoji = e } label: {
                        Text(e).font(.system(size: 20)).frame(width: 34, height: 34)
                            .background(draft.profile.emoji == e ? Color.brass : .primary.opacity(0.06), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.profile.emoji == e ? .isSelected : [])
                }
            }
            if draft.isNew {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Şu anki profili kopyala", isOn: $copies)
                    Text(copies ? "Eylemler ve öğretilen vuruşlar aynen gelir." : "Boş başlar. Başka biri kullanacaksa bunu seç, kendi vuruşunu öğretsin.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                Button("Vazgeç", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(draft.isNew ? "Oluştur" : "Kaydet", action: save).keyboardShortcut(.defaultAction).disabled(name.isEmpty)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 420)
    }

    private func save() {
        guard !name.isEmpty else { return }
        draft.profile.name = String(name.prefix(24))
        if draft.isNew { engine.addProfile(draft.profile, copying: copies) } else { engine.updateProfile(draft.profile) }
        dismiss()
    }
}
