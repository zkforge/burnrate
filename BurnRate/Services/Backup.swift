import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum DataIssue: LocalizedError {
    case invalidBackup, legacyRead(String)

    var errorDescription: String? {
        switch self {
        case .invalidBackup: String(localized: "data.invalidBackup")
        case .legacyRead(let message): String(localized: "data.legacyError \(message)")
        }
    }
}

struct Backup: Codable {
    struct Item: Codable {
        var id: String
        var name: String
        var iconKey: String?
        var iconImage: Data? = nil
        var categoryOverride: ServiceCategory? = nil
        var sortOrder: Int?
        var amount: Double
        var currency: String?
        var cycle: BillingCycle?
        var billingType: BillingType?
        var tier: String?
        var nextBilling: String?
        var paymentChannel: String?
        var account: String?
        var notes: String?
        var isPinned: Int?
        var autoRenew: Int?
        var startDate: String?
        var totalSpentOverride: Double?
        var createdAt: String?
        var updatedAt: String?
    }

    struct Deposit: Codable {
        var id: String
        var subscriptionId: String
        var amount: Double
        var currency: String?
        var note: String?
        var createdAt: String?
    }

    struct Setting: Codable {
        var key: String
        var value: String
    }

    var version: Int
    var exportedAt: String?
    var subscriptions: [Item]
    var topups: [Deposit]
    var settings: [Setting]?
    var presetFavorites: [String]?

    static func timestamp(_ date: Date) -> String {
        date.ISO8601Format()
    }

    static func parseTimestamp(_ text: String?) -> Date? {
        guard let text else { return nil }
        if let date = try? Date(text, strategy: .iso8601) { return date }
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
        let sqlite = text.replacingOccurrences(of: " ", with: "T")
        return try? Date(sqlite + "Z", strategy: .iso8601)
    }

    static func decode(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let backup: Self
        do {
            backup = try decoder.decode(Self.self, from: data)
        } catch {
            throw DataIssue.invalidBackup
        }

        let ids = Set(backup.subscriptions.map(\.id))
        guard backup.version == 1,
              ids.count == backup.subscriptions.count,
              Set(backup.topups.map(\.id)).count == backup.topups.count,
              backup.subscriptions.allSatisfy({ item in
                  !item.id.isEmpty && !item.name.isEmpty &&
                  [item.nextBilling, item.startDate].compactMap { $0 }.allSatisfy { Billing.date($0) != nil }
              }),
              backup.topups.allSatisfy({ !$0.id.isEmpty && ids.contains($0.subscriptionId) })
        else { throw DataIssue.invalidBackup }
        return backup
    }

    func encode() throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw DataIssue.invalidBackup }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
