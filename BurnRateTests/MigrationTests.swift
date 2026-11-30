import AppKit
import SQLite3
import SwiftData
import Testing
@testable import BurnRate

@MainActor
struct MigrationTests {
    private let oldJSON = """
        {
          "version": 1,
          "exported_at": "2026-02-01T12:00:00.000Z",
          "subscriptions": [
            {
              "id":"native-old","name":"OpenRouter","icon_key":"OpenRouter","sort_order":4,"amount":0,
              "currency":"USD","cycle":"monthly","billing_type":"prepaid","tier":null,"next_billing":"2026-01-23",
              "payment_channel":"Visa ····1234","account":"tester@example.invalid","password":"fixture",
              "notes":"Legacy note","is_pinned":1,"auto_renew":0,"created_at":"2026-01-23 04:00:00",
              "updated_at":"2026-01-24 02:00:00"
            }
          ],
          "topups":[
            {"id":"deposit","subscription_id":"native-old","amount":12.5,"currency":"EUR",
             "note":"deposit note","created_at":"2026-01-30 01:00:00"}
          ],
          "settings":[{"key":"display_currency","value":"EUR"},{"key":"sort_by","value":"manual"},
            {"key":"tray_display","value":"daily"},{"key":"language","value":"zh"}],
          "preset_favorites":["Claude"]
        }
        """

    @Test func jsonRoundTripThroughSwiftData() throws {
        let container = try ModelContainer(for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let suite = "BurnRateTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = try AppStore(container: container, defaults: defaults, migrateOnLaunch: false)
        // Old backups may carry a password; it is ignored on import.
        let legacy = try Backup.decode(Data(oldJSON.utf8))
        try store.restore(legacy)
        let item = try #require(store.subscriptions.first)
        #expect(item.id == "native-old")
        #expect(item.iconImage == nil)
        #expect(item.categoryOverride == nil)
        #expect(item.startDate == "2026-01-23")
        #expect(item.billingType == .prepaid)
        #expect(item.isPinned)
        #expect(item.paymentChannel == "Visa ····1234")
        #expect(item.topups.first?.amount == 12.5)
        #expect(item.topups.first?.currency == "EUR")
        #expect(store.favorites == ["Claude"])
        #expect(defaults.string(forKey: "display_currency") == "EUR")
        #expect(defaults.string(forKey: "sort_by") == "manual")
        #expect(defaults.string(forKey: "tray_display") == "daily")
        #expect(defaults.string(forKey: "language") == nil)
        let exported = try store.makeBackup().encode()
        #expect(String(decoding: exported, as: UTF8.self).contains("\"subscription_id\""))
        #expect(!String(decoding: exported, as: UTF8.self).contains("\"password\""))
        let decoded = try Backup.decode(exported)
        try store.restore(decoded)
        #expect(store.subscriptions.count == 1)
        #expect(store.subscriptions.first?.topups.count == 1)
        #expect(store.makeBackup().topups.first?.note == "deposit note")
    }

    @Test func customProviderDetailsSurviveSaveAndBackup() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try #require(NSImage(named: "OpenAI")?.tiffRepresentation)
        let imageURL = directory.appending(path: "logo.tiff")
        try source.write(to: imageURL)
        let image = try ServiceIcon.importImage(from: imageURL)
        #expect(NSImage(data: image) != nil)
        #expect(throws: CocoaError.self) {
            try ServiceIcon.importImage(from: directory.appending(path: "missing.png"))
        }

        let configuration = ModelConfiguration(url: directory.appending(path: "BurnRate.store"))
        let container = try ModelContainer(for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
            configurations: configuration)
        let suite = "BurnRateTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = try AppStore(container: container, defaults: defaults, migrateOnLaunch: false)
        let today = Billing.day(store.today)
        let item = Subscription(name: "ChatGPT", sortOrder: 1, amount: 20, nextBilling: today, startDate: today)
        item.iconKey = "OpenAI"
        item.iconImage = image
        item.categoryOverride = .storage
        try store.saveSubscription(item, editing: false, initialTopup: 0)

        let reader = try AppStore(container: ModelContainer(
            for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
            configurations: configuration
        ), defaults: defaults, migrateOnLaunch: false)
        let reloaded = try #require(reader.subscriptions.first)
        #expect(reloaded.iconImage == image)
        #expect(reloaded.categoryOverride == .storage)

        let backup = try Backup.decode(reader.makeBackup().encode())
        try reader.restore(backup)
        let restored = try #require(reader.subscriptions.first)
        #expect(restored.iconKey == "OpenAI")
        #expect(restored.iconImage == image)
        #expect(restored.categoryOverride == .storage)
        #expect(Overview(subscriptions: reader.subscriptions, today: reader.today, currency: "USD",
            rates: [:]).categories.first?.category == .storage)
        restored.categoryOverride = nil
        #expect(Overview(subscriptions: reader.subscriptions, today: reader.today, currency: "USD",
            rates: [:]).categories.first?.category == .ai)
    }

    @Test func legacyPathUsesTheAccountHome() {
        let path = LegacyDatabase.defaultURL.path
        #expect(path.hasSuffix("/Library/Application Support/com.burnrate.desktop/burnrate.db"))
        #expect(!path.contains("/Containers/com.burnrate.desktop/"))
    }

    @Test func exchangeRateRefreshPersistsCache() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let configuration = ModelConfiguration(url: directory.appending(path: "Rates.store"))
        let store = try AppStore(container: ModelContainer(
            for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
            configurations: configuration
        ), migrateOnLaunch: false)
        for rate in [0.9, 0.85] {
            await store.refreshRates(base: "USD", fallback: Currency.fallbackRates(base: "USD")) { base in
                await Task.yield()
                return [base: 1, "EUR": rate]
            }
        }
        let reader = try ModelContainer(for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
            configurations: configuration)
        let records = try reader.mainContext.fetch(FetchDescriptor<ExchangeRateCache>())
        #expect(records.count == 2)
        #expect(records.first { $0.to == "EUR" }?.rate == 0.85)
    }

    @Test func invalidBackupsAreRejected() {
        for json in [
            #"{"version":2,"subscriptions":[],"topups":[]}"#,
            #"{"version":1,"subscriptions":[{"id":"a","amount":20}],"topups":[]}"#,
            #"{"version":1,"subscriptions":[{"id":"a","name":"A","amount":20,"next_billing":"2026-02-30"}],"topups":[]}"#,
            #"{"version":1,"subscriptions":[{"id":"a","name":"A","amount":20},{"id":"a","name":"B","amount":30}],"topups":[]}"#,
            #"{"version":1,"subscriptions":[],"topups":[{"id":"topup","subscription_id":"missing","amount":1}]}"#
        ] {
            #expect(throws: DataIssue.self) { try Backup.decode(Data(json.utf8)) }
        }
    }

    @Test func readsAndImportsLegacySQLiteIncludingUncheckpointedWAL() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "burnrate.db")
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let statements = """
            PRAGMA journal_mode=WAL;
            PRAGMA wal_autocheckpoint=0;
            CREATE TABLE subscriptions (id TEXT, name TEXT, amount REAL, currency TEXT, cycle TEXT,
                next_billing TEXT, created_at TEXT, sort_order INTEGER, password TEXT, auto_renew INTEGER);
            INSERT INTO subscriptions VALUES ('a', 'Old', 90, 'USD', 'nine_monthly', '2026-03-23', '2025-06-23 11:01:00', NULL, 'fixture', 0);
            INSERT INTO subscriptions VALUES ('b', 'First', 30, 'USD', 'monthly', '2026-03-23', '2025-03-23 11:01:00', 10, NULL, 0);
            CREATE TABLE settings (key TEXT, value TEXT);
            INSERT INTO settings VALUES ('display_currency', 'USD'), ('tray_display', 'daily');
            CREATE TABLE topups (id TEXT, subscription_id TEXT, amount REAL, currency TEXT, created_at TEXT);
            INSERT INTO topups VALUES ('tp', 'a', 20, 'USD', '2025-07-02 11:01:00');
            CREATE TABLE preset_favorites (name TEXT);
            INSERT INTO preset_favorites VALUES ('Claude');
            CREATE TABLE exchange_rates (from_currency TEXT, to_currency TEXT, rate REAL, updated_at TEXT);
            INSERT INTO exchange_rates VALUES ('USD', 'EUR', 0.9, '2025-07-02 11:02:00');
            """
        try #require(sqlite3_exec(db, statements, nil, nil, nil) == SQLITE_OK)
        let original = try Data(contentsOf: url)
        let walURL = directory.appending(path: "burnrate.db-wal")
        let wal = try Data(contentsOf: walURL)
        let legacy = try LegacyDatabase.read(url)
        #expect(try Data(contentsOf: url) == original)
        #expect(try Data(contentsOf: walURL) == wal)
        #expect(legacy.backup.subscriptions.map(\.id) == ["b", "a"])
        #expect(legacy.backup.subscriptions.map(\.sortOrder) == [1, 2])
        #expect(legacy.backup.topups.first?.subscriptionId == "a")
        #expect(legacy.rates.first?.rate == 0.9)

        let container = try ModelContainer(for: Subscription.self, Topup.self, PresetFavorite.self, ExchangeRateCache.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let suite = "BurnRateTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = try AppStore(container: container, defaults: defaults, migrateOnLaunch: false)
        try store.importLegacy(legacy)
        try store.importLegacy(legacy)
        #expect(store.previousVersionImported)
        #expect(store.subscriptions.map(\.id) == ["b", "a"])
        #expect(store.subscriptions.last?.startDate == "2025-06-23")
        #expect(store.subscriptions.last?.cycle == .nineMonthly)
        #expect(store.subscriptions.last?.topups.count == 1)
        #expect(store.favorites == ["Claude"])
        #expect(defaults.string(forKey: "tray_display") == "daily")
        let cached = try #require(container.mainContext.fetch(FetchDescriptor<ExchangeRateCache>()).first)
        #expect(cached.updatedAt == Backup.parseTimestamp("2025-07-02 11:02:00"))
        #expect(cached.rate == 0.9)
    }
}
