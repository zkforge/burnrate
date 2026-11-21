import Foundation
import Observation
import OSLog
import SwiftData

@MainActor @Observable
final class AppStore {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "com.burnrate.desktop", category: "store")
    private(set) var subscriptions: [Subscription] = []
    private(set) var favorites: Set<String> = []
    @ObservationIgnored private var rateTask: Task<Void, Never>?
    private(set) var ratesLoading = false
    private var ratesBase: String?
    private var rates: [String: Double] = [:]
    private(set) var today = Calendar.current.startOfDay(for: .now)
    private(set) var previousVersionImported: Bool

    init(container: ModelContainer, defaults: UserDefaults = .standard, migrateOnLaunch: Bool = true) throws {
        self.container = container
        container.mainContext.autosaveEnabled = false
        self.defaults = defaults
        previousVersionImported = defaults.bool(forKey: "legacy_import_complete")
        today = Billing.calendar.startOfDay(for: .now)
        try reload()
        if migrateOnLaunch, subscriptions.isEmpty, !previousVersionImported,
           let legacy = try? LegacyDatabase.read(LegacyDatabase.defaultURL) {
            do {
                try importLegacy(legacy)
            } catch {
                logger.error("Automatic migration could not be saved: \(error.localizedDescription, privacy: .public)")
            }
        }
        try advanceBilling()
    }

    static func open() throws -> AppStore {
        let testing = ProcessInfo.processInfo.environment["BURNRATE_TESTING"] == "1"
        let configuration: ModelConfiguration
        if testing {
            configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        } else {
            let directory = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
            )
            configuration = ModelConfiguration(url: directory.appending(path: "BurnRate.store"))
        }
        let container = try ModelContainer(
            for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
            configurations: configuration
        )
        let store = try AppStore(container: container, migrateOnLaunch: !testing)
        if testing { return store }
        store.displayCurrencyChanged(UserDefaults.standard.string(forKey: "display_currency") ?? "CNY")
        Task { [weak store] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                guard let store else { return }
                store.refreshDay()
            }
        }
        return store
    }

    private func reload() throws {
        subscriptions = try context.fetch(FetchDescriptor<Subscription>(
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt), SortDescriptor(\.id)]
        ))
        favorites = Set(try context.fetch(FetchDescriptor<PresetFavorite>()).map(\.name))
    }

    func refreshDay(_ date: Date = .now) {
        let day = Billing.calendar.startOfDay(for: date)
        guard today != day else { return }
        today = day
        do {
            try advanceBilling()
        } catch {
            logger.error("Could not advance billing dates: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func advanceBilling() throws {
        for subscription in subscriptions { subscription.advanceBilling(on: today) }
        if context.hasChanges { try save() }
    }

    func displayCurrencyChanged(_ base: String) {
        rateTask?.cancel()
        ratesLoading = true
        let cached = (try? cachedRates(base: base)) ?? []
        let fallback = Currency.fallbackRates(base: base)
        let cachedValues = Dictionary(uniqueKeysWithValues: cached.map { ($0.to, $0.rate) })
        ratesBase = base
        rates = fallback.merging(cachedValues) { _, cache in cache }
        rateTask = Task { [weak self] in
            await self?.refreshRates(base: base, fallback: fallback)
        }
    }

    func refreshRates(
        base: String, fallback: [String: Double],
        fetch: @Sendable (String) async throws -> [String: Double] = Currency.fetchRates(base:)
    ) async {
        defer { if !Task.isCancelled { ratesLoading = false } }
        do {
            let fetched = try await fetch(base)
            guard !Task.isCancelled else { return }
            rates = fallback.merging(fetched) { _, live in live }
            let existing = Dictionary(uniqueKeysWithValues: try cachedRates(base: base).map { ($0.to, $0) })
            for (code, value) in fetched {
                if let row = existing[code] {
                    row.rate = value
                    row.updatedAt = .now
                } else {
                    context.insert(ExchangeRateCache(from: base, to: code, rate: value, updatedAt: .now))
                }
            }
            try save()
        } catch {
            if !Task.isCancelled {
                logger.debug("Using cached or fallback exchange rates: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func cachedRates(base: String) throws -> [ExchangeRateCache] {
        let descriptor = FetchDescriptor<ExchangeRateCache>(predicate: #Predicate { $0.from == base })
        return try context.fetch(descriptor)
    }

    func exchangeRates(for base: String) -> [String: Double] {
        ratesBase == base ? rates : Currency.fallbackRates(base: base)
    }

    func saveSubscription(
        _ subscription: Subscription, editing: Bool, previousPassword: String?,
        password: String?, initialTopup: Double
    ) throws {
        if !editing { context.insert(subscription) }
        if initialTopup > 0 {
            let entry = Topup(amount: initialTopup, currency: subscription.currency)
            context.insert(entry)
            entry.subscription = subscription
        }
        subscription.advanceBilling(on: today)
        let passwords: [String: String?] = password == previousPassword ? [:] : [subscription.id: password]
        try save(passwords: passwords)
    }

    func addTopup(amount: Double, currency: String, to subscription: Subscription) throws {
        let entry = Topup(amount: amount, currency: currency)
        context.insert(entry)
        entry.subscription = subscription
        try save()
    }

    func deleteTopup(_ entry: Topup) throws {
        context.delete(entry)
        try save()
    }

    func toggleFavorite(_ name: String) throws {
        let descriptor = FetchDescriptor<PresetFavorite>(predicate: #Predicate { $0.name == name })
        if let favorite = try context.fetch(descriptor).first {
            context.delete(favorite)
        } else {
            context.insert(PresetFavorite(name: name))
        }
        try save()
    }

    func togglePin(_ item: Subscription) throws {
        item.isPinned.toggle()
        item.updatedAt = .now
        try save()
    }

    func reorder(_ items: [Subscription]) throws {
        let ids = Set(items.map(\.id))
        var ordered = items.makeIterator()
        for (index, current) in subscriptions.enumerated() {
            let item = ids.contains(current.id) ? ordered.next()! : current
            if item.sortOrder != index + 1 {
                item.sortOrder = index + 1
                item.updatedAt = .now
            }
        }
        try save()
    }

    func delete(_ item: Subscription) throws {
        context.delete(item)
        try save(passwords: [item.id: nil])
    }

    func clear() throws {
        let passwords: [String: String?] = Dictionary(uniqueKeysWithValues: subscriptions.map { ($0.id, nil) })
        let storedFavorites = try context.fetch(FetchDescriptor<PresetFavorite>())
        for item in subscriptions { context.delete(item) }
        for favorite in storedFavorites { context.delete(favorite) }
        try save(passwords: passwords)
    }

    func makeBackup(includePasswords: Bool) throws -> Backup {
        let items = try subscriptions.map { item in
            Backup.Item(
                id: item.id, name: item.name, iconKey: item.iconKey, sortOrder: item.sortOrder,
                amount: item.amount, currency: item.currency, cycle: item.cycle, billingType: item.billingType,
                tier: item.tier, nextBilling: item.nextBilling, paymentChannel: item.paymentChannel,
                account: item.account, password: includePasswords ? try PasswordStore.read(item.id) : nil,
                notes: item.notes, isPinned: item.isPinned ? 1 : 0, autoRenew: item.autoRenew ? 1 : 0,
                startDate: item.startDate, totalSpentOverride: item.totalSpentOverride,
                createdAt: Backup.timestamp(item.createdAt), updatedAt: Backup.timestamp(item.updatedAt)
            )
        }
        let deposits = subscriptions.flatMap { item in
            item.topups.map { entry in
                Backup.Deposit(id: entry.id, subscriptionId: item.id, amount: entry.amount,
                    currency: entry.currency, note: entry.note, createdAt: Backup.timestamp(entry.createdAt))
            }
        }
        return Backup(version: 1, exportedAt: Backup.timestamp(.now), subscriptions: items,
            topups: deposits.sorted { ($0.createdAt ?? "") > ($1.createdAt ?? "") },
            settings: [
                .init(key: "display_currency", value: defaults.string(forKey: "display_currency") ?? "CNY"),
                .init(key: "sort_by", value: defaults.string(forKey: "sort_by") ?? SortOrder.nextBilling.rawValue),
                .init(key: "tray_display", value: defaults.string(forKey: "tray_display") ?? MenuBarDisplay.monthly.rawValue)
            ], presetFavorites: favorites.sorted())
    }

    func importLegacy(_ legacy: LegacyDatabase) throws {
        try restore(legacy.backup, legacyRates: legacy.rates)
        defaults.set(true, forKey: "legacy_import_complete")
        previousVersionImported = true
    }

    func restore(_ backup: Backup, legacyRates: [LegacyDatabase.Rate]? = nil) throws {
        // A JSON restore replaces the library. A previous-version import merges by legacy ID.
        let replacing = legacyRates == nil
        let existing = Dictionary(uniqueKeysWithValues: subscriptions.map { ($0.id, $0) })
        let incoming = Set(backup.subscriptions.map(\.id))
        let deposits = Dictionary(uniqueKeysWithValues: subscriptions.flatMap(\.topups).map { ($0.id, $0) })
        var passwords: [String: String?] = [:]
        var restored: [String: Subscription] = [:]
        let storedFavorites = try context.fetch(FetchDescriptor<PresetFavorite>())
        let rateRows = legacyRates == nil ? [] : try context.fetch(FetchDescriptor<ExchangeRateCache>())
        let nextOrder = replacing || existing.isEmpty ? 1 : (subscriptions.last?.sortOrder ?? 0) + 1
        for (index, row) in backup.subscriptions.enumerated() {
            if !replacing, let item = existing[row.id] {
                restored[row.id] = item
                continue
            }
            let createdAt = Backup.parseTimestamp(row.createdAt) ?? .now
            let createdDay = row.createdAt.map { String($0.prefix(10)) }
            let start = row.startDate ?? createdDay.flatMap { Billing.date($0) == nil ? nil : $0 } ??
                row.nextBilling ?? Billing.day(createdAt)
            let item = existing[row.id] ?? Subscription(
                id: row.id, name: row.name, sortOrder: nextOrder + index, nextBilling: start, startDate: start
            )
            if existing[row.id] == nil { context.insert(item) }
            item.name = row.name
            item.iconKey = row.iconKey
            item.sortOrder = (replacing || existing.isEmpty ? row.sortOrder : nil) ?? nextOrder + index
            item.amount = row.amount
            item.currency = row.currency ?? "USD"
            item.cycle = row.cycle ?? .monthly
            item.billingType = row.billingType ?? .recurring
            item.tier = row.tier
            item.nextBilling = row.nextBilling ?? start
            item.paymentChannel = row.paymentChannel
            item.account = row.account
            item.notes = row.notes
            item.isPinned = (row.isPinned ?? 0) != 0
            item.autoRenew = (row.autoRenew ?? 1) != 0
            item.startDate = start
            item.totalSpentOverride = row.totalSpentOverride
            item.createdAt = createdAt
            item.updatedAt = Backup.parseTimestamp(row.updatedAt) ?? createdAt
            item.advanceBilling(on: today)
            restored[row.id] = item
            if let password = row.password, !password.isEmpty {
                passwords.updateValue(password, forKey: row.id)
            }
        }

        for row in backup.topups {
            guard let item = restored[row.subscriptionId], replacing || deposits[row.id] == nil else { continue }
            let entry = deposits[row.id] ?? Topup(amount: row.amount, currency: item.currency)
            if deposits[row.id] == nil {
                entry.id = row.id
                context.insert(entry)
            }
            entry.amount = row.amount
            entry.currency = row.currency ?? item.currency
            entry.note = row.note
            entry.createdAt = Backup.parseTimestamp(row.createdAt) ?? item.createdAt
            entry.subscription = item
        }

        if replacing {
            let depositIDs = Set(backup.topups.map(\.id))
            for entry in deposits.values where !depositIDs.contains(entry.id) {
                if let id = entry.subscription?.id, incoming.contains(id) { context.delete(entry) }
            }
            for item in subscriptions where !incoming.contains(item.id) {
                passwords.updateValue(nil, forKey: item.id)
                context.delete(item)
            }
        }

        let wanted = Set(backup.presetFavorites ?? [])
        if replacing {
            for favorite in storedFavorites where !wanted.contains(favorite.name) { context.delete(favorite) }
        }
        for name in wanted.subtracting(favorites) { context.insert(PresetFavorite(name: name)) }

        let ratesByBase = Dictionary(grouping: rateRows, by: \.from)
        for row in legacyRates ?? [] {
            guard let date = Backup.parseTimestamp(row.updatedAt) else { continue }
            if let entry = ratesByBase[row.fromCurrency]?.first(where: { $0.to == row.toCurrency }) {
                if entry.updatedAt < date {
                    entry.rate = row.rate
                    entry.updatedAt = date
                }
            } else {
                context.insert(ExchangeRateCache(from: row.fromCurrency, to: row.toCurrency, rate: row.rate, updatedAt: date))
            }
        }

        try save(passwords: passwords)
        if replacing {
            for key in ["display_currency", "sort_by", "tray_display"] { defaults.removeObject(forKey: key) }
        }
        for setting in backup.settings ?? [] {
            switch setting.key {
            case "display_currency" where !setting.value.isEmpty,
                 "sort_by" where SortOrder(rawValue: setting.value) != nil,
                 "tray_display" where MenuBarDisplay(rawValue: setting.value) != nil:
                defaults.set(setting.value, forKey: setting.key)
            default: break
            }
        }
        let base = defaults.string(forKey: "display_currency") ?? "CNY"
        if rateTask != nil, ratesBase != base || legacyRates != nil {
            displayCurrencyChanged(base)
        }
    }

    private func save(passwords: [String: String?] = [:]) throws {
        var previous: [String: String?] = [:]
        do {
            for (id, value) in passwords {
                let old = try PasswordStore.read(id)
                if old != value {
                    try PasswordStore.write(value, for: id)
                    previous.updateValue(old, forKey: id)
                }
            }
            try context.save()
        } catch {
            context.rollback()
            for (id, old) in previous {
                do {
                    try PasswordStore.write(old, for: id)
                } catch {
                    logger.error("Could not roll back a Keychain change: \(error.localizedDescription, privacy: .public)")
                }
            }
            throw error
        }
        try reload()
    }
}
