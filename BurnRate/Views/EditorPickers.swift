import SwiftUI

enum EditorPopup: Hashable {
    case icon, nextBilling, startDate
}

struct EditorPopupAnchors: PreferenceKey {
    static let defaultValue: [EditorPopup: Anchor<CGRect>] = [:]
    static func reduce(value: inout [EditorPopup: Anchor<CGRect>], nextValue: () -> [EditorPopup: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct EditorPopupSurface: ViewModifier {
    var radius: CGFloat

    func body(content: Content) -> some View {
        content.background(.white, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(PanelStyle.border).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
    }
}

struct BillingCalendar: View {
    let selection: Date
    let today: Date
    let choose: (Date) -> Void
    @Environment(\.locale) private var locale
    @State private var month: Date

    init(selection: Date, today: Date, choose: @escaping (Date) -> Void) {
        self.selection = selection
        self.today = today
        self.choose = choose
        _month = State(initialValue: Billing.calendar.dateInterval(of: .month, for: selection)!.start)
    }

    var body: some View {
        let calendar = Billing.calendar
        let firstWeekday = calendar.component(.weekday, from: month) - 1
        let days = calendar.range(of: .day, in: .month, for: month)!.count
        let chinese = locale.identifier.hasPrefix("zh")
        let components = calendar.dateComponents([.year, .month], from: month)
        let year = String(components.year!)
        let monthNumber = String(components.month!)
        VStack(spacing: 0) {
            HStack {
                PanelIconButton(title: "calendar.previous", symbol: "chevron.left", size: 20) {
                    month = calendar.date(byAdding: .month, value: -1, to: month)!
                }
                Spacer()
                Group {
                    if chinese { Text("calendar.month \(year) \(monthNumber)") }
                    else { Text(month.formatted(.dateTime.month(.abbreviated).year().locale(locale))) }
                }
                .foregroundStyle(PanelStyle.secondary).fontWeight(.medium)
                Spacer()
                PanelIconButton(title: "calendar.next", symbol: "chevron.right", size: 20) {
                    month = calendar.date(byAdding: .month, value: 1, to: month)!
                }
            }
            .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 2)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<7, id: \.self) { day in
                    Text(LocalizedStringKey("calendar.weekday." + String(day)))
                        .foregroundStyle(PanelStyle.muted).frame(height: 20)
                }
                ForEach(0..<firstWeekday + days, id: \.self) { index in
                    if index < firstWeekday {
                        Color.clear.frame(height: 24)
                    } else {
                        let day = index - firstWeekday
                        let date = calendar.date(byAdding: .day, value: day, to: month)!
                        let selected = calendar.isDate(date, inSameDayAs: selection)
                        let isToday = calendar.isDate(date, inSameDayAs: today)
                        Button { choose(date) } label: {
                            Text(String(day + 1)).fontWeight(selected || isToday ? .semibold : .regular)
                                .foregroundStyle(selected ? .white : isToday ? PanelStyle.accent : PanelStyle.secondary)
                                .frame(maxWidth: .infinity, minHeight: 24)
                                .background(selected ? PanelStyle.accent : isToday ? PanelStyle.accent.opacity(0.13) : .clear,
                                            in: .rect(cornerRadius: 6))
                        }
                        .buttonStyle(PanelButtonStyle(radius: 6))
                        .accessibilityLabel(Text(date.formatted(.dateTime.year().month().day().locale(locale))))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 8)
        }
        .font(.system(size: 11))
        .frame(width: 196)
        .modifier(EditorPopupSurface(radius: 9))
    }
}

struct IconPicker: View {
    let choose: (String) -> Void
    let importImage: () -> Void
    var reset: (() -> Void)?
    @State private var category = 0

    private static let groups: [(title: LocalizedStringResource, emojis: String)] = [
        ("emoji.common", "😀 🎮 🎵 🎬 📱 💻 🖥️ ⌨️ 🎧 📷 🎨 ✏️ 📝 📚 🔧 ⚙️ 🛠️ 🔑 🔒 💡 ⭐ ❤️ 🔥 ⚡ 💎 🏠 🚀 🌍 ☁️ 🌙 🌐 🪜"),
        ("emoji.tool", "💻 🖥️ 📱 ⌨️ 🖱️ 💾 📀 🔌 🔋 📡 🧲 🔬 🔭 🧪 🧰 🪛 📐 📏 ✂️ 📎"),
        ("emoji.fun", "🎮 🎲 🎯 🎵 🎶 🎸 🎹 🥁 🎬 📺 📻 🎭 🎪 🎨 🎤 🎧 📸 🎥 🎞️ 📹"),
        ("emoji.life", "🏠 🏢 🏦 🏥 🏫 ☕ 🍵 🍔 🍕 🍜 🚗 🚕 ✈️ 🚀 🛒 💳 💰 💵 📦 📮"),
        ("emoji.sign", "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 ⭐ 🌟 ✨ 💫 🔥 ⚡ 💎 🏆 🎯 ✅ ❌ 💯")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: importImage) {
                Label("form.chooseIconImage", systemImage: "photo")
                    .font(.system(size: 11)).foregroundStyle(PanelStyle.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 6)
            }
            .buttonStyle(PanelButtonStyle())
            if let reset {
                Button(action: reset) {
                    Label("form.restoreDefaultIcon", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 11)).foregroundStyle(PanelStyle.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                }
                .buttonStyle(PanelButtonStyle())
            }
            PanelDivider()
            HStack(spacing: 2) {
                ForEach(Self.groups.indices, id: \.self) { index in
                    Button { category = index } label: {
                        Text(Self.groups[index].title)
                            .font(.system(size: 10))
                            .foregroundStyle(category == index ? PanelStyle.primary : PanelStyle.tertiary)
                            .padding(.horizontal, 6).padding(.vertical, 4)
                            .background(category == index ? PanelStyle.pressed : .clear, in: .rect(cornerRadius: 6))
                    }
                    .buttonStyle(PanelButtonStyle(radius: 6))
                }
            }
            .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 4)

            let emojis = Self.groups[category].emojis.split(separator: " ").map(String.init)
            PanelScroll {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 1), count: 7), spacing: 2) {
                    ForEach(emojis, id: \.self) { emoji in
                        Button { choose(emoji) } label: {
                            Text(emoji).font(.system(size: 16)).frame(width: 28, height: 28)
                        }
                        .buttonStyle(PanelButtonStyle(radius: 6))
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: min(160, CGFloat((emojis.count + 6) / 7 * 30)))
            .padding(.horizontal, 8).padding(.bottom, 8)
        }
        .frame(width: 220)
        .modifier(EditorPopupSurface(radius: 12))
    }
}
