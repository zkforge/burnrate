import Foundation
import Testing
@testable import BurnRate

struct BillingTests {
    @Test(arguments: BillingCycle.allCases)
    func normalization(_ cycle: BillingCycle) {
        let monthly: Double = switch cycle {
        case .weekly: 520.0 / 12
        case .monthly: 10
        case .quarterly: 10.0 / 3
        case .biannual: 10.0 / 6
        case .nineMonthly: 10.0 / 9
        case .yearly: 10.0 / 12
        }
        #expect(abs(Billing.monthly(10, cycle) - monthly) < 0.00001)
        #expect(abs(Billing.yearly(10, cycle) - monthly * 12) < 0.00001)
        #expect(Billing.monthly(0, cycle) == 0)
    }

    @Test func fractionalAndDaily() {
        #expect(Billing.monthly(9.99, .monthly) == 9.99)
        #expect(abs(Billing.monthly(99.99, .yearly) - 8.3325) < 0.00001)
        #expect(Billing.daily(365.25) == 12)
    }

    @Test(arguments: [
        ("2026-03-23", BillingCycle.monthly, 1),
        ("2026-01-23", .monthly, 3),
        ("2026-01-01", .monthly, 3),
        ("2024-03-23", .yearly, 3),
        ("2026-03-09", .weekly, 3),
        ("2026-04-01", .monthly, 0),
        ("2026-01-31", .monthly, 2)
    ])
    func chargeCount(start: String, cycle: BillingCycle, count: Int) {
        let from = Billing.date(start)!
        let today = Billing.date("2026-03-23")!
        #expect(Billing.charges(from: from, cycle: cycle, through: today) == count)
    }

    @Test func strictBoundaryAndBilledTotal() {
        let start = Billing.date("2026-01-31")!
        let february = Billing.date("2026-02-28")!
        let march = Billing.date("2026-03-31")!
        #expect(Billing.charges(from: start, cycle: .monthly, through: start, inclusive: false) == 0)
        #expect(Billing.charges(from: start, cycle: .monthly, through: february, inclusive: false) == 1)
        #expect(Billing.charges(from: start, cycle: .monthly, through: march) == 3)
        #expect(Billing.billedTotal(20, cycle: .monthly, start: start, nextBilling: march) == 40)
    }

    @Test(arguments: [
        ("2026-04-01", BillingCycle.monthly, "2026-04-01", "2026-04-01", 0),
        ("2026-03-23", .monthly, "2026-03-23", "2026-03-23", 0),
        ("2026-03-01", .monthly, "2026-03-01", "2026-04-01", 1),
        ("2026-01-15", .monthly, "2026-01-15", "2026-04-15", 3),
        ("2025-06-15", .yearly, "2025-06-15", "2026-06-15", 1),
        ("2026-03-16", .weekly, "2026-03-16", "2026-03-23", 1),
        ("2020-01-01", .yearly, "2020-01-01", "2027-01-01", 7),
        ("2026-01-31", .monthly, "2026-01-31", "2026-03-31", 2),
        ("2026-02-28", .monthly, "2024-08-31", "2026-03-31", 1),
        ("2026-01-30", .monthly, "2026-01-30", "2026-03-30", 2),
        ("2026-01-23", .monthly, "2026-01-23", "2026-03-23", 2),
        ("2025-06-30", .nineMonthly, "2025-06-30", "2026-03-30", 1)
    ])
    func advance(next: String, cycle: BillingCycle, start: String, expected: String, count: Int) {
        let result = Billing.advance(Billing.date(next)!, cycle: cycle, start: Billing.date(start),
            now: Billing.date("2026-03-23")!)
        #expect(Billing.day(result.date) == expected)
        #expect(result.cycles == count)
    }

    @Test func dateOnlyAndDaylightSaving() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        #expect(Billing.date("2026-02-29", calendar: calendar) == nil)
        #expect(Billing.date("2024-02-29", calendar: calendar) != nil)
        #expect(Billing.date("2026-13-01", calendar: calendar) == nil)
        #expect(Billing.date("2026-01-00", calendar: calendar) == nil)
        let start = Billing.date("2026-03-08", calendar: calendar)!
        let end = Billing.date("2026-03-09", calendar: calendar)!
        #expect(end.timeIntervalSince(start) == 23 * 3600)
        #expect(Billing.daysUntil(end, now: start, calendar: calendar) == 1)
        #expect(Billing.day(end, calendar: calendar) == "2026-03-09")
        #expect(Billing.dayProgress(at: start.addingTimeInterval(12 * 3600), calendar: calendar) == 0.5)
    }

    @Test func cumulativeAmountAdvancesOnceAndArchivedDoesNotAdvance() {
        let sub = Subscription(name: "Test", sortOrder: 1, amount: 20,
            nextBilling: "2026-01-23", startDate: "2025-12-23")
        #expect(sub.totalSpent == 20)
        sub.totalSpentOverride = 75
        #expect(sub.totalSpent == 75)
        let today = Billing.date("2026-03-23")!
        #expect(sub.advanceBilling(on: today))
        #expect(sub.nextBilling == "2026-03-23")
        #expect(sub.totalSpent == 115)
        #expect(!sub.advanceBilling(on: today))
        sub.autoRenew = false
        let tomorrow = Billing.date("2026-03-24")!
        #expect(!sub.isExpired(on: today))
        #expect(sub.isExpired(on: tomorrow))
        #expect(!sub.advanceBilling(on: tomorrow))
        #expect(sub.totalSpent == 115)
    }
}
