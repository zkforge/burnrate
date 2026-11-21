#if DEBUG
import SwiftData
import SwiftUI

struct PanelPreview: View {
    let location: PanelLocation

    var body: some View {
        let store = Self.sampleStore()
        PanelView(store: store, location: location)
            .environment(\.locale, PanelStyle.locale("en"))
            .environment(\.renderPanelSnapshot, true)
            .defaultAppStorage(UserDefaults(suiteName: "com.burnrate.desktop.preview")!)
    }

    private static func sampleStore() -> AppStore {
        do {
            let container = try ModelContainer(for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
                                               configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            let store = try AppStore(container: container, migrateOnLaunch: false)
            let calendar = Billing.calendar
            let today = calendar.date(byAdding: .hour, value: 12, to: store.today)!
            let start = calendar.date(byAdding: .month, value: -4, to: today)!
            let fixtures: [(id: String, icon: String, label: String, amount: Double, currency: String, due: Int, tier: String?, payment: String?)] = [
                ("chatgpt", "OpenAI", "ChatGPT", 20, "USD", 2, "Plus", "Visa ····0428"),
                ("notion", "Notion", "Notion", 12, "USD", 6, nil, "Alipay"),
                ("figma", "Figma", "Figma", 16, "USD", 12, "Pro", "Mastercard ····1290"),
                ("spotify", "Spotify", "Spotify", 11.99, "USD", 19, nil, nil),
                ("openrouter", "OpenRouter", "OpenRouter", 0, "USD", 0, nil, nil)
            ]
            for (index, fixture) in fixtures.enumerated() {
                let prepaid = fixture.id == "openrouter"
                let next = calendar.date(byAdding: .day, value: fixture.due, to: today)!
                let item = Subscription(id: fixture.id, name: fixture.label, sortOrder: index + 1, amount: fixture.amount,
                    currency: fixture.currency, billingType: prepaid ? .prepaid : .recurring,
                    nextBilling: Billing.day(next), startDate: Billing.day(start))
                item.tier = fixture.tier
                item.iconKey = fixture.icon
                item.paymentChannel = fixture.payment
                if fixture.id == "chatgpt" {
                    item.isPinned = true
                    item.account = "sample@example.invalid"
                }
                try store.saveSubscription(item, editing: false, previousPassword: nil, password: nil, initialTopup: prepaid ? 25 : 0)
                if prepaid { try store.addTopup(amount: 10, currency: item.currency, to: item) }
            }
            try store.toggleFavorite("ChatGPT")
            try store.toggleFavorite("Claude")
            return store
        } catch {
            preconditionFailure("Could not create panel preview data: \(error)")
        }
    }
}

#Preview("List") { PanelPreview(location: .active) }
#Preview("Add and search") { PanelPreview(location: .search) }
#Preview("Edit") { PanelPreview(location: .edit("chatgpt")) }
#Preview("Settings") { PanelPreview(location: .settings) }
#Preview("Top-up history") { PanelPreview(location: .topups("openrouter")) }
#endif
