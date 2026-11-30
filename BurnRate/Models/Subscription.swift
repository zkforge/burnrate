import Foundation
import SwiftData

enum BillingCycle: String, CaseIterable, Codable {
    case weekly, monthly, quarterly, biannual, nineMonthly = "nine_monthly", yearly

    var months: Int {
        switch self {
        case .weekly: 0
        case .monthly: 1
        case .quarterly: 3
        case .biannual: 6
        case .nineMonthly: 9
        case .yearly: 12
        }
    }
}

enum BillingType: String, CaseIterable, Codable {
    case recurring, prepaid
}

enum SortOrder: String, CaseIterable {
    case manual, nextBilling = "next_billing", amount

    var label: LocalizedStringResource {
        switch self {
        case .manual: "list.sortManual"
        case .nextBilling: "list.sortByDate"
        case .amount: "list.sortByAmount"
        }
    }
}

enum MenuBarDisplay: String, CaseIterable {
    case monthly, daily
}

@Model
final class Subscription {
    @Attribute(.unique) var id: String
    var name: String
    var iconKey: String?
    var iconImage: Data?
    var categoryOverride: ServiceCategory?
    var sortOrder: Int
    var amount: Double
    var currency: String
    var cycle: BillingCycle
    var billingType: BillingType
    var tier: String?
    var nextBilling: String
    var paymentChannel: String?
    var account: String?
    var notes: String?
    var isPinned: Bool
    var autoRenew: Bool
    var startDate: String
    var totalSpentOverride: Double?
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \Topup.subscription)
    var topups: [Topup] = []

    init(
        id: String = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: ""),
        name: String, sortOrder: Int, amount: Double = 0, currency: String = "USD",
        cycle: BillingCycle = .monthly, billingType: BillingType = .recurring,
        nextBilling: String, startDate: String, createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
        self.amount = amount
        self.currency = currency
        self.cycle = cycle
        self.billingType = billingType
        self.nextBilling = nextBilling
        self.startDate = startDate
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.isPinned = false
        self.autoRenew = true
    }
}

@Model
final class Topup {
    @Attribute(.unique) var id: String
    var amount: Double
    var currency: String
    var note: String?
    var createdAt: Date
    var subscription: Subscription?

    init(
        id: String = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: ""),
        amount: Double, currency: String, note: String? = nil, createdAt: Date = .now
    ) {
        self.id = id
        self.amount = amount
        self.currency = currency
        self.note = note
        self.createdAt = createdAt
    }
}

@Model
final class PresetFavorite {
    @Attribute(.unique) var name: String

    init(name: String) {
        self.name = name
    }
}

@Model
final class ExchangeRateCache {
    #Unique<ExchangeRateCache>([\.from, \.to])
    var from: String
    var to: String
    var rate: Double
    var updatedAt: Date

    init(from: String, to: String, rate: Double, updatedAt: Date) {
        self.from = from
        self.to = to
        self.rate = rate
        self.updatedAt = updatedAt
    }
}
