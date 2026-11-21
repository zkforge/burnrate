import SwiftUI

enum PanelStyle {
    static let width: CGFloat = 288
    static let maxHeight: CGFloat = 516
    static let primary = Color(hex: 0x242426)
    static let secondary = Color(hex: 0x5C5C61)
    static let tertiary = Color(hex: 0x747479)
    static let muted = Color(hex: 0x85858A)
    static let field = Color(hex: 0xF5F5F7)
    static let pressed = Color(hex: 0xE9E9ED)
    static let border = Color.black.opacity(0.10)
    static let divider = Color.black.opacity(0.06)
    static let accent = Color(hex: 0xA56A08)
    static let amber = Color(hex: 0xE8A838)
    static let danger = Color(hex: 0xD92D20)
    static let focus = Color(hex: 0x007AFF).opacity(0.55)
    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.2)

    static func slide(back: Bool) -> AnyTransition {
        .asymmetric(insertion: .offset(x: back ? -14 : 14).combined(with: .opacity), removal: .identity)
    }

    static func locale(_ preference: String) -> Locale {
        Locale(identifier: preference == "zh" || (preference.isEmpty && Locale.preferredLanguages.first?.hasPrefix("zh") == true)
            ? "zh-Hans-CN" : "en-US")
    }
}

extension EnvironmentValues {
    @Entry var renderPanelSnapshot = false
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct PanelButtonStyle: ButtonStyle {
    enum Kind { case quiet, secondary, primary, danger }
    var kind: Kind = .quiet
    var radius: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        Surface(configuration: configuration, kind: kind, radius: radius)
    }

    private struct Surface: View {
        let configuration: Configuration
        let kind: Kind
        let radius: CGFloat
        @State private var hovering = false

        var body: some View {
            let active = hovering || configuration.isPressed
            let fill: Color = switch kind {
            case .quiet: active ? PanelStyle.field : .clear
            case .secondary: active ? PanelStyle.pressed : PanelStyle.field
            case .primary: PanelStyle.amber.opacity(active ? 1 : 0.92)
            case .danger: PanelStyle.danger.opacity(active ? 0.13 : 0.07)
            }
            let stroke: Color = switch kind {
            case .quiet, .primary: .clear
            case .secondary: PanelStyle.border
            case .danger: PanelStyle.danger.opacity(0.16)
            }
            configuration.label
                .background(fill, in: .rect(cornerRadius: radius))
                .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(stroke, lineWidth: 1).allowsHitTesting(false))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.15), value: active)
        }
    }
}

struct PanelGlyph: View {
    let symbol: String
    let size: CGFloat

    private static let original: Set<String> = [
        "chevron.left", "wallet.bifold", "archivebox", "gearshape", "plus", "calendar", "trash", "macwindow.badge.plus"
    ]

    var body: some View {
        if Self.original.contains(symbol) {
            Image(symbol).resizable().renderingMode(.template).scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: symbol).font(.system(size: size, weight: .medium))
        }
    }
}

struct PanelIconButton: View {
    let title: LocalizedStringResource
    let symbol: String
    var count: Int = 0
    var size: CGFloat = 28
    let action: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let titleString = {
            var resource = title
            resource.locale = locale
            return String(localized: resource)
        }()
        let label = count > 0 ? "\(titleString) (\(count))" : titleString
        Button(action: action) {
            PanelGlyph(symbol: symbol, size: size == 28 ? (symbol == "plus" ? 16 : 15) : 12)
                .frame(width: size, height: size)
        }
        .foregroundStyle(PanelStyle.tertiary)
        .buttonStyle(PanelButtonStyle(radius: 10))
        .accessibilityLabel(Text(title))
        .help(label)
    }
}

struct PanelHeader: View {
    let title: LocalizedStringResource
    var backTitle: LocalizedStringResource = "settings.back"
    let back: () -> Void

    var body: some View {
        HStack {
            Text(title).font(.system(size: 14, weight: .semibold))
            Spacer()
            PanelIconButton(title: backTitle, symbol: "chevron.left", action: back)
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }
}

struct PanelDivider: View {
    var strong = false
    var body: some View {
        Rectangle().fill(strong ? PanelStyle.border : PanelStyle.divider)
            .frame(height: 1).padding(.horizontal, 12)
            .accessibilityHidden(true)
    }
}

struct FieldCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(PanelStyle.field)
            .clipShape(.rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PanelStyle.border, lineWidth: 1).allowsHitTesting(false))
    }
}

struct FieldRow<Content: View>: View {
    let label: Text
    var last = false
    var invalid = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                label.font(.system(size: 13)).fixedSize().frame(minHeight: 19.5)
                Spacer(minLength: 0)
                content
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(invalid ? PanelStyle.danger.opacity(0.06) : .clear)
            if !last { PanelDivider() }
        }
    }
}

struct SectionLabel: View {
    let title: LocalizedStringResource

    var body: some View {
        Text(title).textCase(.uppercase).font(.system(size: 11, weight: .medium))
            .tracking(0.55).foregroundStyle(PanelStyle.muted)
            .frame(maxWidth: .infinity, minHeight: 16.5, alignment: .leading)
    }
}

struct PanelScroll<Content: View>: View {
    @Environment(\.renderPanelSnapshot) private var snapshot
    @ViewBuilder var content: Content

    var body: some View {
        if snapshot {
            // ImageRenderer leaves platform scroll views blank. Render their first viewport here.
            GeometryReader { geometry in
                content.fixedSize(horizontal: false, vertical: true)
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                    .clipped()
            }
        } else {
            ScrollView { content }
        }
    }
}

struct PanelInput: View {
    let title: LocalizedStringResource
    @Binding var text: String
    var lines = 1
    var secure = false
    var alignment: TextAlignment = .leading
    @Environment(\.renderPanelSnapshot) private var snapshot

    var body: some View {
        if snapshot {
            let value = secure ? String(repeating: "•", count: text.count) : text
            Group {
                if text.isEmpty { Text(title).foregroundStyle(PanelStyle.tertiary) }
                else { Text(value) }
            }
            .lineLimit(lines, reservesSpace: lines > 1)
            .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
        } else {
            Group {
                if secure {
                    SecureField("", text: $text, prompt: Text(title).foregroundStyle(PanelStyle.tertiary))
                } else {
                    TextField("", text: $text, prompt: Text(title).foregroundStyle(PanelStyle.tertiary),
                              axis: lines > 1 ? .vertical : .horizontal)
                        .lineLimit(lines, reservesSpace: lines > 1)
                }
            }
            .textFieldStyle(.plain)
            .multilineTextAlignment(alignment)
            .accessibilityLabel(Text(title))
        }
    }
}

struct PanelTextField: View {
    let title: LocalizedStringResource
    @Binding var text: String
    var invalid = false
    var fontSize: CGFloat = 13
    @FocusState private var focused: Bool

    var body: some View {
        PanelInput(title: title, text: $text)
            .font(.system(size: fontSize))
            .focused($focused)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(PanelStyle.field, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(invalid ? PanelStyle.danger.opacity(0.5) : focused ? PanelStyle.focus : PanelStyle.border, lineWidth: 1)
                .allowsHitTesting(false))
    }
}

struct PanelSegments<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    var compact = false
    let title: (Value) -> Text
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.self) { value in
                Button {
                    withAnimation(PanelStyle.ease) { selection = value }
                } label: {
                    title(value).font(.system(size: compact ? 12 : 13))
                        .lineLimit(1)
                        .padding(.horizontal, compact ? 6 : 8)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background {
                            if selection == value {
                                RoundedRectangle(cornerRadius: 7).fill(.white)
                                    .shadow(color: .black.opacity(0.14), radius: 1, y: 1)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .foregroundStyle(selection == value ? PanelStyle.primary : PanelStyle.tertiary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }
        .padding(2)
        .background(PanelStyle.pressed, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(PanelStyle.border, lineWidth: 1).allowsHitTesting(false))
    }
}

struct PanelSelect<Value: Hashable>: View {
    let title: LocalizedStringResource
    let values: [Value]
    @Binding var selection: Value
    let label: (Value) -> Text
    @Environment(\.renderPanelSnapshot) private var snapshot

    var body: some View {
        if snapshot { visibleLabel }
        else {
            Menu {
                ForEach(values, id: \.self) { value in
                    Button { selection = value } label: {
                        if value == selection { Label { label(value) } icon: { Image(systemName: "checkmark") } }
                        else { label(value) }
                    }
                }
            } label: { visibleLabel }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(Text(title))
        }
    }

    private var visibleLabel: some View {
        HStack(spacing: 4) {
            label(selection).font(.system(size: 13)).foregroundStyle(PanelStyle.secondary).fixedSize()
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                .foregroundStyle(PanelStyle.muted)
        }
    }
}

struct PanelCurrencySelect: View {
    let title: LocalizedStringResource
    @Binding var currency: String
    @Environment(\.locale) private var locale

    private static let flags = [
        "CNY": "🇨🇳", "USD": "🇺🇸", "EUR": "🇪🇺", "GBP": "🇬🇧", "JPY": "🇯🇵",
        "CAD": "🇨🇦", "AUD": "🇦🇺", "KRW": "🇰🇷", "HKD": "🇭🇰"
    ]

    var body: some View {
        let currencies = DisplayFormat.currencies
        PanelSelect(title: title, values: currencies.contains(currency) ? currencies : [currency] + currencies,
                    selection: $currency) { code in
            if let flag = Self.flags[code] {
                let key = "currency." + code
                let name = DisplayFormat.localized(String.LocalizationValue(key), locale: locale)
                return Text(flag + " " + name)
            } else {
                return Text(code)
            }
        }
    }
}


struct PanelSwitch: View {
    let title: LocalizedStringResource
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(PanelStyle.ease) { isOn.toggle() }
        } label: {
            Capsule().fill(isOn ? PanelStyle.accent : PanelStyle.pressed)
                .frame(width: 34, height: 20)
                .overlay(alignment: .leading) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.14), radius: 1, y: 1)
                        .frame(width: 16, height: 16).padding(.leading, isOn ? 16 : 2)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(isOn ? "form.enabled" : "form.disabled"))
    }
}
