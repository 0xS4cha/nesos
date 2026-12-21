import Foundation
import os
import SQLite3

nonisolated struct NotificationStore {
    struct Notice: Sendable {
        let id: Int64
        let bundleID: String
        let title: String
        let subtitle: String?
        let body: String
    }

    static let path = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Group Containers/group.com.apple.usernoted/db2/db").path

    static var isReadable: Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        try? handle.close()
        return true
    }

    static func latestID() -> Int64? {
        query("SELECT MAX(rec_id) FROM record") { statement in sqlite3_column_int64(statement, 0) }.first
    }

    static func notices(after id: Int64) -> [Notice] {
        let sql = """
            SELECT r.rec_id, a.identifier, r.data FROM record r
            JOIN app a ON a.app_id = r.app_id
            WHERE r.rec_id > \(id) ORDER BY r.rec_id LIMIT 20
            """
        return query(sql) { statement -> Notice? in
            let recordID = sqlite3_column_int64(statement, 0)
            guard let identifier = sqlite3_column_text(statement, 1),
                  let blob = sqlite3_column_blob(statement, 2) else { return nil }
            let data = Data(bytes: blob, count: Int(sqlite3_column_bytes(statement, 2)))
            guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  let request = plist["req"] as? [String: Any] else { return nil }
            let title = request["titl"] as? String ?? ""
            let body = request["body"] as? String ?? ""
            guard !title.isEmpty || !body.isEmpty else { return nil }
            return Notice(
                id: recordID,
                bundleID: String(cString: identifier),
                title: title,
                subtitle: request["subt"] as? String,
                body: body
            )
        }.compactMap { $0 }
    }

    private static let logger = Logger(subsystem: "app.nesos", category: "messages")

    private static func query<T>(_ sql: String, row: (OpaquePointer) -> T) -> [T] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        let status = sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil)
        guard status == SQLITE_OK, let db else {
            logger.error("Cannot open the notification database: \(status)")
            return []
        }
        sqlite3_busy_timeout(db, 200)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            logger.error("Query failed: \(String(cString: sqlite3_errmsg(db)), privacy: .public)")
            return []
        }
        var rows: [T] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(row(statement))
        }
        return rows
    }
}
