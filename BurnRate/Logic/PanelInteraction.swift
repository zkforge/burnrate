import Foundation

enum PanelLocation: Hashable {
    case active, archived, prepaid, search, edit(String), topups(String), settings

    var isList: Bool { self == .active || self == .archived || self == .prepaid }
}

struct PanelNavigation {
    var location: PanelLocation = .active
    private(set) var list: PanelLocation = .active
    private(set) var goingBack = false

    init(location: PanelLocation = .active) {
        go(to: location)
    }

    mutating func go(to destination: PanelLocation) {
        goingBack = destination.isList && (!location.isList || destination == .active)
        if destination.isList { list = destination }
        location = destination
    }

    mutating func emptied(_ tab: PanelLocation) {
        guard list == tab else { return }
        if location.isList { go(to: .active) }
        else { list = .active }
    }

    mutating func escape() {
        if location.isList { go(to: .active) }
        else { go(to: list) }
    }
}

enum PanelRowGesture {
    enum Direction { case swipe, reorder, ignored }
    static let reveal: CGFloat = 36

    static func direction(_ translation: CGSize, canReorder: Bool) -> Direction? {
        let x = abs(translation.width)
        let y = abs(translation.height)
        guard max(x, y) >= 6 else { return nil }
        if x > y + 2 { return .swipe }
        if y > x + 2 { return canReorder ? .reorder : .ignored }
        return nil
    }

    static func swipeOffset(_ delta: CGFloat, open: Bool) -> CGFloat {
        let raw = (open ? -reveal : 0) + delta
        return min(0, raw < -reveal ? -reveal + (raw + reveal) * 0.12 : raw)
    }

    static func opens(at offset: CGFloat) -> Bool { offset <= -22 }

    static func target(start: Int, translation: CGFloat, count: Int) -> Int {
        min(count - 1, max(0, start + Int((translation / 44).rounded())))
    }
}

struct PresetResults {
    let query: String
    let groups: [(letter: String, presets: [ServicePreset])]
    let presets: [ServicePreset]
    var searching: Bool { !query.isEmpty }
    var customIndex: Int { searching ? presets.count : 0 }

    init(query: String, favorites: Set<String>) {
        self.query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let results = ServicePreset.search(query, favorites: favorites)
        if self.query.isEmpty {
            let favoritePresets = results.filter { favorites.contains($0.name) }
            let byLetter = Dictionary(grouping: results.filter { !favorites.contains($0.name) }) { preset in
                let first = String(preset.name.prefix(1)).uppercased()
                return first.utf8.count == 1 && ("A"..."Z").contains(first) ? first : "#"
            }
            let letters = byLetter.keys.filter { $0 != "#" }.sorted() + (byLetter["#"] == nil ? [] : ["#"])
            groups = (favoritePresets.isEmpty ? [] : [("★", favoritePresets)]) +
                letters.map { ($0, byLetter[$0]!) }
            presets = groups.flatMap(\.presets)
        } else {
            groups = []
            presets = results
        }
    }

    func move(_ selection: Int, down: Bool) -> Int {
        down ? (selection + 1) % (presets.count + 1) : (selection <= 0 ? presets.count : selection - 1)
    }

    func preset(at selection: Int) -> ServicePreset? {
        if selection < 0 { return presets.first }
        if selection == customIndex { return nil }
        let index = searching ? selection : selection - 1
        return presets.indices.contains(index) ? presets[index] : nil
    }
}

enum PanelAmount {
    static func accepts(_ text: String) -> Bool {
        text.range(of: #"^[0-9]*\.?[0-9]{0,2}$"#, options: .regularExpression) != nil
    }

    static func positive(_ text: String) -> Double? {
        guard let value = Double(text), value.isFinite, value > 0 else { return nil }
        return value
    }
}
