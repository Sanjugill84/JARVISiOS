import Foundation
import ActivityKit
import SwiftUI
import OSLog

@MainActor
public final class JARVISLiveActivityManager: ObservableObject {
    public static let shared = JARVISLiveActivityManager()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "LiveActivity")

    @Published public private(set) var currentActivity: Activity<JARVISVoiceAttributes>?

    private init() {}

    // MARK: - Start Live Activity

    public func startVoiceSession(sessionID: String = UUID().uuidString) async {
        let attributes = JARVISVoiceAttributes(sessionID: sessionID)
        let initialState = JARVISVoiceAttributes.ContentState(
            status: .listening,
            transcription: "",
            isProcessing: false,
            avatarState: .listening
        )

        let content = ActivityContent(
            state: initialState,
            staleDate: Date().addingTimeInterval(3600) // 1 hour
        )

        do {
            let activity = try Activity<JARVISVoiceAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )

            await MainActor.run {
                self.currentActivity = activity
            }

            logger.info("Live Activity started: \(activity.id)")
        } catch {
            logger.error("Failed to start Live Activity: \(error)")
        }
    }

    // MARK: - Update Live Activity

    public func updateTranscription(_ text: String, isFinal: Bool = false) async {
        await updateActivity { state in
            state.transcription = text
            state.isProcessing = !isFinal
            state.avatarState = .speaking
        }
    }

    public func updateStatus(_ status: VoiceStatus) async {
        await updateActivity { state in
            state.status = status
            state.isProcessing = status == .processing
            switch status {
            case .listening:
                state.avatarState = .listening
            case .processing:
                state.avatarState = .thinking
            case .speaking:
                state.avatarState = .speaking
            case .idle:
                state.avatarState = .idle
            }
        }
    }

    public func updateAvatarState(_ state: AvatarState) async {
        await updateActivity { state in
            state.avatarState = state
        }
    }

    public func updateTokensPerSecond(_ tps: Double) async {
        await updateActivity { state in
            state.tokensPerSecond = tps
        }
    }

    private func updateActivity(_ update: @escaping (inout JARVISVoiceAttributes.ContentState) -> Void) async {
        guard let activity = currentActivity else { return }

        var state = activity.content.state
        update(&state)

        let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(3600)
        )

        do {
            await activity.update(content)
        } catch {
            logger.error("Failed to update Live Activity: \(error)")
        }
    }

    // MARK: - End Live Activity

    public func endVoiceSession(finalTranscription: String? = nil, finalResponse: String? = nil) async {
        guard let activity = currentActivity else { return }

        var finalState = activity.content.state
        finalState.status = .completed
        finalState.avatarState = .idle
        if let transcription = finalTranscription {
            finalState.transcription = transcription
        }
        if let response = finalResponse {
            finalState.finalResponse = response
        }

        let content = ActivityContent(
            state: finalState,
            staleDate: Date().addingTimeInterval(300) // 5 minutes
        )

        do {
            await currentActivity?.end(content, dismissalPolicy: .after(Date().addingTimeInterval(300)))
            await MainActor.run {
                self.currentActivity = nil
            }
            logger.info("Live Activity ended")
        } catch {
            logger.error("Failed to end Live Activity: \(error)")
        }
    }

    // MARK: - Error Handling

    public func showError(_ error: Error) async {
        await updateActivity { state in
            state.status = .error
            state.errorMessage = error.localizedDescription
            state.avatarState = .error
        }
    }

    // MARK: - Utility

    public var isActive: Bool {
        currentActivity != nil
    }
}

// MARK: - Activity Attributes

public struct JARVISVoiceAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var status: VoiceStatus = .idle
        public var transcription: String = ""
        public var finalResponse: String?
        public var isProcessing: Bool = false
        public var tokensPerSecond: Double = 0
        public var avatarState: AvatarState = .idle
        public var errorMessage: String?

        public init(
            status: VoiceStatus = .idle,
            transcription: String = "",
            isProcessing: Bool = false,
            avatarState: AvatarState = .idle
        ) {
            self.status = status
            self.transcription = transcription
            self.isProcessing = isProcessing
            self.avatarState = avatarState
        }
    }

    public let sessionID: String

    public init(sessionID: String) {
        self.sessionID = sessionID
    }
}

public enum VoiceStatus: String, Codable, Hashable, Sendable {
    case idle = "idle"
    case listening = "listening"
    case processing = "processing"
    case speaking = "speaking"
    case completed = "completed"
    case error = "error"
}

public enum AvatarState: String, Codable, Hashable, Sendable {
    case idle = "idle"
    case listening = "listening"
    case thinking = "thinking"
    case speaking = "speaking"
    case error = "error"
}

// MARK: - Live Activity View

@available(iOS 17.0, *)
public struct JARVISLiveActivityView: View {
    let context: ActivityViewContext<JARVISVoiceAttributes>

    public var body: some View {
        VStack(spacing: 8) {
            // Avatar State Indicator
            AvatarIndicator(state: context.state.avatarState)

            // Status Text
            Text(context.state.status.displayName)
                .font(.caption)
                .foregroundStyle(.secondary)

            // Transcription
            if !context.state.transcription.isEmpty {
                Text(context.state.transcription)
                    .font(.body)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.center)
            }

            // Processing Indicator
            if context.state.isProcessing {
                ProgressView()
                    .controlSize(.mini)
            }

            // Tokens per second
            if context.state.tokensPerSecond > 0 {
                Text("\(Int(context.state.tokensPerSecond)) tok/s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            // Error
            if let error = context.state.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

@available(iOS 17.0, *)
private struct AvatarIndicator: View {
    let state: AvatarState

    var body: some View {
        ZStack {
            Circle()
                .fill(state.color)
                .frame(width: 44, height: 44)
                .overlay(
                    Circle()
                        .stroke(state.borderColor, lineWidth: 2)
                )
                .shadow(color: state.shadowColor, radius: state.shadowRadius)

            Image(systemName: state.icon)
                .font(.title2)
                .foregroundStyle(state.iconColor)
                .symbolEffect(state.symbolEffect, options: state.symbolEffectOptions)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: state)
    }
}

extension AvatarState {
    var displayName: String {
        switch self {
        case .idle: return "Idle"
        case .listening: return "Listening"
        case .thinking: return "Thinking"
        case .speaking: return "Speaking"
        case .error: return "Error"
        }
    }

    var icon: String {
        switch self {
        case .idle: return "waveform.circle"
        case .listening: return "mic.circle.fill"
        case .thinking: return "brain.head.profile"
        case .speaking: return "speaker.wave.3.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .idle: return .gray.opacity(0.2)
        case .listening: return .cyan.opacity(0.2)
        case .thinking: return .purple.opacity(0.2)
        case .speaking: return .green.opacity(0.2)
        case .error: return .red.opacity(0.2)
        }
    }

    var borderColor: Color {
        switch self {
        case .idle: return .gray.opacity(0.5)
        case .listening: return .cyan
        case .thinking: return .purple
        case .speaking: return .green
        case .error: return .red
        }
    }

    var shadowColor: Color {
        switch self {
        case .idle: return .clear
        case .listening: return .cyan.opacity(0.5)
        case .thinking: return .purple.opacity(0.5)
        case .speaking: return .green.opacity(0.5)
        case .error: return .red.opacity(0.5)
        }
    }

    var shadowRadius: CGFloat {
        switch self {
        case .idle: return 0
        case .listening, .thinking, .speaking: return 8
        case .error: return 10
        }
    }

    var iconColor: Color {
        switch self {
        case .idle: return .gray
        case .listening: return .cyan
        case .thinking: return .purple
        case .speaking: return .green
        case .error: return .red
        }
    }

    var symbolEffect: SymbolEffect {
        switch self {
        case .idle: return .pulse
        case .listening: return .variableColor.iterative
        case .thinking: return .rotate
        case .speaking: return .bounce
        case .error: return .wiggle
        }
    }

    var symbolEffectOptions: SymbolEffectOptions {
        switch self {
        case .idle: return .nonRepeating
        case .listening, .speaking: return .repeating
        case .thinking: return .repeating
        case .error: return .nonRepeating
        }
    }
}