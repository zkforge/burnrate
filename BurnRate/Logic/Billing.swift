import Foundation

enum Billing {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    static func date(_ text: String, calendar: Calendar = Billing.calendar) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard text.utf8.count == 10, parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              calendar.component(.month, from: date) == month else { return nil }
        return date
    }

    static func day(_ date: Date, calendar: Calendar = Billing.calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func daysUntil(_ target: Date, now: Date = .now, calendar: Calendar = Billing.calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: target)).day!
    }

    static func monthly(_ amount: Double, _ cycle: BillingCycle) -> Double {
        cycle == .weekly ? amount * 52 / 12 : amount / Double(cycle.months)
    }

    static func yearly(_ amount: Double, _ cycle: BillingCycle) -> Double {
        monthly(amount, cycle) * 12
    }

    static func daily(_ monthly: Double) -> Double {
        monthly * 12 / 365.25
    }

    static func nextDate(
        after date: Date, cycle: BillingCycle, anchor: Date, calendar: Calendar = Billing.calendar
    ) -> Date {
        if cycle == .weekly {
            return calendar.date(byAdding: .day, value: 7, to: date)!
        }
        let month = calendar.dateInterval(of: .month, for: date)!.start
        let targetMonth = calendar.date(byAdding: .month, value: cycle.months, to: month)!
        let anchorDay = calendar.component(.day, from: anchor)
        let days = calendar.range(of: .day, in: .month, for: targetMonth)!.count
        return calendar.date(byAdding: .day, value: min(anchorDay, days) - 1, to: targetMonth)!
    }

    static func charges(
        from start: Date, cycle: BillingCycle, through boundary: Date, inclusive: Bool = true,
        calendar: Calendar = Billing.calendar
    ) -> Int {
        var date = calendar.startOfDay(for: start)
        let end = calendar.startOfDay(for: boundary)
        var count = 0
        while date < end || (inclusive && date == end) {
            count += 1
            date = nextDate(after: date, cycle: cycle, anchor: start, calendar: calendar)
        }
        return count
    }

    static func billedTotal(_ amount: Double, cycle: BillingCycle, start: Date, nextBilling: Date) -> Double {
        amount * Double(charges(from: start, cycle: cycle, through: nextBilling, inclusive: false))
    }

    static func advance(
        _ nextBilling: Date, cycle: BillingCycle, start: Date?, now: Date = .now,
        calendar: Calendar = Billing.calendar
    ) -> (date: Date, cycles: Int) {
        let today = calendar.startOfDay(for: now)
        var next = calendar.startOfDay(for: nextBilling)
        var cycles = 0
        while next < today {
            next = nextDate(after: next, cycle: cycle, anchor: start ?? nextBilling, calendar: calendar)
            cycles += 1
        }
        return (next, cycles)
    }

    static func dayProgress(at date: Date, calendar: Calendar = Billing.calendar) -> Double {
        min(1, date.timeIntervalSince(calendar.startOfDay(for: date)) / 86_400)
    }
}

extension Subscription {
    var nextBillingDate: Date { Billing.date(nextBilling)! }
    var startBillingDate: Date { Billing.date(startDate)! }

    func isExpired(on day: Date) -> Bool {
        billingType == .recurring && !autoRenew && Billing.daysUntil(nextBillingDate, now: day) < 0
    }

    var totalSpent: Double {
        totalSpentOverride ?? Billing.billedTotal(
            amount, cycle: cycle, start: startBillingDate, nextBilling: nextBillingDate
        )
    }

    @discardableResult
    func advanceBilling(on day: Date) -> Bool {
        guard billingType == .recurring, autoRenew else { return false }
        let result = Billing.advance(nextBillingDate, cycle: cycle, start: startBillingDate, now: day)
        guard result.cycles > 0 else { return false }
        nextBilling = Billing.day(result.date)
        if let totalSpentOverride {
            self.totalSpentOverride = totalSpentOverride + Double(result.cycles) * amount
        }
        updatedAt = .now
        return true
    }
}
