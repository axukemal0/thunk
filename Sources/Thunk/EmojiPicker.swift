import SwiftUI

struct EmojiGroup: Identifiable {
    let title: String
    let symbol: String
    let emoji: [String]
    var id: String { title }

    init(_ title: String, _ symbol: String, _ list: String) {
        self.title = title; self.symbol = symbol
        emoji = list.split(separator: " ").map(String.init)
    }

    static let mixes = ["🎉 🥳 🎊", "❤️ 💖 💘", "👏 🙌 🤩", "👻 🎃 🦇", "🔥 💥 ⚡️", "😂 🤣 😹", "🐶 🐱 🐰", "🍕 🍔 🍟", "⚽️ 🏆 🥇", "🚀 🪐 ⭐️", "🌸 🌷 🦋", "💸 💰 🤑"]
        .map { $0.replacingOccurrences(of: " ", with: "") }

    static let all = [
        EmojiGroup("Kutlama", "party.popper", "🎉 🎊 🥳 🎈 🎁 🎂 🍰 🧁 🍾 🥂 🍻 🎆 🎇 ✨ 🌟 ⭐️ 💫 🏆 🥇 🏅 🎖️ 👑 💎 🪩 🎀 🪅 🎄 🎃 🕯️ 🎵 🎶 🎤 🎸 🥁 🎺 🎷"),
        EmojiGroup("Yüzler", "face.smiling", "😀 😄 😁 😆 😅 😂 🤣 😊 😇 🙂 😉 😍 🥰 😘 😜 🤪 😎 🤩 🤓 🧐 🤔 🤨 😏 😴 🤤 😭 😱 😡 🤯 🥶 🥵 😈 💀 👻 👽 🤖 💩 🤡 🫠 🫡 🤠 🥸 😺 😹 😻 🙀"),
        EmojiGroup("Eller", "hand.thumbsup", "👏 🙌 👍 👎 👊 ✊ 🤜 🤛 🤝 🙏 👋 🤚 ✋ 🖖 👌 🤌 🤏 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ 🫶 🫰 💪 🦾 💅 👀 👁️ 🧠 🫀"),
        EmojiGroup("Kalpler", "heart", "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 🩷 🩵 🩶 💔 ❤️‍🔥 💕 💞 💓 💗 💖 💘 💝 💟 💋 💌 🌹 🥀 💐"),
        EmojiGroup("Hayvanlar", "pawprint", "🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🙈 🙉 🙊 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🦇 🐺 🐴 🦄 🐝 🦋 🐌 🐞 🐢 🐍 🦎 🦖 🐙 🦑 🦐 🦀 🐠 🐬 🐳 🦈 🐊 🐘 🦒 🦥 🦔 🐉"),
        EmojiGroup("Yiyecek", "fork.knife", "🍎 🍊 🍋 🍌 🍉 🍇 🍓 🫐 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🥑 🌶️ 🌽 🥕 🥐 🥨 🧀 🥞 🍳 🍕 🍔 🍟 🌭 🌮 🌯 🥙 🍝 🍜 🍣 🍤 🍙 🍦 🍩 🍪 🍫 🍬 🍭 🍿 ☕️ 🍵 🧃 🥤 🧋"),
        EmojiGroup("Doğa", "leaf", "🌸 🌷 🌻 🌺 🌼 🌹 🍀 🌿 🍃 🍁 🍂 🌵 🌴 🌲 🍄 🌍 🌙 🌕 ☀️ 🌤️ ⛅️ 🌧️ ⛈️ ❄️ ☃️ ⛄️ 🌈 🌊 💧 🔥 ⚡️ 💥 🌪️ ☄️ 🪐 🌋"),
        EmojiGroup("Oyun ve spor", "gamecontroller", "⚽️ 🏀 🏈 ⚾️ 🎾 🏐 🎱 🏓 🏸 🥊 🥋 🛹 ⛸️ 🎿 🏂 🏋️ 🚴 🏄 🎮 🕹️ 🎲 🎯 🎳 🧩 ♟️ 🃏 🎰 🎬 🎨 🎭"),
        EmojiGroup("Nesneler", "lightbulb", "🚀 🛸 ✈️ 🚁 🏎️ 🚗 🏍️ 🚲 ⛵️ 🚂 💡 💣 🧨 🔨 🪓 🔧 ⚙️ 🧲 🔔 📣 📢 💻 📱 ⌚️ 📷 🔋 💸 💵 💰 🤑 📈 📉 ✅ ❌ ❗️ ❓ 💯 🚨 🧿 🪄 🔮 🧸 🗿"),
    ]
}

struct EmojiPicker: View {
    static let limit = 12
    @Binding var text: String
    let accent: Color
    @State private var group = EmojiGroup.all[0].id

    private var chosen: [String] { text.filter { !$0.isWhitespace }.map(String.init) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 4) {
                ForEach(Array(chosen.enumerated()), id: \.offset) { i, e in
                    Button {
                        var list = chosen
                        list.remove(at: i)
                        text = list.joined()
                    } label: { Text(e).font(.system(size: 20)) }
                        .buttonStyle(.plain).help("Çıkar").accessibilityLabel("\(e) çıkar")
                }
                if chosen.isEmpty { Text("Aşağıdan emoji seç").foregroundStyle(.secondary) }
                Spacer(minLength: 8)
                if !chosen.isEmpty { Button("Temizle") { text = "" }.controlSize(.small) }
            }
            .frame(height: 26)

            VStack(alignment: .leading, spacing: 6) {
                Text("Hazır karışımlar").font(.callout).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                    ForEach(EmojiGroup.mixes, id: \.self) { mix in
                        Button { text = mix } label: {
                            Text(mix).font(.system(size: 13)).tracking(-1).fixedSize().frame(maxWidth: .infinity).frame(height: 28)
                                .background(text == mix ? AnyShapeStyle(accent.opacity(0.45)) : AnyShapeStyle(.primary.opacity(0.06)), in: .rect(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 0) {
                ForEach(EmojiGroup.all) { g in
                    Button { group = g.id } label: {
                        Image(systemName: g.symbol).font(.system(size: 14)).frame(maxWidth: .infinity).frame(height: 28)
                            .foregroundStyle(group == g.id ? Color.ink : .primary)
                            .background(group == g.id ? AnyShapeStyle(accent) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 7))
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain).help(g.title).accessibilityLabel(g.title)
                    .accessibilityAddTraits(group == g.id ? .isSelected : [])
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 10), spacing: 4) {
                    ForEach(EmojiGroup.all.first { $0.id == group }?.emoji ?? [], id: \.self) { e in
                        let on = chosen.contains(e)
                        Button { toggle(e) } label: {
                            Text(e).font(.system(size: 22)).frame(width: 34, height: 34)
                                .background(on ? accent.opacity(0.45) : .clear, in: .rect(cornerRadius: 8))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(!on && chosen.count >= Self.limit)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .frame(height: 190)
        }
        .padding(16)
        .frame(width: 400)
    }

    private func toggle(_ e: String) {
        var list = chosen
        if let i = list.firstIndex(of: e) { list.remove(at: i) } else { list.append(e) }
        text = list.joined()
    }
}
