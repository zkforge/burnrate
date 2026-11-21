import Darwin
import Foundation
import SQLite3

struct LegacyDatabase {
    struct Rate: Decodable {
        var fromCurrency: String
        var toCurrency: String
        var rate: Double
        var updatedAt: String
    }

    var backup: Backup
    var rates: [Rate]

    static var defaultURL: URL {
        // Foundation's home-directory APIs resolve to this app's container when sandboxed.
        var account = passwd()
        var result: UnsafeMutablePointer<passwd>?
        let size = max(4096, Int(sysconf(_SC_GETPW_R_SIZE_MAX)))
        var buffer = [CChar](repeating: 0, count: size)
        let home = buffer.withUnsafeMutableBufferPointer { bytes -> String in
            if getpwuid_r(getuid(), &account, bytes.baseAddress, bytes.count, &result) == 0,
               result != nil, let path = account.pw_dir {
                return String(cString: path)
            }
            return "/Users/\(NSUserName())"
        }
        return URL(filePath: home, directoryHint: .isDirectory)
            .appending(path: "Library/Application Support/com.burnrate.desktop/burnrate.db")
    }

    static func read(_ url: URL) throws -> Self {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        let opened = sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil)
        guard opened == SQLITE_OK, let db else {
            throw DataIssue.legacyRead(String(cString: sqlite3_errmsg(db)))
        }

        func rows(_ sql: String) throws -> [[String: Any]] {
            var statement: OpaquePointer?
            let prepared = sqlite3_prepare_v2(db, sql, -1, &statement, nil)
            defer { sqlite3_finalize(statement) }
            guard prepared == SQLITE_OK, let statement else {
                throw DataIssue.legacyRead(String(cString: sqlite3_errmsg(db)))
            }
            var result: [[String: Any]] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_DONE: return result
                case SQLITE_ROW:
                    var row: [String: Any] = [:]
                    for index in 0..<sqlite3_column_count(statement) {
                        let name = String(cString: sqlite3_column_name(statement, index))
                        switch sqlite3_column_type(statement, index) {
                        case SQLITE_INTEGER: row[name] = sqlite3_column_int64(statement, index)
                        case SQLITE_FLOAT: row[name] = sqlite3_column_double(statement, index)
                        case SQLITE_TEXT: row[name] = String(cString: sqlite3_column_text(statement, index))
                        default: break
                        }
                    }
                    result.append(row)
                default:
                    throw DataIssue.legacyRead(String(cString: sqlite3_errmsg(db)))
                }
            }
        }

        _ = try rows("BEGIN")
        let tables = Set(try rows("SELECT name FROM sqlite_master WHERE type = 'table'").compactMap { $0["name"] as? String })
        guard tables.contains("subscriptions") else { throw DataIssue.invalidBackup }

        let columns = Set(try rows("PRAGMA table_info(subscriptions)").compactMap { $0["name"] as? String })
        let order = columns.contains("sort_order") ? "sort_order IS NULL, sort_order, " : ""
        let created = columns.contains("created_at") ? "datetime(created_at), " : ""
        var subscriptions = try rows("SELECT * FROM subscriptions ORDER BY \(order)\(created)rowid")
        let settings = tables.contains("settings") ? try rows("SELECT key, value FROM settings") : []
        if !settings.contains(where: { $0["key"] as? String == "_sort_order_migrated" }) {
            for index in subscriptions.indices {
                subscriptions[index]["sort_order"] = index + 1
            }
        }
        let topups = tables.contains("topups") ? try rows("SELECT * FROM topups ORDER BY datetime(created_at) DESC") : []
        let favorites = tables.contains("preset_favorites") ? try rows("SELECT name FROM preset_favorites") : []
        let rateRows = tables.contains("exchange_rates") ? try rows("SELECT * FROM exchange_rates") : []
        let backup = try Backup.decode(JSONSerialization.data(withJSONObject: [
            "version": 1, "subscriptions": subscriptions, "topups": topups, "settings": settings,
            "preset_favorites": favorites.compactMap { $0["name"] }
        ]))
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let rates = try decoder.decode([Rate].self, from: JSONSerialization.data(withJSONObject: rateRows))
        return Self(backup: backup, rates: rates)
    }
}
