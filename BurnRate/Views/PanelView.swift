import SwiftUI

struct PanelView: View {
    let store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("display_currency") private var currency = "CNY"
    @State private var navigation: PanelNavigation
    @State private var burn = false
    @State private var titleHover = false
    // Panel height switches without animation so the menu bar window resizes once, not every frame.
    @State private var tall: Bool

    init(store: AppStore, location: PanelLocation = .active) {
        self.store = store
        _navigation = State(initialValue: PanelNavigation(location: location))
        _tall = State(initialValue: !location.isList)
    }

    var body: some View {
        let location = navigation.location
        let archivedCount = store.subscriptions.count { $0.isExpired(on: store.today) }
        let prepaidCount = store.subscriptions.count { $0.billingType == .prepaid }
        Group {
            switch location {
            case .active, .archived, .prepaid:
                dashboard(location)
            case .search:
                SubscriptionEditor(store: store, onBack: returnToList)
            case .edit(let id):
                SubscriptionEditor(store: store, subscriptionID: id, onBack: returnToList)
            case .topups(let id):
                SubscriptionEditor(store: store, subscriptionID: id, startsAtTopups: true, onBack: returnToList)
            case .settings:
                SettingsView(store: store, onBack: returnToList)
            }
        }
        .id(location)
        .transition(PanelStyle.slide(back: navigation.goingBack))
        .padding(1)
        .frame(width: PanelStyle.width, height: tall ? PanelStyle.maxHeight : nil)
        .frame(minHeight: 80, maxHeight: PanelStyle.maxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(PanelStyle.primary)
        .font(.system(size: 13))
        .background(.white)
        .clipShape(.rect(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(PanelStyle.border).allowsHitTesting(false))
        .environment(\.colorScheme, .light)
        .onChange(of: archivedCount) { previous, count in
            if previous > 0 && count == 0 {
                withAnimation(reduceMotion ? nil : PanelStyle.ease) { navigation.emptied(.archived) }
            }
        }
        .onChange(of: prepaidCount) { previous, count in
            if previous > 0 && count == 0 {
                withAnimation(reduceMotion ? nil : PanelStyle.ease) { navigation.emptied(.prepaid) }
            }
        }
        .onExitCommand(perform: escape)
        .background {
            VStack(spacing: 0) {
                Button("form.add") { navigate(.search) }.keyboardShortcut("n")
                Button("settings.title") { navigate(.settings) }.keyboardShortcut(",")
                Button("settings.back", action: escape).keyboardShortcut(.cancelAction)
            }
            .buttonStyle(.plain)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }

    private func dashboard(_ location: PanelLocation) -> some View {
        let rates = store.exchangeRates(for: currency)
        let overview = Overview(subscriptions: store.subscriptions, today: store.today, currency: currency, rates: rates)
        let active = location == .active
        let canShowBurn = active && !overview.active.isEmpty
        let title: LocalizedStringResource = active ? "BurnRate" : location == .archived ? "list.tabArchived" : "list.tabPrepaid"
        let items = active ? overview.active : location == .archived ? overview.archived : overview.prepaid

        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button {
                    withAnimation(reduceMotion ? nil : PanelStyle.ease) { burn.toggle() }
                } label: {
                    Text(title).font(.system(size: 14, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(canShowBurn && (burn || titleHover) ? PanelStyle.accent.opacity(burn ? 1 : 0.7) : PanelStyle.primary)
                }
                .buttonStyle(.plain)
                .disabled(!canShowBurn)
                .onHover { titleHover = $0 }
                Spacer()
                if active {
                    PanelIconButton(title: "list.tabPrepaid", symbol: "wallet.bifold", count: overview.prepaid.count) { navigate(.prepaid) }
                    PanelIconButton(title: "list.tabArchived", symbol: "archivebox", count: overview.archived.count) { navigate(.archived) }
                    PanelIconButton(title: "settings.title", symbol: "gearshape") { navigate(.settings) }
                    PanelIconButton(title: "form.add", symbol: "plus") { navigate(.search) }
                } else {
                    PanelIconButton(title: "settings.back", symbol: "chevron.left") { navigate(.active) }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            if active && !items.isEmpty {
                OverviewView(overview: overview, currency: currency, burn: burn, ratesLoading: store.ratesLoading)
                PanelDivider(strong: true)
            }

            SubscriptionRows(store: store, items: items, location: location, currency: currency, rates: rates,
                dueSoon: overview.upcoming.count,
                onEdit: { navigate(.edit($0.id)) },
                onTopups: { navigate(.topups($0.id)) })

            if location == .prepaid && !items.isEmpty {
                PanelDivider(strong: true)
                HStack {
                    Text("list.prepaidTotal").foregroundStyle(PanelStyle.tertiary)
                    Spacer()
                    PanelMoney(amount: overview.topups, currency: currency).fontWeight(.medium)
                }
                .font(.system(size: 11))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }

    }

    private func navigate(_ location: PanelLocation) {
        withAnimation(reduceMotion ? nil : PanelStyle.ease) { navigation.go(to: location) }
        tall = !navigation.location.isList
    }

    private func returnToList() { navigate(navigation.list) }

    private func escape() {
        withAnimation(reduceMotion ? nil : PanelStyle.ease) { navigation.escape() }
        tall = !navigation.location.isList
    }
}
