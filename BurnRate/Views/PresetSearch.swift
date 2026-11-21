import SwiftUI

struct PresetSearch: View {
    let favorites: Set<String>
    let select: (ServicePreset?, String) -> Void
    let cancel: () -> Void
    let toggleFavorite: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var selection = -1
    @State private var activeLetter = ""
    @State private var draggedLetter: String?

    var body: some View {
        let results = PresetResults(query: query, favorites: favorites)

        VStack(spacing: 0) {
            PanelInput(title: "form.searchPlaceholder", text: $query)
                .focused($focused)
                .onKeyPress(keys: [.downArrow, .upArrow]) { key in
                    selection = results.move(selection, down: key.key == .downArrow)
                    return .handled
                }
                .onKeyPress(.escape) {
                    cancel()
                    return .handled
                }
                .onSubmit {
                    if selection == results.customIndex {
                        select(nil, results.query)
                    } else if let preset = results.preset(at: selection) {
                        select(preset, "")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(PanelStyle.field, in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(focused ? PanelStyle.focus : PanelStyle.border)
                    .allowsHitTesting(false))
                .padding(.horizontal, 12)
                .padding(.bottom, 6)

            GeometryReader { geometry in
                ScrollViewReader { reader in
                    HStack(spacing: 0) {
                        if !results.groups.isEmpty {
                            letterIndex(results.groups.map(\.letter), height: geometry.size.height, reader: reader)
                        }
                        PanelScroll {
                            LazyVStack(spacing: 0) {
                                Color.clear.frame(height: 0).id("preset-top")
                                if results.searching {
                                    ForEach(Array(results.presets.enumerated()), id: \.element.id) { index, preset in
                                        presetRow(preset, index: index)
                                    }
                                    customRow(results).padding(.top, 4)
                                } else {
                                    customRow(results).padding(.bottom, 4)
                                    ForEach(results.groups, id: \.letter) { group in
                                        Text(group.letter).font(.system(size: 11, weight: .semibold))
                                            .tracking(0.55).foregroundStyle(PanelStyle.muted)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.horizontal, 10)
                                            .frame(height: 18)
                                            .background {
                                                GeometryReader { header in
                                                    Color.clear.preference(key: SectionOffsets.self,
                                                        value: [group.letter: header.frame(in: .named("presetList")).minY])
                                                }
                                            }
                                            .id(group.letter)
                                        ForEach(group.presets) { preset in
                                            presetRow(preset, index: (results.presets.firstIndex { $0.id == preset.id } ?? 0) + 1)
                                        }
                                    }
                                    // Lets the last letter scroll to the top like the others.
                                    Color.clear.frame(height: max(0, geometry.size.height - 18 - 44 * CGFloat(results.groups.last?.presets.count ?? 0)))
                                }
                            }
                            .padding(.horizontal, 2)
                        }
                        .coordinateSpace(.named("presetList"))
                        .scrollIndicators(.hidden)
                        .accessibilityLabel(Text("form.serviceList"))
                        .onPreferenceChange(SectionOffsets.self) { offsets in
                            // Lazy rows drop headers that scrolled far away, so fall back to the
                            // group just before the first header still on screen.
                            let letters = results.groups.map(\.letter)
                            if let letter = letters.last(where: { (offsets[$0] ?? .infinity) <= 1 }) {
                                activeLetter = letter
                            } else if let next = letters.firstIndex(where: { offsets[$0] != nil }) {
                                activeLetter = letters[max(0, next - 1)]
                            }
                        }
                        .onChange(of: selection) { _, index in
                            if index >= 0 { reader.scrollTo(results.preset(at: index)?.id ?? "custom-service") }
                        }
                        .onChange(of: query) {
                            selection = -1
                            reader.scrollTo("preset-top", anchor: .top)
                        }
                        .onChange(of: favorites) { selection = -1 }
                    }
                }
            }
        }
        .onAppear { focused = true }
    }

    private func letterIndex(_ letters: [String], height: CGFloat, reader: ScrollViewProxy) -> some View {
        let lineHeight = max(0, height - 4) / CGFloat(letters.count)
        return VStack(spacing: 0) {
            ForEach(letters, id: \.self) { letter in
                Button {
                    withAnimation(reduceMotion ? nil : PanelStyle.ease) { reader.scrollTo(letter, anchor: .top) }
                } label: {
                    Text(letter).font(.system(size: 10))
                        .foregroundStyle(activeLetter == letter ? PanelStyle.primary : PanelStyle.muted)
                        .frame(width: 20, height: lineHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(activeLetter == letter ? .isSelected : [])
            }
        }
        .background(alignment: .top) {
            RoundedRectangle(cornerRadius: 5).fill(PanelStyle.pressed)
                .frame(width: 20, height: lineHeight)
                .offset(y: lineHeight * CGFloat(letters.firstIndex(of: activeLetter) ?? 0))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: activeLetter)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2).onChanged { value in
            guard lineHeight > 0 else { return }
            let index = max(0, min(letters.count - 1, Int(value.location.y / lineHeight)))
            let letter = letters[index]
            if draggedLetter != letter {
                draggedLetter = letter
                withAnimation(reduceMotion ? nil : PanelStyle.ease) { reader.scrollTo(letter, anchor: .top) }
            }
        }.onEnded { _ in draggedLetter = nil })
        .padding(.vertical, 2)
        .padding(.leading, 2)
        .accessibilityLabel(Text("form.serviceIndex"))
    }

    private func customRow(_ results: PresetResults) -> some View {
        Button { select(nil, results.query) } label: {
            HStack(spacing: 10) {
                Text("+").font(.system(size: 11)).frame(width: 20, height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(PanelStyle.border))
                if results.searching {
                    Text("form.customNamed \(results.query)").lineLimit(1)
                } else {
                    Text("form.customService")
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(PanelStyle.secondary)
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(selection == results.customIndex ? PanelStyle.pressed : .clear, in: .rect(cornerRadius: 12))
        }
        .buttonStyle(PanelButtonStyle(radius: 12))
        .id("custom-service")
    }

    private func presetRow(_ preset: ServicePreset, index: Int) -> some View {
        PresetResultRow(preset: preset, favorite: favorites.contains(preset.name), selected: index == selection,
            select: { select(preset, "") }, toggleFavorite: { toggleFavorite(preset.name) })
            .id(preset.id)
    }
}

private struct SectionOffsets: PreferenceKey {
    static let defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct PresetResultRow: View {
    let preset: ServicePreset
    let favorite: Bool
    let selected: Bool
    let select: () -> Void
    let toggleFavorite: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: select) {
                HStack(spacing: 10) {
                    ServiceIcon(key: preset.iconKey, name: preset.name)
                    Text(preset.name).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            ZStack(alignment: .trailing) {
                Button(action: select) {
                    PanelMoney(amount: preset.amount, currency: preset.currency)
                        .font(.system(size: 11)).foregroundStyle(PanelStyle.tertiary)
                        .frame(width: 44, height: 30, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(hovering || favorite ? 0 : 1)
                .allowsHitTesting(!hovering && !favorite)
                .accessibilityHidden(true)
                Button(action: toggleFavorite) {
                    Image(systemName: favorite ? "star.fill" : "star")
                        .font(.system(size: 12))
                        .foregroundStyle(favorite ? PanelStyle.accent : PanelStyle.tertiary)
                        .frame(width: 29, height: 30, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(hovering || favorite ? 1 : 0)
                .accessibilityLabel(Text(favorite ? "form.favoriteRemove" : "form.favoriteAdd"))
            }
        }
        .padding(.horizontal, 10)
        .background(selected ? PanelStyle.pressed : hovering ? PanelStyle.field : .clear, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(selected || hovering ? PanelStyle.divider : .clear).allowsHitTesting(false))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}
