import AppKit
import SwiftUI

@main
struct BurnRateApp: App {
    @AppStorage("display_currency") private var currency = "CNY"
    @AppStorage("panel_language") private var language = "en"
    @AppStorage("tray_display") private var display = MenuBarDisplay.monthly
    @State private var startup = Result { try AppStore.open() }

    var body: some Scene {
        MenuBarExtra(menuTitle) {
            switch startup {
            case .success(let store):
                PanelView(store: store)
                    .environment(\.locale, PanelStyle.locale(language))
                    .preferredColorScheme(.light)
            case .failure(let error):
                VStack(alignment: .leading, spacing: 12) {
                    Label("app.unavailable", systemImage: "exclamationmark.triangle")
                    Text(error.localizedDescription).font(.caption)
                    Button("app.quit") { NSApp.terminate(nil) }
                }
                .padding()
                .frame(width: PanelStyle.width)
            }
        }
        .menuBarExtraStyle(.window)

    }

    private var menuTitle: String {
        guard case .success(let store) = startup else { return "BurnRate" }
        let overview = Overview(subscriptions: store.subscriptions, today: store.today,
            currency: currency, rates: store.exchangeRates(for: currency))
        let locale = PanelStyle.locale(language)
        return overview.menuTitle(display: display, currency: currency, today: store.today, locale: locale, language: locale)
    }
}
