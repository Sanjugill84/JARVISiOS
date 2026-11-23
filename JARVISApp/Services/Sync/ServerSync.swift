import Foundation
import Combine
import OSLog

@MainActor
public final class ServerSync: ObservableObject {
    public static let shared = ServerSync()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "ServerSync")

    // Configuration
    @Published public var baseURL: String = "http://136.80.124.136:8080"
    @Published public var apiToken: String = ""
    @Published public var isConnected = false
    @Published public var connectionState: ConnectionState = .disconnected

    // WebSocket
    private var chatWebSocket: URLSessionWebSocketTask?
    private var voiceWebSocket: URLSessionWebSocketTask?
    private var chatSessionID: String = "main"
    private let webSocketQueue = DispatchQueue(label: "com.jarvis.websocket", qos: .userInitiated)

    // Offline queue
    private var offlineQueue: [OfflineMessage] = []
    private let offlineQueueSubject = PassthroughSubject<OfflineMessage, Never>()
    public var offlineQueuePublisher: AnyPublisher<OfflineMessage, Never> {
        offlineQueueSubject.eraseToAnyPublisher()
    }

    // Message cache
    @Published public var recentMessages: [Message] = []

    private var cancellables = Set<AnyCancellable>()
    private var reconnectTimer: Timer?
    private var reconnectAttempts = 0
    private let maxReconnectAttempts = 5

    private override init() {
        super.init()
        loadOfflineQueue()
        setupNetworkMonitoring()
    }

    // MARK: - Connection Management

    public func setCredentials(baseURL: String, token: String) {
        self.baseURL = baseURL
        self.apiToken = token
    }

    public func connect() async {
        guard connectionState != .connecting && connectionState != .connected else { return }

        await MainActor.run {
            self.connectionState = .connecting
        }

        do {
            try await connectChatWebSocket()
            try await connectVoiceWebSocket()

            await MainActor.run {
                self.isConnected = true
                self.connectionState = .connected
                self.reconnectAttempts = 0
                self.flushOfflineQueue()
            }

            logger.info("Connected to JARVIS server")
        } catch {
            await MainActor.run {
                self.connectionState = .failed(error)
            }
            scheduleReconnect()
            logger.error("Connection failed: \(error.localizedDescription)")
        }
    }

    public func disconnect() {
        chatWebSocket?.cancel(with: .goingAway, reason: nil)
        voiceWebSocket?.cancel(with: .goingAway, reason: nil)
        chatWebSocket = nil
        voiceWebSocket = nil

        reconnectTimer?.invalidate()
        reconnectTimer = nil

        Task { @MainActor in
            self.isConnected = false
            self.connectionState = .disconnected
        }

        logger.info("Disconnected from JARVIS server")
    }

    private func connectChatWebSocket() async throws {
        let url = URL(string: "\(baseURL)/api/jarvis/chat/ws/ios?token=\(apiToken)")!
        let request = URLRequest(url: url, timeoutInterval: 30)

        chatWebSocket = URLSession.shared.webSocketTask(with: request)
        chatWebSocket?.resume()

        // Wait for connection
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                if self.chatWebSocket?.state != .running {
                    continuation.resume(throwing: SyncError.connectionTimeout)
                }
            }

            self.receiveChatMessages()

            // Give it a moment to connect
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                continuation.resume()
            }
        }
    }

    private func connectVoiceWebSocket() async throws {
        let url = URL(string: "\(baseURL)/api/jarvis/voice/ws/ios?token=\(apiToken)")!
        let request = URLRequest(url: url, timeoutInterval: 30)

        voiceWebSocket = URLSession.shared.webSocketTask(with: request)
        voiceWebSocket?.resume()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                if self.voiceWebSocket?.state != .running {
                    continuation.resume(throwing: SyncError.connectionTimeout)
                }
            }

            self.receiveVoiceMessages()
            self.sendVoiceConfig()

            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                continuation.resume()
            }
        }
    }

    // MARK: - Message Handling

    private func receiveChatMessages() {
        chatWebSocket?.receive { [weak self] result in
            guard let self = self else { return }

            switch result {
            case .failure(let error):
                self.logger.error("Chat WebSocket error: \(error.localizedDescription)")
                self.handleDisconnection()
                return

            case .success(let message):
                switch message {
                case .string(let text):
                    self.handleChatMessage(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        self.handleChatMessage(text)
                    }
                @unknown default:
                    break
                }

                // Continue receiving
                self.receiveChatMessages()
            }
        }
    }

    private func receiveVoiceMessages() {
        voiceWebSocket?.receive { [weak self] result in
            guard let self = self else { return }

            switch result {
            case .failure(let error):
                self.logger.error("Voice WebSocket error: \(error.localizedDescription)")
                return

            case .success(let message):
                switch message {
                case .string(let text):
                    self.handleVoiceMessage(text)
                case .data(let data):
                    if let text = String(data: data, encoding: .utf8) {
                        self.handleVoiceMessage(text)
                    }
                @unknown default:
                    break
                }

                self.receiveVoiceMessages()
            }
        }
    }

    private func handleChatMessage(_ text: String) {
        guard let data = text.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ServerEnvelope.self, from: data) else {
            logger.warning("Failed to decode chat message")
            return
        }

        Task { @MainActor in
            self.handleServerEnvelope(envelope)
        }
    }

    private func handleVoiceMessage(_ text: String) {
        guard let data = text.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(VoiceEnvelope.self, from: data) else {
            return
        }

        Task { @MainActor in
            self.handleVoiceEnvelope(envelope)
        }
    }

    private func handleServerEnvelope(_ envelope: ServerEnvelope) {
        switch envelope.type {
        case "meta":
            if let meta = envelope.meta {
                // Handle meta updates (emotion, mood, etc.)
            }
        case "delta":
            if let text = envelope.text {
                // Streaming token
                // Handle in UI via callback
            }
        case "done":
            if let text = envelope.text {
                // Final response
            }
        case "tool":
            // Tool usage
            break
        case "error":
            if let error = envelope.error {
                logger.error("Server error: \(error)")
            }
        case "cached":
            // Cached response
            break
        case "final":
            break
        }
    }

    private func handleVoiceEnvelope(_ envelope: VoiceEnvelope) {
        switch envelope.type {
        case "config_ack":
            break
        case "transcription":
            // Handle STT result
            break
        case "tts_chunk":
            // Handle TTS audio chunk
            break
        case "tts_start", "tts_end":
            break
        case "wake_word":
            break
        case "meta":
            break
        case "error":
            logger.error("Voice error: \(envelope.message ?? "unknown")")
        default:
            break
        }
    }

    // MARK: - Sending Messages

    public func sendChatMessage(_ text: String, sessionID: String? = nil, imageData: Data? = nil) async throws {
        let message = ChatRequest(
            message: text,
            sessionID: sessionID ?? chatSessionID,
            image: imageData
        )

        let data = try JSONEncoder().encode(ChatEnvelope(message: message))

        if isConnected {
            try await sendWebSocketMessage(data, via: chatWebSocket)
        } else {
            queueOfflineMessage(OfflineMessage(type: .chat, payload: data))
        }
    }

    public func sendVoiceMessage(_ audioData: Data) async throws {
        let base64 = audioData.base64EncodedString()
        let message = VoiceMessage(type: "audio", data: audioData.base64EncodedString())
        let data = try JSONEncoder().encode(VoiceEnvelope(type: "audio", data: message))

        if isConnected {
            try await sendWebSocketMessage(try JSONEncoder().encode(message), via: voiceWebSocket)
        } else {
            queueOfflineMessage(OfflineMessage(type: .voice, payload: data))
        }
    }

    public func sendVoiceConfig() {
        let config = VoiceConfig(
            type: "config",
            payload: VoiceConfigPayload(
                ttsVoice: "hi_IN-priyamvada-medium",
                ttsRate: 1.0,
                sttLanguage: "hi",
                vadThreshold: 0.5
            )
        )

        do {
            let data = try JSONEncoder().encode(VoiceEnvelope(type: "config", payload: config))
            try? await sendWebSocketMessage(data, via: voiceWebSocket)
        } catch {
            logger.error("Failed to send voice config: \(error)")
        }
    }

    public func sendChatMessageViaREST(_ text: String, sessionID: String? = nil) async throws -> ChatResponse {
        let request = ChatRequest(message: text, sessionID: sessionID ?? chatSessionID, image: nil)

        let url = URL(string: "\(baseURL)/api/jarvis/chat")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(request)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw SyncError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1)
        }

        let response = try JSONDecoder().decode(ChatResponse.self, from: data)
        recentMessages.append(Message(role: .user, content: text))
        recentMessages.append(Message(role: .assistant, content: response.text))

        return response
    }

    public func sendVoiceMessageViaREST(_ audioData: Data) async throws -> VoiceResponse {
        let base64 = audioData.base64EncodedString()
        let request = VoiceRESTRequest(audio: base64)

        let url = URL(string: "\(baseURL)/api/jarvis/voice/stt")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiToken)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(request)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw SyncError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1)
        }

        return try JSONDecoder().decode(VoiceResponse.self, from: data)
    }

    private func sendWebSocketMessage(_ data: Data, via socket: URLSessionWebSocketTask?) async throws {
        guard let socket = socket, socket.state == .running else {
            throw SyncError.notConnected
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            socket.send(.data(data)) { error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
    }

    // MARK: - Offline Queue

    private func queueOfflineMessage(_ message: OfflineMessage) {
        offlineQueue.append(message)
        saveOfflineQueue()
        offlineQueueSubject.send(message)
    }

    private func flushOfflineQueue() {
        guard isConnected, !offlineQueue.isEmpty else { return }

        let queue = offlineQueue
        offlineQueue.removeAll()

        for message in queue {
            do {
                switch message.type {
                case .chat:
                    _ = try await sendWebSocketMessage(message.payload, via: chatWebSocket)
                case .voice:
                    try await sendWebSocketMessage(message.payload, via: voiceWebSocket)
                }
            } catch {
                logger.error("Failed to flush offline message: \(error)")
                // Re-queue on failure
                offlineQueue.insert(message, at: 0)
            }
        }

        saveOfflineQueue()
    }

    private func loadOfflineQueue() {
        guard let data = UserDefaults.standard.data(forKey: "jarvis_offline_queue"),
              let queue = try? JSONDecoder().decode([OfflineMessage].self, from: data) else {
            return
        }
        offlineQueue = queue
    }

    private func saveOfflineQueue() {
        if let data = try? JSONEncoder().encode(offlineQueue) {
            UserDefaults.standard.set(data, forKey: "jarvis_offline_queue")
        }
    }

    // MARK: - Reconnection

    private func handleDisconnection() {
        Task { @MainActor in
            self.isConnected = false
            self.connectionState = .disconnected
        }

        scheduleReconnect()
    }

    private func scheduleReconnect() {
        reconnectTimer?.invalidate()

        guard reconnectAttempts < maxReconnectAttempts else {
            logger.error("Max reconnection attempts reached")
            Task { @MainActor in
                self.connectionState = .failed(SyncError.maxReconnectAttempts)
            }
            return
        }

        let delay = min(pow(2.0, Double(reconnectAttempts)) * 2, 60)
        reconnectAttempts += 1

        reconnectTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task {
                await self?.connect()
            }
        }
    }

    private func setupNetworkMonitoring() {
        // Network monitoring would go here using NWPathMonitor
    }

    // MARK: - State

    public enum ConnectionState: Equatable, Sendable {
        case disconnected
        case connecting
        case connected
        case failed(Error)

        public static func == (lhs: ConnectionState, rhs: ConnectionState) -> Bool {
            switch (lhs, rhs) {
            case (.disconnected, .disconnected): return true
            case (.connecting, .connecting): return true
            case (.connected, .connected): return true
            case (.failed(let lhsErr), .failed(let rhsErr)):
                return lhsErr.localizedDescription == rhsErr.localizedDescription
            default: return false
            }
        }
    }

    // MARK: - Callbacks

    public var onMessageReceived: ((Message) -> Void)?
    public var onVoiceTranscription: ((String, Bool) -> Void)?
    public var onVoiceAudioChunk: ((Data, Bool) -> Void)?
    public var onConnectionStateChange: ((ConnectionState) -> Void)?

    private func handleServerEnvelope(_ envelope: ServerEnvelope) {
        // Process server messages and update UI
    }

    private func handleVoiceEnvelope(_ envelope: VoiceEnvelope) {
        switch envelope.type {
        case "transcription":
            if let text = envelope.text, envelope.final {
                // Handle final transcription
            }
        case "tts_chunk":
            if let dataString = envelope.data, let data = Data(base64Encoded: dataString) {
                // Handle audio chunk
            }
        default:
            break
        }
    }
}

// MARK: - Supporting Types

public enum ConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case failed(Error)

    public static func == (lhs: ConnectionState, rhs: ConnectionState) -> Bool {
        switch (lhs, rhs) {
        case (.disconnected, .disconnected): return true
        case (.connecting, .connecting): return true
        case (.connected, .connected): return true
        case (.failed(let lhsErr), .failed(let rhsErr)):
            return lhsErr.localizedDescription == rhsErr.localizedDescription
        default: return false
        }
    }

public struct OfflineMessage: Codable, Identifiable, Sendable {
    public let id: UUID
    public let type: OfflineMessageType
    public let payload: Data
    public let timestamp: Date

    public init(type: OfflineMessageType, payload: Data, timestamp: Date = Date()) {
        self.id = UUID()
        self.type = type
        self.payload = payload
        self.timestamp = timestamp
    }
}

public enum OfflineMessageType: String, Codable, Sendable {
    case chat
    case voice
    case command
}

public struct ChatRequest: Codable, Sendable {
    public let message: String
    public let sessionID: String
    public let image: Data?

    public init(message: String, sessionID: String, image: Data? = nil) {
        self.message = message
        self.sessionID = sessionID
        self.image = image
    }
}

public struct ChatEnvelope: Codable, Sendable {
    public let message: ChatRequest
    public init(message: ChatRequest) { self.message = message }
}

public struct ChatRequest: Codable, Sendable {
    public let message: String
    public let sessionID: String
    public let image: Data?

    public init(message: String, sessionID: String, image: Data? = nil) {
        self.message = message
        self.sessionID = sessionID
        self.image = image
    }
}

public struct ChatResponse: Codable, Sendable {
    public let text: String
    public let emotion: Emotion?
    public let mood: Mood?
    public let expression: String?
    public let tools: [ToolEvent]?
    public let saved: SavedMemory?
    public let backend: String?

    public struct Emotion: Codable, Sendable {
        public let label: String
        public let valence: Double
        public let arousal: Double
        public let intensity: Double
        public let cues: [String]
    }

    public struct Mood: Codable, Sendable {
        public let valence: Double
        public let arousal: Double
        public let label: String
        public let expression: String
        public let ageSeconds: Int?
    }

    public struct ToolEvent: Codable, Sendable {
        public let type: String
        public let name: String
        public let args: [String: String]?
        public let result: [String: String]?
    }

    public struct SavedMemory: Codable, Sendable {
        public let saved: Bool
        public let id: UUID?
        public let text: String?
    }
}

public struct VoiceEnvelope: Codable, Sendable {
    public let type: String
    public let payload: VoiceConfigPayload?
    public let text: String?
    public let final: Bool?
    public let data: String?
    public let message: String?
    public let error: String?
}

public struct VoiceConfigPayload: Codable, Sendable {
    public let ttsVoice: String
    public let ttsRate: Float
    public let sttLanguage: String
    public let vadThreshold: Float
}

public struct VoiceEnvelope: Codable, Sendable {
    public let type: String
    public let payload: VoiceMessage?
    public let text: String?
    public let final: Bool?
    public let data: String?
    public let message: String?
    public let error: String?
}

public struct VoiceConfig: Codable, Sendable {
    public let type: String
    public let payload: VoiceConfigPayload
}

public struct VoiceMessage: Codable, Sendable {
    public let type: String
    public let data: String

    public init(type: String, data: String) {
        self.type = type
        self.data = data
    }
}

public struct VoiceConfigPayload: Codable, Sendable {
    public let ttsVoice: String
    public let ttsRate: Float
    public let sttLanguage: String
    public let vadThreshold: Float
}

public struct VoiceResponse: Codable, Sendable {
    public let text: String
    public let confidence: Float?
}

public struct VoiceRESTRequest: Codable, Sendable {
    public let audio: String

    public init(audio: String) {
        self.audio = audio
    }
}

public struct ServerEnvelope: Codable, Sendable {
    public let type: String
    public let text: String?
    public let meta: MetaData?
    public let tools: [ToolEvent]?
    public let saved: SavedMemory?
    public let backend: String?

    public struct MetaData: Codable, Sendable {
        public let emotion: Emotion?
        public let mood: Mood?
        public let expression: String?
        public let emoji: String?
    }
}

public struct VoiceEnvelope: Codable, Sendable {
    public let type: String
    public let payload: VoiceConfigPayload?
    public let text: String?
    public let final: Bool?
    public let data: String?
    public let message: String?
    public let error: String?
}

public struct VoiceConfigPayload: Codable, Sendable {
    public let ttsVoice: String
    public let ttsRate: Float
    public let sttLanguage: String
    public let vadThreshold: Float
}

public struct VoiceMessage: Codable, Sendable {
    public let type: String
    public let data: String

    public init(type: String, data: String) {
        self.type = type
        self.data = data
    }
}

public struct VoiceConfig: Codable, Sendable {
    public let type: String
    public let payload: VoiceConfigPayload
}

public struct VoiceResponse: Codable, Sendable {
    public let text: String
    public let confidence: Float?
}

public struct VoiceRESTRequest: Codable, Sendable {
    public let audio: String

    public init(audio: String) {
        self.audio = audio
    }
}

public struct ServerEnvelope: Codable, Sendable {
    public let type: String
    public let text: String?
    public let meta: MetaData?
    public let tools: [ToolEvent]?
    public let saved: SavedMemory?
    public let backend: String?

    public struct MetaData: Codable, Sendable {
        public let emotion: Emotion?
        public let mood: Mood?
        public let expression: String?
        public let emoji: String?
    }
}

public struct VoiceEnvelope: Codable, Sendable {
    public let type: String
    public let payload: VoiceConfigPayload?
    public let text: String?
    public let final: Bool?
    public let data: String?
    public let message: String?
    public let error: String?
}

public struct VoiceConfigPayload: Codable, Sendable {
    public let ttsVoice: String
    public let ttsRate: Float
    public let sttLanguage: String
    public let vadThreshold: Float
}

public struct VoiceMessage: Codable, Sendable {
    public let type: String
    public let data: String

    public init(type: String, data: String) {
        self.type = type
        self.data = data
    }
}

public struct VoiceConfig: Codable, Sendable {
    public let type: String
    public let payload: VoiceConfigPayload
}

public struct VoiceResponse: Codable, Sendable {
    public let text: String
    public let confidence: Float?
}

public struct VoiceRESTRequest: Codable, Sendable {
    public let audio: String

    public init(audio: String) {
        self.audio = audio
    }
}

public struct ChatResponse: Codable, Sendable {
    public let text: String
    public let emotion: Emotion?
    public let mood: Mood?
    public let expression: String?
    public let tools: [ToolEvent]?
    public let saved: SavedMemory?
    public let backend: String?

    public struct Emotion: Codable, Sendable {
        public let label: String
        public let valence: Double
        public let arousal: Double
        public let intensity: Double
        public let cues: [String]
    }

    public struct Mood: Codable, Sendable {
        public let valence: Double
        public let arousal: Double
        public let label: String
        public let expression: String
        public let ageSeconds: Int?
    }

    public struct ToolEvent: Codable, Sendable {
        public let type: String
        public let name: String
        public let args: [String: String]?
        public let result: [String: String]?
    }

    public struct SavedMemory: Codable, Sendable {
        public let saved: Bool
        public let id: UUID?
        public let text: String?
    }
}

public struct SyncError: LocalizedError, Sendable {
    case connectionTimeout
    case notConnected
    case httpError(Int)
    case maxReconnectAttempts
    case encodingFailed
    case decodingFailed

    public var errorDescription: String? {
        switch self {
        case .connectionTimeout: return "Connection timeout"
        case .notConnected: return "Not connected to server"
        case .httpError(let code): return "HTTP error: \(code)"
        case .maxReconnectAttempts: return "Max reconnection attempts reached"
        case .encodingFailed: return "Failed to encode message"
        case .decodingFailed: return "Failed to decode response"
        }
    }
}