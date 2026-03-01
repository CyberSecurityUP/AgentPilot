import SwiftUI

struct ChatView: View {
    @Environment(AppState.self) private var appState
    @State private var inputText = ""
    @State private var isScrolledToBottom = true

    var body: some View {
        VStack(spacing: 0) {
            // Connection status bar
            HStack {
                Circle()
                    .fill(appState.agentClient.isConnected ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(appState.agentClient.isConnected ? "Agent Connected" : "Agent Disconnected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if appState.agentClient.isProcessing {
                    ProgressView()
                        .controlSize(.small)
                    Text("Processing...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Clear") { appState.agentClient.clearMessages() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
            .background(.bar)

            Divider()

            // Messages list
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(appState.agentClient.messages) { message in
                            ChatBubble(message: message)
                                .id(message.id)
                        }
                    }
                    .padding()
                }
                .onChange(of: appState.agentClient.messages.count) {
                    if let last = appState.agentClient.messages.last {
                        withAnimation {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            Divider()

            // Input bar
            HStack(spacing: 8) {
                TextField("Ask the agent to do something...", text: $inputText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { sendMessage() }
                    .disabled(appState.agentClient.isProcessing)

                if appState.agentClient.isProcessing {
                    Button {
                        Task { await appState.agentClient.stopAgent() }
                    } label: {
                        Image(systemName: "stop.circle.fill")
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.borderless)
                } else {
                    Button("Send") { sendMessage() }
                        .buttonStyle(.borderedProminent)
                        .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding()
        }
        .task {
            // Poll for agent connection
            while !Task.isCancelled {
                _ = await appState.agentClient.checkHealth()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        inputText = ""
        Task {
            await appState.agentClient.sendMessage(text)
        }
    }
}

struct ChatBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user { Spacer() }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                // Role label
                Text(roleLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                // Content
                Text(message.content)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(bubbleColor)
                    .foregroundColor(textColor)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                // Tool info
                if let toolName = message.toolName {
                    Text(toolName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }

            if message.role != .user { Spacer() }
        }
    }

    private var roleLabel: String {
        switch message.role {
        case .user: return "You"
        case .agent: return "Agent"
        case .toolCall: return "Tool Call"
        case .toolResult: return "Tool Result"
        case .error: return "Error"
        }
    }

    private var bubbleColor: Color {
        switch message.role {
        case .user: return .blue
        case .agent: return Color(.controlBackgroundColor)
        case .toolCall: return .orange.opacity(0.2)
        case .toolResult: return .green.opacity(0.2)
        case .error: return .red.opacity(0.2)
        }
    }

    private var textColor: Color {
        switch message.role {
        case .user: return .white
        default: return .primary
        }
    }
}
