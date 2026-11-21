import Foundation
import Testing
@testable import BurnRate

struct PanelInteractionTests {
    @Test func navigationPreservesOriginAndEscapeReturnsToActive() {
        var navigation = PanelNavigation()
        navigation.go(to: .prepaid)
        #expect(!navigation.goingBack)
        navigation.go(to: .topups("openrouter"))
        #expect(navigation.location == .topups("openrouter"))
        navigation.escape()
        #expect(navigation.location == .prepaid)
        #expect(navigation.goingBack)
        navigation.escape()
        #expect(navigation.location == .active)
        navigation.go(to: .settings)
        navigation.escape()
        #expect(navigation.location == .active)
        navigation.go(to: .archived)
        navigation.go(to: .edit("last"))
        navigation.emptied(.archived)
        #expect(navigation.location == .edit("last"))
        navigation.escape()
        #expect(navigation.location == .active)
    }

    @Test func searchSeparatesFavoritesAndWrapsKeyboardSelection() {
        let browse = PresetResults(query: "", favorites: ["ChatGPT", "Claude"])
        #expect(browse.groups.first?.letter == "★")
        #expect(browse.groups.first?.presets.map(\.name) == ["ChatGPT", "Claude"])
        #expect(!browse.groups.dropFirst().flatMap(\.presets).contains { $0.name == "Claude" })
        #expect(browse.groups.last?.letter == "#")
        #expect(browse.customIndex == 0)
        #expect(browse.move(-1, down: true) == 0)
        #expect(browse.move(-1, down: false) == browse.presets.count)
        #expect(browse.move(browse.presets.count, down: true) == 0)
        #expect(browse.preset(at: 0) == nil)
        #expect(browse.preset(at: 1)?.name == "ChatGPT")

        let search = PresetResults(query: " figma ", favorites: [])
        #expect(search.query == "figma")
        #expect(search.groups.isEmpty)
        #expect(search.preset(at: -1)?.name == "Figma")
        #expect(search.preset(at: 0)?.name == "Figma")
        #expect(search.preset(at: search.customIndex) == nil)
        #expect(PresetResults(query: "cluade", favorites: []).preset(at: -1)?.name == "Claude")
    }

    @Test func swipeThresholdAndDragTargetsMatchRowGeometry() {
        #expect(PanelRowGesture.direction(CGSize(width: 4, height: 1), canReorder: true) == nil)
        #expect(PanelRowGesture.direction(CGSize(width: -25, height: 5), canReorder: true) == .swipe)
        #expect(PanelRowGesture.direction(CGSize(width: 2, height: 30), canReorder: true) == .reorder)
        #expect(PanelRowGesture.direction(CGSize(width: 2, height: 30), canReorder: false) == .ignored)
        #expect(PanelRowGesture.swipeOffset(35, open: false) == 0)
        #expect(PanelRowGesture.swipeOffset(-50, open: false) == -37.68)
        #expect(!PanelRowGesture.opens(at: -21))
        #expect(PanelRowGesture.opens(at: -22))
        #expect(PanelRowGesture.target(start: 2, translation: -48, count: 5) == 1)
        #expect(PanelRowGesture.target(start: 2, translation: 200, count: 5) == 4)
    }

    @Test func editorAcceptsTwoDecimalDigitsAndRequiresPositiveRecurringAmount() {
        #expect(PanelAmount.accepts(""))
        #expect(PanelAmount.accepts(".12"))
        #expect(PanelAmount.accepts("1."))
        #expect(!PanelAmount.accepts("1.001"))
        #expect(!PanelAmount.accepts("-1"))
        #expect(!PanelAmount.accepts("1e5"))
        #expect(PanelAmount.positive("0") == nil)
        #expect(PanelAmount.positive("9.99") == 9.99)
    }

    @Test func languageSwitchLocalizesComputedLabels() {
        let chinese = Locale(identifier: "zh-Hans-CN")
        let english = Locale(identifier: "en-US")
        #expect(DisplayFormat.countdown(0, locale: english) == "today")
        #expect(DisplayFormat.countdown(0, locale: chinese) == "今天")
        #expect(DisplayFormat.payment("WeChat Pay ····1234", locale: chinese) == "微信支付 ····1234")
        let currency = "currency." + "CNY"
        #expect(DisplayFormat.localized(String.LocalizationValue(currency), locale: english) == "CNY")
        #expect(DisplayFormat.localized(String.LocalizationValue(currency), locale: chinese) == "人民币")
    }
}
