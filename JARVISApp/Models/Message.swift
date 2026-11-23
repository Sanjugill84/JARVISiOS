import Foundation

public struct Message: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let role: Role
    public let content: String
    public let timestamp: Date
    public let toolCalls: [ToolCall]?
    public let metadata: Metadata?

    public init(
        id: UUID = UUID(),
        role: Role,
        content: String,
        timestamp: Date = Date(),
        toolCalls: [ToolCall]? = nil,
        metadata: Metadata? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.toolCalls = toolCalls
        self.metadata = metadata
    }
}

public enum Role: String, Codable, Sendable {
    case system
    case user
    case assistant
    case tool
}

public struct ToolCall: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let arguments: String
    public let result: String?

    public init(id: String, name: String, arguments: String, result: String? = nil) {
        self.id = id
        self.name = name
        self.arguments = arguments
        self.result = result
    }
}

public struct Metadata: Codable, Equatable, Sendable {
    public let emotion: String?
    public let mood: Mood?
    public let toolsUsed: [String]?
    public let processingTime: TimeInterval?
    public let model: String?

    public init(
        emotion: String? = nil,
        mood: Mood? = nil,
        toolsUsed: [String]? = nil,
        processingTime: TimeInterval? = nil,
        model: String? = nil
    ) {
        self.emotion = emotion
        self.mood = mood
        self.toolsUsed = toolsUsed
        self.processingTime = processingTime
        self.model = model
    }
}

public struct Mood: Codable, Equatable, Sendable {
    public let label: String
    public let valence: Double
    public let arousal: Double
    public let expression: String?

    public init(label: String, valence: Double, arousal: Double, expression: String? = nil) {
        self.label = label
        self.valence = valence
        self.arousal = arousal
        self.expression = expression
    }
}

public struct VoiceSession: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let startTime: Date
    public var endTime: Date?
    public var messages: [Message]
    public var isActive: Bool

    public init(id: UUID = UUID(), startTime: Date = Date()) {
        self.id = id
        self.startTime = startTime
        self.messages = []
        self.isActive = true
    }

    public mutating func end() {
        self.endTime = Date()
        self.isActive = false
    }

    public mutating func addMessage(_ message: Message) {
        messages.append(message)
    }
}

public struct VoiceSettings: Codable, Equatable, Sendable {
    public var ttsEngine: TTSEngine
    public var ttsVoice: String
    public var ttsRate: Float
    public var sttLanguage: String
    public var sttModel: String
    public var wakeWordEnabled: Bool
    public var wakeWordSensitivity: Float
    public var wakeWordThreshold: Float
    public var autoListen: Bool

    public init(
        ttsEngine: TTSEngine = .piper,
        ttsVoice: String = "hi_IN-priyamvada-medium",
        ttsRate: Float = 1.0,
        sttLanguage: String = "hi-IN",
        sttModel: String = "base",
        wakeWordEnabled: Bool = true,
        wakeWordSensitivity: Float = 0.5,
        wakeWordThreshold: Float = 0.5,
        autoListen: Bool = true
    ) {
        self.ttsEngine = ttsEngine
        self.ttsVoice = ttsVoice
        self.ttsRate = ttsRate
        self.sttLanguage = sttLanguage
        self.sttModel = sttModel
        self.wakeWordEnabled = wakeWordEnabled
        self.wakeWordSensitivity = wakeWordSensitivity
        self.wakeWordThreshold = wakeWordThreshold
        self.autoListen = autoListen
    }
}

public enum TTSEngine: String, Codable, CaseIterable, Sendable {
    case piper = "piper"
    case system = "system"
    case auto = "auto"

    public var displayName: String {
        switch self {
        case .piper: return "Piper (Neural, Offline)"
        case .system: return "System Voice"
        case .auto: return "Auto (Best Available)"
        }
    }
}