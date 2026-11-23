import Foundation
import Combine
import OSLog

@MainActor
public final class ToolRegistry: ObservableObject {
    public static let shared = ToolRegistry()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "ToolRegistry")

    @Published public private(set) var availableTools: [Tool] = []
    @Published public private(set) var enabledTools: Set<String> = []

    private var toolHandlers: [String: ToolHandler] = [:]
    private var toolSchemas: [String: ToolSchema] = [:]

    private init() {
        registerBuiltInTools()
    }

    // MARK: - Tool Registration

    private func registerBuiltInTools() {
        // System Tools
        registerTool(Tool(
            name: "get_current_time",
            description: "Get the current date and time",
            parameters: ToolParameters(properties: [:], required: [])
        ) { _ in
            let formatter = DateFormatter()
            formatter.dateStyle = .full
            formatter.timeStyle = .short
            return ToolResult.success("Current time: \(DateFormatter.localizedString(from: Date(), dateStyle: .full, timeStyle: .short))")
        })

        registerTool(Tool(
            name: "get_weather",
            description: "Get weather information for a location",
            parameters: ToolParameters(properties: [
                "location": ToolProperty(type: "string", description: "City name or coordinates"),
                "units": ToolProperty(type: "string", description: "metric or imperial", enum: ["metric", "imperial"])
            ], required: ["location"])
        ) { params in
            let location = params["location"] as? String ?? ""
            let units = params["units"] as? String ?? "metric"
            // In production, call weather API
            return ToolResult.success("Weather for \(location): Sunny, 22°C (simulated)")
        })

        registerTool(Tool(
            name: "set_reminder",
            description: "Set a reminder for a specific time",
            parameters: ToolParameters(properties: [
                "text": ToolProperty(type: "string", description: "Reminder text"),
                "when": ToolProperty(type: "string", description: "ISO8601 datetime or relative like 'in 30 minutes'")
            ], required: ["text", "when"])
        ) { params in
            let text = params["text"] as? String ?? ""
            let when = params["when"] as? String ?? ""
            // In production, schedule notification
            return ToolResult.success("Reminder set: '\(text)' for \(when)")
        })

        registerTool(Tool(
            name: "send_message",
            description: "Send a message to a contact",
            parameters: ToolParameters(properties: [
                "contact": ToolProperty(type: "string", description: "Contact name or phone number"),
                "message": ToolProperty(type: "string", description: "Message content"),
                "platform": ToolProperty(type: "string", description: "iMessage, WhatsApp, Telegram, etc.", enum: ["iMessage", "WhatsApp", "Telegram", "Signal"])
            ], required: ["contact", "message"])
        ) { params in
            let contact = params["contact"] as? String ?? ""
            let message = params["message"] as? String ?? ""
            let platform = params["platform"] as? String ?? "iMessage"
            return ToolResult.success("Message sent to \(contact) via \(platform): \(message)")
        })

        registerTool(Tool(
            name: "get_location",
            description: "Get current device location",
            parameters: ToolParameters(properties: [:], required: [])
        ) { _ in
            // In production, use LocationManager
            return ToolResult.success("Location: 28.6139° N, 77.2090° E (New Delhi, simulated)")
        })

        registerTool(Tool(
            name: "take_photo",
            description: "Take a photo with the camera",
            parameters: ToolParameters(properties: [
                "camera": ToolProperty(type: "string", description: "front or back", enum: ["front", "back"])
            ], required: [])
        ) { params in
            let camera = params["camera"] as? String ?? "back"
            return ToolResult.success("Photo taken with \(camera) camera (simulated)")
        })

        registerTool(Tool(
            name: "search_web",
            description: "Search the web for information",
            parameters: ToolParameters(properties: [
                "query": ToolProperty(type: "string", description: "Search query"),
                "max_results": ToolProperty(type: "integer", description: "Maximum results to return", default: 5)
            ], required: ["query"])
        ) { params in
            let query = params["query"] as? String ?? ""
            let maxResults = params["max_results"] as? Int ?? 5
            return ToolResult.success("Search results for '\(query)' (top \(maxResults)): [Simulated results]")
        })

        registerTool(Tool(
            name: "calculate",
            description: "Perform mathematical calculations",
            parameters: ToolParameters(properties: [
                "expression": ToolProperty(type: "string", description: "Mathematical expression to evaluate")
            ], required: ["expression"])
        ) { params in
            let expression = params["expression"] as? String ?? ""
            // In production, use expression evaluator
            return ToolResult.success("Result of '\(expression)': 42 (simulated)")
        })

        registerTool(Tool(
            name: "get_system_info",
            description: "Get device system information",
            parameters: ToolParameters(properties: [
                "detail": ToolProperty(type: "string", description: "battery, storage, network, cpu, memory, or all", enum: ["battery", "storage", "network", "cpu", "memory", "all"])
            ], required: ["detail"])
        ) { params in
            let detail = params["detail"] as? String ?? "all"
            return ToolResult.success("System info (\(detail)): Battery 85%, Storage 120GB free, WiFi connected (simulated)")
        })

        registerTool(Tool(
            name: "control_smart_home",
            description: "Control smart home devices",
            parameters: ToolParameters(properties: [
                "device": ToolProperty(type: "string", description: "Device name or ID"),
                "action": ToolProperty(type: "string", description: "turn_on, turn_off, set_brightness, set_temperature", enum: ["turn_on", "turn_off", "set_brightness", "set_temperature"]),
                "value": ToolProperty(type: "number", description: "Brightness (0-100) or temperature")
            ], required: ["device", "action"])
        ) { params in
            let device = params["device"] as? String ?? ""
            let action = params["action"] as? String ?? ""
            let value = params["value"] as? Double
            return ToolResult.success("Smart home: \(action) \(device)\(value != nil ? " to \(value!)" : "") (simulated)")
        })

        registerTool(Tool(
            name: "create_calendar_event",
            description: "Create a calendar event",
            parameters: ToolParameters(properties: [
                "title": ToolProperty(type: "string", description: "Event title"),
                "start_time": ToolProperty(type: "string", description: "ISO8601 start time"),
                "end_time": ToolProperty(type: "string", description: "ISO8601 end time"),
                "location": ToolProperty(type: "string", description: "Event location"),
                "notes": ToolProperty(type: "string", description: "Additional notes")
            ], required: ["title", "start_time", "end_time"])
        ) { params in
            let title = params["title"] as? String ?? ""
            let start = params["start_time"] as? String ?? ""
            let end = params["end_time"] as? String ?? ""
            return ToolResult.success("Calendar event created: '\(title)' from \(start) to \(end)")
        })

        registerTool(Tool(
            name: "get_contacts",
            description: "Search contacts",
            parameters: ToolParameters(properties: [
                "query": ToolProperty(type: "string", description: "Search query"),
                "limit": ToolProperty(type: "integer", description: "Max results", default: 10)
            ], required: ["query"])
        ) { params in
            let query = params["query"] as? String ?? ""
            return ToolResult.success("Contacts matching '\(query)': [Simulated contacts]")
        })

        registerTool(Tool(
            name: "play_media",
            description: "Play music or media",
            parameters: ToolParameters(properties: [
                "query": ToolProperty(type: "string", description: "Song, artist, or playlist"),
                "service": ToolProperty(type: "string", description: "Apple Music, Spotify, YouTube", enum: ["Apple Music", "Spotify", "YouTube", "Local"])
            ], required: ["query"])
        ) { params in
            let query = params["query"] as? String ?? ""
            let service = params["service"] as? String ?? "Apple Music"
            return ToolResult.success("Playing '\(query)' on \(service) (simulated)")
        })

        logger.info("Registered \(availableTools.count) built-in tools")
    }

    // MARK: - Public API

    public func registerTool(_ tool: Tool, handler: @escaping ToolHandler) {
        availableTools.append(tool)
        toolHandlers[tool.name] = handler
        toolSchemas[tool.name] = tool.schema
        enabledTools.insert(tool.name)
        logger.debug("Registered tool: \(tool.name)")
    }

    public func unregisterTool(_ name: String) {
        availableTools.removeAll { $0.name == name }
        toolHandlers.removeValue(forKey: name)
        toolSchemas.removeValue(forKey: name)
        enabledTools.remove(name)
    }

    public func enableTool(_ name: String) {
        enabledTools.insert(name)
    }

    public func disableTool(_ name: String) {
        enabledTools.remove(name)
    }

    public func getEnabledTools() -> [Tool] {
        availableTools.filter { enabledTools.contains($0.name) }
    }

    public func getToolSchemas() -> [ToolSchema] {
        enabledTools.compactMap { toolSchemas[$0] }
    }

    // MARK: - Tool Execution

    public func executeTool(_ name: String, arguments: [String: Any]) async throws -> ToolResult {
        guard enabledTools.contains(name) else {
            throw ToolError.toolDisabled(name)
        }

        guard let handler = toolHandlers[name] else {
            throw ToolError.toolNotFound(name)
        }

        logger.info("Executing tool: \(name)")

        do {
            let result = try await handler(arguments)
            logger.info("Tool \(name) completed successfully")
            return result
        } catch {
            logger.error("Tool \(name) failed: \(error)")
            throw ToolError.executionFailed(name, error.localizedDescription)
        }
    }

    public func executeTools(_ calls: [ToolCall]) async -> [ToolResult] {
        await withTaskGroup(of: (Int, ToolResult).self) { group in
            for (index, call) in calls.enumerated() {
                group.addTask {
                    do {
                        let result = try await self.executeTool(call.name, arguments: call.arguments)
                        return (index, result)
                    } catch {
                        return (index, ToolResult.error("Execution failed: \(error.localizedDescription)"))
                    }
                }
            }

            var results = Array<ToolResult?>(repeating: nil, count: calls.count)
            for await (index, result) in group {
                results[index] = result
            }
            return results.compactMap { $0 }
        }
    }

    // MARK: - Tool Definitions for LLM

    public func getToolDefinitionsForLLM() -> [[String: Any]] {
        return getEnabledTools().map { tool in
            [
                "type": "function",
                "function": [
                    "name": tool.name,
                    "description": tool.description,
                    "parameters": tool.schema.parameters.toDictionary()
                ]
            ]
        }
    }
}

// MARK: - Tool Models

public struct Tool: Identifiable, Codable, Sendable {
    public let id = UUID()
    public let name: String
    public let description: String
    public let parameters: ToolParameters

    public var schema: ToolSchema {
        ToolSchema(name: name, description: description, parameters: parameters)
    }

    public init(name: String, description: String, parameters: ToolParameters) {
        self.name = name
        self.description = description
        self.parameters = parameters
    }
}

public typealias ToolHandler = @Sendable ([String: Any]) async throws -> ToolResult

public struct ToolResult: Codable, Sendable {
    public let success: Bool
    public let data: String?
    public let error: String?

    public static func success(_ data: String) -> ToolResult {
        ToolResult(success: true, data: data, error: nil)
    }

    public static func error(_ error: String) -> ToolResult {
        ToolResult(success: false, data: nil, error: error)
    }
}

public struct ToolCall: Codable, Sendable {
    public let id: String
    public let name: String
    public let arguments: [String: Any]

    private enum CodingKeys: String, CodingKey {
        case id, name, arguments
    }

    public init(id: String = UUID().uuidString, name: String, arguments: [String: Any]) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        var argsContainer = encoder.container(keyedBy: DynamicCodingKeys.self)
        for (key, value) in arguments {
            let key = DynamicCodingKeys(stringValue: key)!
            try argsContainer.encode(AnyCodable(value), forKey: key)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        let argsContainer = try decoder.container(keyedBy: DynamicCodingKeys.self)
        var arguments: [String: Any] = [:]
        for key in argsContainer.allKeys {
            let value = try argsContainer.decode(AnyCodable.self, forKey: key)
            arguments[key.stringValue] = value.value
        }
        self.arguments = arguments
    }
}

private struct DynamicCodingKeys: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

private struct AnyCodable: Codable {
    let value: Any

    init(_ value: Any) { self.value = value }

    func encode(to encoder: Encoder) throws {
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

    init(from decoder: Decoder) throws {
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

private struct AnyCodableDict: Codable {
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

public struct ToolSchema: Codable, Sendable {
    public let name: String
    public let description: String
    public let parameters: ToolParameters
}

public struct ToolParameters: Codable, Sendable {
    public let type: String = "object"
    public let properties: [String: ToolProperty]
    public let required: [String]

    public init(properties: [String: ToolProperty] = [:], required: [String] = []) {
        self.properties = properties
        self.required = required
    }

    func toDictionary() -> [String: Any] {
        var dict: [String: Any] = [
            "type": type,
            "properties": [:],
            "required": required
        ]
        var props: [String: Any] = [:]
        for (key, prop) in properties {
            props[key] = prop.toDictionary()
        }
        dict["properties"] = props
        return dict
    }
}

public struct ToolProperty: Codable, Sendable {
    public let type: String
    public let description: String
    public let enumValues: [String]?
    public let defaultValue: AnyCodable?

    public init(type: String, description: String, enumValues: [String]? = nil, defaultValue: Any? = nil) {
        self.type = type
        self.description = description
        self.enumValues = enumValues
        self.defaultValue = defaultValue.map { AnyCodable($0) }
    }

    func toDictionary() -> [String: Any] {
        var dict: [String: Any] = ["type": type, "description": description]
        if let enumValues = enumValues { dict["enum"] = enumValues }
        if let defaultValue = defaultValue { dict["default"] = defaultValue.value }
        return dict
    }
}

// MARK: - Errors

public enum ToolError: LocalizedError, Sendable {
    case toolNotFound(String)
    case toolDisabled(String)
    case executionFailed(String, String)
    case invalidArguments(String)
    case timeout

    public var errorDescription: String? {
        switch self {
        case .toolNotFound(let name): return "Tool not found: \(name)"
        case .toolDisabled(let name): return "Tool disabled: \(name)"
        case .executionFailed(let name, let msg): return "Tool '\(name)' failed: \(msg)"
        case .invalidArguments(let msg): return "Invalid arguments: \(msg)"
        case .timeout: return "Tool execution timed out"
        }
    }
}