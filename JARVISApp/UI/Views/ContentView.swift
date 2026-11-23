import SwiftUI
import OSLog

struct ContentView: View {
    @EnvironmentObject var voiceManager: VoiceManager
    @EnvironmentObject var localLLM: LocalLLM
    @EnvironmentObject var serverSync: ServerSync
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var cameraManager: CameraManager
    @EnvironmentObject var liveActivityManager: JARVISLiveActivityManager
    @EnvironmentObject var settings: AppSettingsManager

    @State private var selectedTab = 0
    @State private var showSettings = false
    @State private var showVoiceView = false
    @State private var chatText = ""
    @State private var messages: [Message] = []
    @State private var isStreaming = false

    var body: some View {
        ZStack {
            // Background
            backgroundView

            // Main Content
            VStack(spacing: 0) {
                // Header
                headerView

                // Chat Area
                chatAreaView

                // Composer
                composerView
            }

            // Floating Voice Button
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    VoiceActivationButton()
                        .padding(.trailing, 20)
                        .padding(.bottom, 100)
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showVoiceView) {
            VoiceView()
        }
        .onAppear {
            loadMessages()
        }
        .onChange(of: serverSync.isConnected) { connected in
            if connected {
                // Connected
            }
        }
    }

    // MARK: - Background

    private var backgroundView: some View {
        ZStack {
            Color(hex: "05060c")
                .ignoresSafeArea()

            // Subtle gradient orbs
            RadialGradient(
                colors: [
                    Color.cyan.opacity(0.08),
                    Color.clear
                ],
                center: .topLeading,
                startRadius: 0,
                endRadius: 400
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color.purple.opacity(0.06),
                    Color.clear
                ],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 300
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Header

    private var headerView: some View {
        VStack(spacing: 0) {
            HStack {
                // JARVIS Brand
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(.cyan)
                            .frame(width: 10, height: 10)
                        Circle()
                            .stroke(.cyan, lineWidth: 2)
                            .frame(width: 18, height: 18)
                    }

                    Text("JARVIS")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("live")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.cyan)
                }

                Spacer()

                // Status Chips
                HStack(spacing: 8) {
                    // Mood
                    MoodChip(mood: serverSync.mood)

                    // Connection
                    ConnectionChip(isConnected: serverSync.isConnected)

                    // Model
                    ModelChip(model: serverSync.loadedModels.first?.name ?? "jarvis-fast")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [
                        Color(hex: "05060c").opacity(0.95),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    // MARK: - Chat Area

    private var chatAreaView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }

                    if isStreaming {
                        StreamingBubble()
                            .id("streaming")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .onChange(of: messages.count) { _ in
                withAnimation(.spring(response: 0.3)) {
                    proxy.scrollTo(messages.last?.id, anchor: .bottom)
                }
            }
            .onChange(of: isStreaming) { streaming in
                if streaming {
                    withAnimation(.spring(response: 0.3)) {
                        proxy.scrollTo("streaming", anchor: .bottom)
                    }
                }
            }
        }
    }

    // MARK: - Composer

    private var composerView: some View {
        VStack(spacing: 0) {
            Divider()
                .background(Color.white.opacity(0.1))

            HStack(spacing: 12) {
                // Mic Button
                Button(action: {
                    showVoiceView = true
                }) {
                    Image(systemName: voiceManager.isListening ? "mic.fill" : "mic")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(voiceManager.isListening ? .red : .cyan)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(voiceManager.isListening ? Color.red.opacity(0.2) : Color.cyan.opacity(0.15))
                        )
                        .overlay(
                            Circle()
                                .stroke(voiceManager.isListening ? Color.red : Color.cyan, lineWidth: 2)
                        )
                        .symbolEffect(voiceManager.isListening ? .variableColor.iterative : .pulse, options: .repeating)
                }
                .buttonStyle(.plain)

                // Text Input
                HStack {
                    TextField("Ask JARVIS...", text: $chatText, axis: .vertical)
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                        .lineLimit(1...5)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            sendMessage()
                        }

                    if !chatText.isEmpty {
                        Button(action: {
                            chatText = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.white.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22)
                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                        )
                )

                // Send Button
                Button(action: sendMessage) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.cyan, Color.purple],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                }
                .disabled(chatText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isStreaming)
                .opacity(chatText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isStreaming ? 0.5 : 1)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(hex: "05060c").opacity(0.95))
        }
    }

    // MARK: - Actions

    private func sendMessage() {
        let text = chatText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }

        let userMessage = Message(role: .user, content: text)
        messages.append(userMessage)
        chatText = ""
        isStreaming = true

        Task {
            await streamResponse(for: text)
        }
    }

    private func streamResponse(for text: String) async {
        do {
            var accumulatedText = ""
            for try await event in serverSync.streamChat(message: text, sessionID: "main") {
                switch event.type {
                case "delta":
                    if let delta = event.text {
                        await MainActor.run {
                            if let index = messages.lastIndex(where: { $0.role == .assistant }) {
                                messages[index].content += delta
                            } else {
                                messages.append(Message(role: .assistant, content: delta))
                            }
                        }
                    }
                case "done":
                    isStreaming = false
                case "error":
                    if let error = event.error {
                        // Handle error
                    }
                    isStreaming = false
                default:
                    break
                }
            }
        } catch {
            isStreaming = false
        }
    }

    private func loadMessages() {
        // Load from Core Data or server
        messages = []
    }
}

// MARK: - Supporting Views

struct MoodChip: View {
    let mood: Mood?

    var body: some View {
        if let mood = mood {
            HStack(spacing: 4) {
                Image(systemName: mood.expression ?? "face.smiling")
                    .font(.caption)
                Text(mood.label)
                    .font(.caption2)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.1))
            )
        }
    }
}

struct ConnectionChip: View {
    let isConnected: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isConnected ? Color.green : Color.red)
                .frame(width: 6, height: 6)
            Text(isConnected ? "Online" : "Offline")
                .font(.caption2)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.1))
        )
    }
}

struct ModelChip: View {
    let model: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "cpu")
                .font(.caption)
            Text(model)
                .font(.caption2)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.1))
        )
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: Message

    var body: some View {
        HStack {
            if message.role == .assistant {
                Spacer(minLength: 50)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                if message.role == .assistant {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.caption2)
                            .foregroundStyle(.cyan)
                        Text("JARVIS")
                            .font(.caption2)
                            .fontWeight(.semibold)
                            .foregroundStyle(.cyan)
                    }
                }

                Text(message.content)
                    .font(.system(size: 15))
                    .foregroundStyle(message.role == .user ? .white : .white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(message.role == .user ?
                                LinearGradient(colors: [Color.cyan, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing) :
                                LinearGradient(colors: [Color.white.opacity(0.1), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                    )

                if let timestamp = message.metadata?.timestamp {
                    Text(formatTime(timestamp))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 280, alignment: message.role == .user ? .trailing : .leading)

            if message.role == .user {
                Spacer(minLength: 50)
            }
        }
        .padding(.horizontal, 4)
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

struct StreamingBubble: View {
    @State private var animate = false

    var body: some View {
        HStack {
            Spacer(minLength: 50)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(.cyan)
                    Text("JARVIS")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.cyan)
                }

                HStack(spacing: 0) {
                    Text("Thinking")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.8))

                    TypingIndicator()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 18)
                        .fill(
                            LinearGradient(colors: [Color.white.opacity(0.1), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                )
            }
            .frame(maxWidth: 280, alignment: .leading)

            Spacer(minLength: 50)
        }
        .padding(.horizontal, 4)
    }
}

struct TypingIndicator: View {
    @State private var animation = false

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(Color.cyan)
                    .frame(width: 6, height: 6)
                    .scaleEffect(animation ? 1.2 : 0.5)
                    .animation(
                        Animation.easeInOut(duration: 0.6)
                            .repeatForever(autoreverses: true)
                            .delay(Double(i) * 0.15),
                        value: animation
                    )
            }
        }
        .onAppear {
            withAnimation {
                animation = true
            }
        }
    }
}

struct VoiceActivationButton: View {
    @EnvironmentObject var voiceManager: VoiceManager
    @EnvironmentObject var liveActivityManager: JARVISLiveActivityManager
    @State private var isPressed = false
    @State private var showVoiceView = false

    var body: some View {
        Button(action: {
            if voiceManager.isListening {
                voiceManager.stopListening()
            } else {
                showVoiceView = true
            }
        }) {
            ZStack {
                Circle()
                    .fill(
                        voiceManager.isListening ?
                            LinearGradient(colors: [.red, .orange], startPoint: .topLeading, endPoint: .bottomTrailing) :
                            LinearGradient(colors: [Color.cyan, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(width: 64, height: 64)
                    .shadow(
                        color: voiceManager.isListening ? .red.opacity(0.5) : .cyan.opacity(0.5),
                        radius: voiceManager.isListening ? 16 : 8,
                        x: 0, y: 4
                    )
                    .overlay(
                        Circle()
                            .stroke(voiceManager.isListening ? Color.red : Color.cyan, lineWidth: 3)
                    )

                Image(systemName: voiceManager.isListening ? "mic.fill" : "waveform.circle.fill")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(.white)
                    .symbolEffect(
                        voiceManager.isListening ? .variableColor.iterative : .pulse,
                        options: .repeating
                    )
            }
        }
        .scaleEffect(isPressed ? 0.9 : 1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.6), value: isPressed)
        .onLongPressGesture(minimumDuration: 0, maximumDistance: .infinity, pressing: { pressing in
            isPressed = pressing
        }, perform: {})
        .sheet(isPresented: .constant(false)) { } // Placeholder for sheet
        .fullScreenCover(isPresented: $showVoiceView) {
            VoiceView()
        }
    }
}