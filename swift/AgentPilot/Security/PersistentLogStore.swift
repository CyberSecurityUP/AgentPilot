import Foundation
import SQLite3

/// SQLite-based persistent store for action log entries.
final class PersistentLogStore {
    private var db: OpaquePointer?
    private let dbPath: String

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("AgentPilot", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        dbPath = appDir.appendingPathComponent("action_log.sqlite").path
        openDatabase()
        createTable()
    }

    deinit {
        sqlite3_close(db)
    }

    private func openDatabase() {
        if sqlite3_open(dbPath, &db) != SQLITE_OK {
            print("[PersistentLogStore] Failed to open database: \(String(cString: sqlite3_errmsg(db!)))")
        }
    }

    private func createTable() {
        let sql = """
        CREATE TABLE IF NOT EXISTS action_log (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT NOT NULL,
            tool_name TEXT NOT NULL DEFAULT '',
            parameters TEXT NOT NULL DEFAULT '',
            result TEXT NOT NULL DEFAULT '',
            success INTEGER NOT NULL DEFAULT 1
        );
        CREATE INDEX IF NOT EXISTS idx_action_log_timestamp ON action_log(timestamp);
        CREATE INDEX IF NOT EXISTS idx_action_log_tool ON action_log(tool_name);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            if let errMsg {
                print("[PersistentLogStore] Failed to create table: \(String(cString: errMsg))")
                sqlite3_free(errMsg)
            }
        }
    }

    /// Inserts a log entry into the database.
    func insert(entry: ActionLogEntry) {
        let sql = "INSERT INTO action_log (timestamp, tool_name, parameters, result, success) VALUES (?, ?, ?, ?, ?)"
        var stmt: OpaquePointer?

        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        let formatter = ISO8601DateFormatter()
        let ts = formatter.string(from: entry.timestamp)

        sqlite3_bind_text(stmt, 1, (ts as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 2, (entry.toolName as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 3, (entry.parameters as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 4, (entry.result as NSString).utf8String, -1, nil)
        sqlite3_bind_int(stmt, 5, entry.success ? 1 : 0)

        sqlite3_step(stmt)
    }

    /// Queries log entries with pagination.
    func query(limit: Int = 100, offset: Int = 0, toolFilter: String? = nil) -> [ActionLogEntry] {
        var sql = "SELECT id, timestamp, tool_name, parameters, result, success FROM action_log"
        var params: [String] = []

        if let filter = toolFilter, !filter.isEmpty {
            sql += " WHERE tool_name = ?"
            params.append(filter)
        }
        sql += " ORDER BY id DESC LIMIT ? OFFSET ?"

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        var bindIndex: Int32 = 1
        for param in params {
            sqlite3_bind_text(stmt, bindIndex, (param as NSString).utf8String, -1, nil)
            bindIndex += 1
        }
        sqlite3_bind_int(stmt, bindIndex, Int32(limit))
        bindIndex += 1
        sqlite3_bind_int(stmt, bindIndex, Int32(offset))

        let formatter = ISO8601DateFormatter()
        var entries: [ActionLogEntry] = []

        while sqlite3_step(stmt) == SQLITE_ROW {
            let timestamp: Date
            if let ts = sqlite3_column_text(stmt, 1) {
                timestamp = formatter.date(from: String(cString: ts)) ?? Date()
            } else {
                timestamp = Date()
            }

            let toolName = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? ""
            let params = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? ""
            let result = sqlite3_column_text(stmt, 4).map { String(cString: $0) } ?? ""
            let success = sqlite3_column_int(stmt, 5) == 1

            entries.append(ActionLogEntry(
                timestamp: timestamp,
                toolName: toolName,
                parameters: params,
                result: result,
                success: success
            ))
        }

        return entries
    }

    /// Returns the total count of entries.
    func count() -> Int {
        let sql = "SELECT COUNT(*) FROM action_log"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(stmt) }

        if sqlite3_step(stmt) == SQLITE_ROW {
            return Int(sqlite3_column_int(stmt, 0))
        }
        return 0
    }

    /// Deletes all entries.
    func clear() {
        sqlite3_exec(db, "DELETE FROM action_log", nil, nil, nil)
    }
}
