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
        EmojiGroup("Party", "party.popper", "🎉 🎊 🥳 🎈 🎁 🎂 🍰 🧁 🍾 🥂 🍻 🎆 🎇 ✨ 🌟 ⭐️ 💫 🏆 🥇 🏅 🎖️ 👑 💎 🪩 🎀 🪅 🎄 🎃 🕯️ 🎵 🎶 🎤 🎸 🥁 🎺 🎷"),
        EmojiGroup("Faces", "face.smiling", "😀 😄 😁 😆 😅 😂 🤣 😊 😇 🙂 😉 😍 🥰 😘 😜 🤪 😎 🤩 🤓 🧐 🤔 🤨 😏 😴 🤤 😭 😱 😡 🤯 🥶 🥵 😈 💀 👻 👽 🤖 💩 🤡 🫠 🫡 🤠 🥸 😺 😹 😻 🙀"),
        EmojiGroup("Hands", "hand.thumbsup", "👏 🙌 👍 👎 👊 ✊ 🤜 🤛 🤝 🙏 👋 🤚 ✋ 🖖 👌 🤌 🤏 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ 🫶 🫰 💪 🦾 💅 👀 👁️ 🧠 🫀"),
        EmojiGroup("Hearts", "heart", "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 🩷 🩵 🩶 💔 ❤️‍🔥 💕 💞 💓 💗 💖 💘 💝 💟 💋 💌 🌹 🥀 💐"),
        EmojiGroup("Animals", "pawprint", "🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🙈 🙉 🙊 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🦇 🐺 🐴 🦄 🐝 🦋 🐌 🐞 🐢 🐍 🦎 🦖 🐙 🦑 🦐 🦀 🐠 🐬 🐳 🦈 🐊 🐘 🦒 🦥 🦔 🐉"),
        EmojiGroup("Food", "fork.knife", "🍎 🍊 🍋 🍌 🍉 🍇 🍓 🫐 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🥑 🌶️ 🌽 🥕 🥐 🥨 🧀 🥞 🍳 🍕 🍔 🍟 🌭 🌮 🌯 🥙 🍝 🍜 🍣 🍤 🍙 🍦 🍩 🍪 🍫 🍬 🍭 🍿 ☕️ 🍵 🧃 🥤 🧋"),
        EmojiGroup("Nature", "leaf", "🌸 🌷 🌻 🌺 🌼 🌹 🍀 🌿 🍃 🍁 🍂 🌵 🌴 🌲 🍄 🌍 🌙 🌕 ☀️ 🌤️ ⛅️ 🌧️ ⛈️ ❄️ ☃️ ⛄️ 🌈 🌊 💧 🔥 ⚡️ 💥 🌪️ ☄️ 🪐 🌋"),
        EmojiGroup("Games and sports", "gamecontroller", "⚽️ 🏀 🏈 ⚾️ 🎾 🏐 🎱 🏓 🏸 🥊 🥋 🛹 ⛸️ 🎿 🏂 🏋️ 🚴 🏄 🎮 🕹️ 🎲 🎯 🎳 🧩 ♟️ 🃏 🎰 🎬 🎨 🎭"),
        EmojiGroup("Objects", "lightbulb", "🚀 🛸 ✈️ 🚁 🏎️ 🚗 🏍️ 🚲 ⛵️ 🚂 💡 💣 🧨 🔨 🪓 🔧 ⚙️ 🧲 🔔 📣 📢 💻 📱 ⌚️ 📷 🔋 💸 💵 💰 🤑 📈 📉 ✅ ❌ ❗️ ❓ 💯 🚨 🧿 🪄 🔮 🧸 🗿"),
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
                ForEach(Array(chosen.prefix(8).enumerated()), id: \.offset) { i, e in
                    Button {
                        var list = chosen
                        list.remove(at: i)
                        text = list.joined()
                    } label: { Text(e).font(.system(size: 20)) }
                        .buttonStyle(Press()).help("Remove").accessibilityLabel("Remove \(e)")
                }
                if chosen.isEmpty { Text("Pick emoji below").foregroundStyle(.secondary) }
                Spacer(minLength: 8)
                if !chosen.isEmpty { Button("Clear") { text = "" }.controlSize(.small) }
            }
            .frame(height: 26)

            VStack(alignment: .leading, spacing: 6) {
                Text("Ready-made mixes").font(.callout).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(EmojiGroup.mixes, id: \.self) { mix in
                        Button { text = mix } label: {
                            Text(mix).font(.system(size: 13)).tracking(-1).fixedSize().frame(maxWidth: .infinity).frame(height: 28)
                                .background(text == mix ? AnyShapeStyle(accent.opacity(0.45)) : AnyShapeStyle(.primary.opacity(0.06)), in: .rect(cornerRadius: 7))
                        }
                        .buttonStyle(Press())
                    }
                }
            }

            HStack(spacing: 0) {
                ForEach(EmojiGroup.all) { g in
                    Button { withAnimation(.snappy(duration: 0.2)) { group = g.id } } label: {
                        Image(systemName: g.symbol).font(.system(size: 14)).frame(maxWidth: .infinity).frame(height: 28)
                            .foregroundStyle(group == g.id ? Color.ink : .primary)
                            .background(group == g.id ? AnyShapeStyle(accent) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 7))
                            .contentShape(.rect)
                    }
                    .buttonStyle(Press()).help(g.title).accessibilityLabel(g.title)
                    .accessibilityAddTraits(group == g.id ? .isSelected : [])
                }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 8), spacing: 4) {
                    ForEach(EmojiGroup.all.first { $0.id == group }?.emoji ?? [], id: \.self) { e in
                        let on = chosen.contains(e)
                        Button { toggle(e) } label: {
                            Text(e).font(.system(size: 22)).frame(width: 34, height: 34)
                                .background(on ? accent.opacity(0.45) : .clear, in: .rect(cornerRadius: 8))
                                .contentShape(.rect)
                        }
                        .buttonStyle(Press())
                        .disabled(!on && chosen.count >= Self.limit)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .frame(height: 190)
        }
        .padding(12)
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14))
    }

    private func toggle(_ e: String) {
        var list = chosen
        if let i = list.firstIndex(of: e) { list.remove(at: i) } else { list.append(e) }
        text = list.joined()
    }
}
