import Foundation
import Observation

/// Observable logger that records every tool invocation.
/// Keeps the most recent 1000 entries in memory and persists all entries to SQLite.
@Observable
final class ActionLogger {
    private static let maxEntries = 1000

    var entries: [ActionLogEntry] = []
    var persistentStore: PersistentLogStore?

    /// Appends a new log entry. Thread-safe via MainActor dispatch.
    /// Also persists to SQLite if a persistent store is configured.
    func log(tool: String, params: String, result: String, success: Bool) {
        let entry = ActionLogEntry(
            toolName: tool,
            parameters: params,
            result: result,
            success: success
        )
        persistentStore?.insert(entry: entry)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.entries.append(entry)
            if self.entries.count > Self.maxEntries {
                self.entries.removeFirst(self.entries.count - Self.maxEntries)
            }
        }
    }

    /// Loads historical entries from the persistent store.
    func loadHistory(limit: Int = 100, offset: Int = 0, toolFilter: String? = nil) -> [ActionLogEntry] {
        return persistentStore?.query(limit: limit, offset: offset, toolFilter: toolFilter) ?? []
    }

    /// Removes all in-memory log entries.
    func clear() {
        entries.removeAll()
    }
}
