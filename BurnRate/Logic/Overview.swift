import Foundation

struct Overview {
    let active: [Subscription]
    let archived: [Subscription]
    let prepaid: [Subscription]
    let upcoming: [Subscription]
    let monthly: Double
    let spent: Double
    let topups: Double
    let categories: [(category: ServiceCategory, amount: Double)]

    var daily: Double { Billing.daily(monthly) }

    init(subscriptions: [Subscription], today: Date, currency: String, rates: [String: Double]) {
        func convert(_ amount: Double, from: String) -> Double {
            from == currency ? amount : Currency.convert(amount, from: from, rates: rates)
        }

        let recurring = subscriptions.filter { $0.billingType == .recurring }
        active = recurring.filter { !$0.isExpired(on: today) }
        archived = recurring.filter { $0.isExpired(on: today) }
        prepaid = subscriptions.filter { $0.billingType == .prepaid }
        upcoming = active.filter { (0...7).contains(Billing.daysUntil($0.nextBillingDate, now: today)) }
            .sorted { $0.nextBilling < $1.nextBilling }
        var byCategory: [ServiceCategory: Double] = [:]
        var total = 0.0
        for item in active {
            let amount = convert(Billing.monthly(item.amount, item.cycle), from: item.currency)
            let category = item.categoryOverride ?? ServicePreset.matching(name: item.name, iconKey: item.iconKey)?.category ?? .other
            byCategory[category, default: 0] += amount
            total += amount
        }
        monthly = total
        categories = ServiceCategory.allCases.compactMap { category in
            let amount = byCategory[category, default: 0].rounded()
            return amount > 0 ? (category, amount) : nil
        }.sorted { $0.amount > $1.amount }
        spent = recurring.reduce(0) { $0 + convert($1.totalSpent, from: $1.currency) }
        topups = prepaid.reduce(0) { $0 + convert($1.topups.reduce(0) { $0 + $1.amount }, from: $1.currency) }
    }

    func menuTitle(display: MenuBarDisplay, currency: String, today: Date, locale: Locale = .current, language: Locale? = nil) -> String {
        if let next = upcoming.first(where: { $0.autoRenew && Billing.daysUntil($0.nextBillingDate, now: today) <= 3 }) {
            let when = DisplayFormat.countdown(Billing.daysUntil(next.nextBillingDate, now: today), locale: language)
            return next.name.utf16.count <= 8 ? "\(next.name) \(when)" :
                "\(when) \(DisplayFormat.menuMoney(next.amount, next.currency, locale: locale))"
        }
        let amount = DisplayFormat.menuMoney(display == .daily ? daily : monthly, currency, locale: locale)
        return amount + (display == .daily ? DisplayFormat.localized("time.perDay", locale: language) : DisplayFormat.localized("time.perMonth", locale: language))
    }
}

extension BillingCycle {
    var label: LocalizedStringResource {
        switch self {
        case .weekly: "cycle.weekly"
        case .monthly: "cycle.monthly"
        case .quarterly: "cycle.quarterly"
        case .biannual: "cycle.biannual"
        case .nineMonthly: "cycle.nine_monthly"
        case .yearly: "cycle.yearly"
        }
    }
}
