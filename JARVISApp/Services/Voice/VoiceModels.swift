import Foundation
import Speech

public struct VoiceSettings: Codable, Equatable, Sendable {
    public var ttsEngine: TTSEngine = .auto
    public var ttsVoice: String = "hi_IN-priyamvada-medium"
    public var ttsRate: Float = 1.0
    public var sttLanguage: String = "hi-IN"
    public var sttModel: String = "base"
    public var wakeWordEnabled: Bool = true
    public var wakeWordSensitivity: Float = 0.5
    public var wakeWordThreshold: Float = 0.5
    public var autoListen: Bool = true

    public init() {}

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
}

public struct VoiceSettings: Codable, Equatable, Sendable {
    public var ttsEngine: TTSEngine = .auto
    public var ttsVoice: String = "hi_IN-priyamvada-medium"
    public var ttsRate: Float = 1.0
    public var sttLanguage: String = "hi-IN"
    public var sttModel: String = "base"
    public var wakeWordEnabled: Bool = true
    public var wakeWordSensitivity: Float = 0.5
    public var wakeWordThreshold: Float = 0.5
    public var autoListen: Bool = true

    public init() {}
}

public enum VoiceMode: String, Codable, Sendable {
    case idle = "idle"
    case listening = "listening"
    case processing = "processing"
    case speaking = "speaking"
    case error = "error"
}

public enum PermissionStatus: String, Codable, Sendable {
    case unknown
    case notDetermined
    case granted
    case denied
}

public enum VoiceError: LocalizedError, Sendable {
    case permissionDenied
    case piperNotAvailable
    case audioSessionFailed
    case synthesisFailed(String)
    case recognitionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied: return "Microphone or speech recognition permission denied"
        case .piperNotAvailable: return "Piper TTS model not available"
        case .audioSessionFailed: return "Audio session configuration failed"
        case .synthesisFailed(let msg): return "Speech synthesis failed: \(msg)"
        case .recognitionFailed(let msg): return "Speech recognition failed: \(msg)"
        }
    }
}

public struct StreamEvent: Codable, Sendable {
    public let type: String
    public let text: String?
    public let final: Bool?
    public let toolName: String?
    public let arguments: [String: AnyCodable]?
    public let error: String?

    private enum CodingKeys: String, CodingKey {
        case type, text, final, toolName, arguments, error
    }
}

public struct AnyCodable: Codable {
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case let v as Bool: try container.encode(v)
        case let v as Int: try container.encode(v)
        case let v as Double: try container.encode(v)
        case let v as String: try container.encode(v)
        case let v as [String: Any]: try container.encode(AnyCodableDict(v))
        case let v as [Any]: try container.encode(v.map { AnyCodable($0) })
        default: try container.encode("\(value)")
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let v = try? container.decode(Bool.self) { value = v }
        else if let v = try? container.decode(Int.self) { value = v }
        else if let v = try? container.decode(Double.self) { value = v }
        else if let v = try? container.decode(String.self) { value = v }
        else if let v = try? container.decode([String: AnyCodable].self) { value = v.reduce(into: [String: Any]()) { $0[$1.key] = $1.value } }
        else if let v = try? container.decode([AnyCodable].self) { value = v.map { $0.value } }
        else { value = "" }
    }
}

public struct AnyCodableDict: Codable {
    let dict: [String: Any]
    init(_ dict: [String: Any]) { self.dict = dict }
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicCodingKeys.self)
        for (key, value) in dict {
            try container.encode(AnyCodable(value), forKey: DynamicCodingKeys(stringValue: key)!)
        }
    }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKeys.self)
        var result: [String: Any] = [:]
        for key in container.allKeys {
            let value = try container.decode(AnyCodable.self, forKey: key)
            result[key.stringValue] = value.value
        }
        self.dict = result
    }
}

private struct DynamicCodingKeys: CodingKey {
    var stringValue: String
    var intValue: Int?
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

// MARK: - Message Types (for conversation)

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