import Foundation
import Testing
@testable import BurnRate

struct DisplayTests {
    @Test(arguments: [(10.0, "$10"), (10.99, "$10.99"), (1234, "$1,234"), (0.01, "$0.01"), (0, "$0")])
    func formatting(amount: Double, expected: String) {
        #expect(DisplayFormat.money(amount, "USD", locale: Locale(identifier: "en_US")) == expected)
    }

    @Test func currenciesAndRoundMenuAmounts() {
        let en = Locale(identifier: "en_US")
        let zh = Locale(identifier: "zh_CN")
        #expect(DisplayFormat.money(25.5, "EUR", locale: en) == "€25.50")
        #expect(DisplayFormat.money(10, "CNY", locale: zh) == "¥10")
        #expect(DisplayFormat.money(10, "USD", locale: zh) == "$10")
        #expect(DisplayFormat.money(10, "TWD", locale: zh) == "$10")
        #expect(DisplayFormat.menuMoney(41.58, "USD", locale: en) == "$42")
        #expect(DisplayFormat.menuMoney(0.66, "USD", locale: en) == "$0.66")
    }

    @Test func countdownThresholds() {
        #expect(DisplayFormat.countdown(-1) == String(localized: "time.overdue"))
        #expect(DisplayFormat.countdown(0) == String(localized: "time.today"))
        #expect(DisplayFormat.countdown(1) == String(localized: "time.tomorrow"))
        #expect(DisplayFormat.countdown(13) == String(localized: "time.days \(13)"))
        #expect(DisplayFormat.countdown(14) == String(localized: "time.weeks \(2)"))
        #expect(DisplayFormat.countdown(59) == String(localized: "time.weeks \(8)"))
        #expect(DisplayFormat.countdown(60) == String(localized: "time.months \(2)"))
    }

    @Test func summaryAndReminders() {
        let active = Subscription(name: "Claude", sortOrder: 1, amount: 19.9,
            nextBilling: "2026-03-26", startDate: "2026-01-26")
        let archived = Subscription(name: "Old", sortOrder: 2, amount: 10,
            nextBilling: "2026-03-20", startDate: "2026-02-20")
        archived.autoRenew = false
        let prepaid = Subscription(name: "OpenRouter", sortOrder: 3, billingType: .prepaid,
            nextBilling: "2026-03-23", startDate: "2026-03-23")
        prepaid.topups = [Topup(amount: 50, currency: "USD")]
        let today = Billing.date("2026-03-23")!
        let locale = Locale(identifier: "en_US")
        let rates = ["USD": 0.125]
        let summary = Overview(subscriptions: [active, archived, prepaid], today: today, currency: "CNY", rates: rates)
        #expect(summary.active.map(\.name) == ["Claude"])
        #expect(summary.archived.map(\.name) == ["Old"])
        #expect(summary.prepaid.map(\.name) == ["OpenRouter"])
        #expect(summary.monthly == 159.2)
        #expect(summary.spent == 398.4)
        #expect(summary.topups == 400)
        #expect(summary.categories.first?.category == .ai)
        #expect(summary.categories.first?.amount == 159)
        #expect(summary.menuTitle(display: .monthly, currency: "CNY", today: today, locale: locale) ==
            "Claude \(DisplayFormat.countdown(3))")
        let tomorrow = Billing.date("2026-03-25")!
        active.name = "A Very Long Service Name"
        let later = Overview(subscriptions: [active], today: tomorrow, currency: "USD", rates: ["USD": 1])
        #expect(later.menuTitle(display: .daily, currency: "USD", today: tomorrow, locale: locale) ==
            "\(DisplayFormat.countdown(1)) $20")

        active.autoRenew = false
        #expect(later.menuTitle(display: .monthly, currency: "USD", today: tomorrow, locale: locale) ==
            "$20" + String(localized: "time.perMonth"))
        #expect(later.menuTitle(display: .daily, currency: "USD", today: tomorrow, locale: locale) ==
            "$0.65" + String(localized: "time.perDay"))
    }

    @Test func conversions() {
        let rates = ["USD": 1.0, "EUR": 0.8, "CNY": 7.2, "JPY": 150]
        #expect(Currency.convert(20, from: "USD", rates: rates) == 20)
        #expect(Currency.convert(12, from: "EUR", rates: rates) == 15)
        #expect(Currency.convert(72, from: "CNY", rates: rates) == 10)
        #expect(Currency.convert(1500, from: "JPY", rates: rates) == 10)
        #expect(Currency.convert(5, from: "GBP", rates: rates) == 5)
        #expect(Currency.convert(0, from: "JPY", rates: rates) == 0)
        #expect(Currency.convert(0.1, from: "EUR", rates: rates) == 0.125)
        #expect(Currency.convert(1, from: "EUR", rates: ["EUR": 0]) == 1)
        #expect(Currency.fallbackRates(base: "USD")["CNY"] == 7.24)
        #expect(Currency.fallbackRates(base: "CNY")["EUR"] == 0.92 / 7.24)
    }

    @Test func exchangeRatePayloads() throws {
        let valid = Data(#"{"result":"success","rates":{"EUR":0.9,"USD":1}}"#.utf8)
        #expect(try Currency.decodeRates(valid) == ["USD": 1, "EUR": 0.9])
        #expect(throws: URLError.self) {
            try Currency.decodeRates(Data(#"{"result":"error"}"#.utf8))
        }
        #expect(throws: URLError.self) {
            try Currency.decodeRates(Data(#"{"result":"success","rates":{}}"#.utf8))
        }
    }

    @Test func presetsAndSearch() {
        let presets = ServicePreset.all
        #expect(presets.count == 89)
        #expect(Set(presets.map(\.name)).count == presets.count)
        #expect(Set(presets.map(\.iconKey)).count == presets.count)
        #expect(presets.allSatisfy {
            !$0.name.isEmpty && !$0.iconKey.isEmpty && $0.amount > 0 && DisplayFormat.currencies.contains($0.currency)
        })
        #expect(ServicePreset.matching(name: "ChatGPT", iconKey: nil)?.tiers.map(\.amount) == [8, 20, 100, 200])
        #expect(ServicePreset.matching(name: "", iconKey: "Overleaf")?.tiers.map(\.name) == ["Standard", "Pro", "Student"])
        #expect(ServicePreset.matching(name: "", iconKey: "OpenRouter")?.billingType == .prepaid)
        #expect(ServicePreset.matching(name: "", iconKey: "Emby")?.tiers.last?.cycle == .yearly)
        for name in ["DeepSeek API", "Mistral Vibe", "Devin (Windsurf)", "ElevenLabs", "Suno", "v0"] {
            #expect(ServicePreset.search(name, favorites: []).first?.category == .ai)
        }
        #expect(ServicePreset.matching(name: "DeepSeek API", iconKey: nil)?.billingType == .prepaid)
        #expect(ServicePreset.search("git", favorites: ["GitHub Copilot"]).first?.name == "GitHub Copilot")
        #expect(ServicePreset.search("ntflx", favorites: []).contains { $0.name == "Netflix" })
        #expect(ServicePreset.search("娱乐", favorites: []).isEmpty ==
            !String(localized: "category.entertainment").contains("娱乐"))
        #expect(ServicePreset.search("腾讯", favorites: []).contains { $0.name == "腾讯会议" })
    }
}
