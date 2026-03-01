import SwiftUI

/// Displays a scrollable list of ActionLogEntry items, newest first.
struct LogView: View {
    @Environment(AppState.self) private var appState

    private var sortedEntries: [ActionLogEntry] {
        appState.actionLogger.entries.reversed()
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack {
                Text("Action Log")
                    .font(.headline)
                Spacer()
                Text("\(appState.actionLogger.entries.count) entries")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                Button("Clear") {
                    appState.actionLogger.clear()
                }
                .buttonStyle(.bordered)
            }
            .padding()

            Divider()

            // Log entries
            if sortedEntries.isEmpty {
                Spacer()
                Text("No log entries yet. Tool calls will appear here.")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                List(sortedEntries) { entry in
                    LogEntryRow(entry: entry)
                }
                .listStyle(.inset)
            }
        }
    }
}

/// A single row in the log list.
struct LogEntryRow: View {
    let entry: ActionLogEntry

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // Success/failure indicator
            Circle()
                .fill(entry.success ? Color.green : Color.red)
                .frame(width: 8, height: 8)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(entry.toolName)
                        .font(.system(.body, design: .monospaced))
                        .fontWeight(.medium)
                    Spacer()
                    Text(Self.timestampFormatter.string(from: entry.timestamp))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !entry.parameters.isEmpty {
                    Text("Params: \(entry.parameters)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Text(entry.result)
                    .font(.caption)
                    .foregroundColor(entry.success ? .primary : .red)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, 2)
    }
}
