import Foundation
import AppIntents
import SwiftUI
import OSLog

@available(iOS 17.0, *)
public struct AskJarvisIntent: AppIntent {
    public static var title: LocalizedStringResource = "Ask JARVIS"
    public static var description = IntentDescription("Ask JARVIS a question or give a command")
    public static var openAppWhenRun: Bool = true
    public static var suggestedInvocationPhrase: String = "Ask JARVIS"

    @Parameter(title: "Question", description: "What you want to ask JARVIS")
    public var question: String

    @Parameter(title: "Use Voice", description: "Whether to use voice input", default: false)
    public var useVoice: Bool

    @Parameter(title: "Use Local LLM", description: "Use local model instead of server", default: false)
    public var useLocalLLM: Bool

    public init() {}

    public init(question: String, useVoice: Bool = false, useLocalLLM: Bool = false) {
        self.question = question
        self.useVoice = useVoice
        self.useLocalLLM = useLocalLLM
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let response = await sendToJARVIS(question: question, useLocal: useLocalLLM)

        return .result(
            value: response,
            dialog: IntentDialog(stringLiteral: response)
        )
    }

    private func sendToJARVIS(question: String, useLocal: Bool) async -> String {
        // In production, this would call the JARVIS server or local LLM
        if useLocal {
            return await queryLocalLLM(question)
        } else {
            return await queryServer(question)
        }
    }

    private func queryLocalLLM(_ question: String) async -> String {
        // Call local LLM via LocalLLM service
        return "Local LLM response for: \(question)"
    }

    private func queryServer(_ question: String) async -> String {
        // Call JARVIS server
        return "Server response for: \(question)"
    }
}

@available(iOS 17.0, *)
public struct AskJarvisAboutIntent: AppIntent {
    public static var title: LocalizedStringResource = "Ask JARVIS About"
    public static var description = IntentDescription("Ask JARVIS about a specific topic")
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "Topic", description: "What topic to ask about")
    public var topic: String

    @Parameter(title: "Detail Level", description: "How detailed should the response be")
    public var detailLevel: DetailLevel

    public init() {}

    public init(topic: String, detailLevel: DetailLevel = .normal) {
        self.topic = topic
        self.detailLevel = detailLevel
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let prompt = "Tell me about \(topic) with \(detailLevel.rawValue) detail."
        let response = await sendToJARVIS(question: prompt)

        return .result(
            value: response,
            dialog: IntentDialog(stringLiteral: response)
        )
    }

    private func sendToJARVIS(question: String) async -> String {
        return "I'll tell you about \(topic) with \(detailLevel.rawValue) detail. This is a simulated response."
    }
}

@available(iOS 17.0, *)
public enum DetailLevel: String, AppEnum {
    case brief = "brief"
    case normal = "normal"
    case detailed = "detailed"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Detail Level"
    public static var caseDisplayRepresentations: [DetailLevel: DisplayRepresentation] = [
        .brief: "Brief",
        .normal: "Normal",
        .detailed: "Detailed"
    ]
}

@available(iOS 17.0, *)
public struct ControlJarvisIntent: AppIntent {
    public static var title: LocalizedStringResource = "Control JARVIS"
    public static var description = IntentDescription("Control JARVIS settings or actions")
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "Action", description: "What action to perform")
    public var action: JarvisAction

    @Parameter(title: "Value", description: "Optional value for the action", default: "")
    public var value: String

    public init() {}

    public init(action: JarvisAction, value: String = "") {
        self.action = action
        self.value = value
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let response = await executeAction(action, value: value)

        return .result(
            value: response,
            dialog: IntentDialog(stringLiteral: response)
        )
    }

    private func executeAction(_ action: JarvisAction, value: String) async -> String {
        switch action {
        case .setVoice:
            return "Voice changed to \(value)"
        case .setRate:
            return "Speech rate set to \(value)"
        case .toggleWakeWord:
            return "Wake word \(value.isEmpty ? "toggled" : value)"
        case .setModel:
            return "Model changed to \(value)"
        case .takePhoto:
            return "Photo captured"
        case .startRecording:
            return "Recording started"
        case .stopRecording:
            return "Recording stopped"
        case .getLocation:
            return "Current location retrieved"
        case .getBattery:
            return "Battery level: 85%"
        case .getSystemInfo:
            return "System info retrieved"
        }
    }
}

@available(iOS 17.0, *)
public enum JarvisAction: String, AppEnum {
    case setVoice = "setVoice"
    case setRate = "setRate"
    case toggleWakeWord = "toggleWakeWord"
    case setModel = "setModel"
    case takePhoto = "takePhoto"
    case startRecording = "startRecording"
    case stopRecording = "stopRecording"
    case getLocation = "getLocation"
    case getBattery = "getBattery"
    case getSystemInfo = "getSystemInfo"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
    public static var caseDisplayRepresentations: [JarvisAction: DisplayRepresentation] = [
        .setVoice: "Set Voice",
        .setRate: "Set Speech Rate",
        .toggleWakeWord: "Toggle Wake Word",
        .setModel: "Set Model",
        .takePhoto: "Take Photo",
        .startRecording: "Start Recording",
        .stopRecording: "Stop Recording",
        .getLocation: "Get Location",
        .getBattery: "Get Battery Level",
        .getSystemInfo: "Get System Info"
    ]
}

@available(iOS 17.0, *)
public struct JarvisQueryIntent: AppIntent {
    public static var title: LocalizedStringResource = "Query JARVIS"
    public static var description = IntentDescription("Query JARVIS for information or action")
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "Query", description: "Your query for JARVIS")
    public var query: String

    @Parameter(title: "Use Local LLM", description: "Use local model instead of server", default: false)
    public var useLocalLLM: Bool

    public init() {}

    public init(query: String, useLocalLLM: Bool = false) {
        self.query = query
        self.useLocalLLM = useLocalLLM
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let response = await queryJARVIS(query: query, useLocal: useLocalLLM)

        return .result(
            value: response,
            dialog: IntentDialog(stringLiteral: response)
        )
    }

    private func queryJARVIS(query: String, useLocal: Bool) async -> String {
        if useLocal {
            return "Local LLM response for: \(query)"
        } else {
            return "Server response for: \(query)"
        }
    }
}

@available(iOS 17.0, *)
public struct CreateReminderIntent: AppIntent {
    public static var title: LocalizedStringResource = "Create Reminder"
    public static var description = IntentDescription("Create a reminder with JARVIS")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Reminder Text", description: "What to remind about")
    public var text: String

    @Parameter(title: "When", description: "When to remind (e.g., 'in 30 minutes', 'tomorrow 9am')")
    public var when: String

    public init() {}

    public init(text: String, when: String) {
        self.text = text
        self.when = when
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // In production, call reminder API
        return .result(
            value: "Reminder set: '\(text)' for \(when)",
            dialog: "Reminder set for \(when): \(text)"
        )
    }
}

@available(iOS 17.0, *)
public struct SendMessageIntent: AppIntent {
    public static var title: LocalizedStringResource = "Send Message"
    public static var description = IntentDescription("Send a message via JARVIS")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Contact", description: "Contact name or phone number")
    public var contact: String

    @Parameter(title: "Message", description: "Message to send")
    public var message: String

    @Parameter(title: "Platform", description: "Messaging platform")
    public var platform: MessagePlatform

    public init() {}

    public init(contact: String, message: String, platform: MessagePlatform = .iMessage) {
        self.contact = contact
        self.message = message
        self.platform = platform
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        return .result(
            value: "Message sent to \(contact) via \(platform.rawValue)",
            dialog: "Message sent to \(contact) via \(platform.rawValue)"
        )
    }
}

@available(iOS 17.0, *)
public enum MessagePlatform: String, AppEnum {
    case iMessage = "iMessage"
    case whatsApp = "WhatsApp"
    case telegram = "Telegram"
    case signal = "Signal"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Platform"
    public static var caseDisplayRepresentations: [MessagePlatform: DisplayRepresentation] = [
        .iMessage: "iMessage",
        .whatsApp: "WhatsApp",
        .telegram: "Telegram",
        .signal: "Signal"
    ]
}

@available(iOS 17.0, *)
public struct SetReminderIntent: AppIntent {
    public static var title: LocalizedStringResource = "Set Reminder"
    public static var description = IntentDescription("Set a reminder with JARVIS")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Reminder Text", description: "What to remind about")
    public var text: String

    @Parameter(title: "When", description: "When to remind (e.g., 'in 30 minutes', 'tomorrow 9am')")
    public var when: String

    public init() {}

    public init(text: String, when: String) {
        self.text = text
        self.when = when
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        return .result(
            value: "Reminder set: '\(text)' for \(when)",
            dialog: "Reminder set for \(when): \(text)"
        )
    }
}

@available(iOS 17.0, *)
public struct GetWeatherIntent: AppIntent {
    public static var title: LocalizedStringResource = "Get Weather"
    public static var description = IntentDescription("Get weather information")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Location", description: "City name or coordinates")
    public var location: String

    public init() {}

    public init(location: String) {
        self.location = location
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        return .result(
            value: "Weather for \(location): Sunny, 22°C",
            dialog: "It's sunny and 22 degrees in \(location)"
        )
    }
}

@available(iOS 17.0, *)
public struct JARVISQueryIntent: AppIntent {
    public static var title: LocalizedStringResource = "Query JARVIS"
    public static var description = IntentDescription("Query JARVIS for information or action")
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "Query", description: "Your query for JARVIS")
    public var query: String

    @Parameter(title: "Use Local LLM", description: "Use local model instead of server", default: false)
    public var useLocalLLM: Bool

    public init() {}

    public init(query: String, useLocalLLM: Bool = false) {
        self.query = query
        self.useLocalLLM = useLocalLLM
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let response = await queryJARVIS(query: query, useLocal: useLocalLLM)

        return .result(
            value: response,
            dialog: IntentDialog(stringLiteral: response)
        )
    }

    private func queryJARVIS(query: String, useLocal: Bool) async -> String {
        if useLocal {
            return "Local LLM response for: \(query)"
        } else {
            return "Server response for: \(query)"
        }
    }
}

@available(iOS 17.0, *)
public struct ControlSmartHomeIntent: AppIntent {
    public static var title: LocalizedStringResource = "Control Smart Home"
    public static var description = IntentDescription("Control smart home devices")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Device", description: "Device name or ID")
    public var device: String

    @Parameter(title: "Action", description: "Action to perform")
    public var action: SmartHomeAction

    @Parameter(title: "Value", description: "Brightness (0-100) or temperature", default: 0)
    public var value: Int

    public init() {}

    public init(device: String, action: SmartHomeAction, value: Int = 0) {
        self.device = device
        self.action = action
        self.value = value
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let response = "Smart home: \(action.rawValue) \(device)\(value > 0 ? " to \(value)" : "")"
        return .result(
            value: response,
            dialog: IntentDialog(stringLiteral: response)
        )
    }
}

@available(iOS 17.0, *)
public enum SmartHomeAction: String, AppEnum {
    case turnOn = "turn_on"
    case turnOff = "turn_off"
    case setBrightness = "set_brightness"
    case setTemperature = "set_temperature"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Action"
    public static var caseDisplayRepresentations: [SmartHomeAction: DisplayRepresentation] = [
        .turnOn: "Turn On",
        .turnOff: "Turn Off",
        .setBrightness: "Set Brightness",
        .setTemperature: "Set Temperature"
    ]
}

@available(iOS 17.0, *)
public struct CreateCalendarEventIntent: AppIntent {
    public static var title: LocalizedStringResource = "Create Calendar Event"
    public static var description = IntentDescription("Create a calendar event")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Title", description: "Event title")
    public var title: String

    @Parameter(title: "Start Time", description: "ISO8601 start time")
    public var startTime: String

    @Parameter(title: "End Time", description: "ISO8601 end time")
    public var endTime: String

    @Parameter(title: "Location", description: "Event location", default: "")
    public var location: String

    public init() {}

    public init(title: String, startTime: String, endTime: String, location: String = "") {
        self.title = title
        self.startTime = startTime
        self.endTime = endTime
        self.location = location
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        return .result(
            value: "Calendar event created: '\(title)' from \(startTime) to \(endTime)",
            dialog: "Calendar event created: \(title)"
        )
    }
}

@available(iOS 17.0, *)
public struct GetWeatherIntent: AppIntent {
    public static var title: LocalizedStringResource = "Get Weather"
    public static var description = IntentDescription("Get weather information")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Location", description: "City name or coordinates")
    public var location: String

    public init() {}

    public init(location: String) {
        self.location = location
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        return .result(
            value: "Weather for \(location): Sunny, 22°C",
            dialog: "It's sunny and 22 degrees in \(location)"
        )
    }
}

@available(iOS 17.0, *)
public struct CreateCalendarEventIntent: AppIntent {
    public static var title: LocalizedStringResource = "Create Calendar Event"
    public static var description = IntentDescription("Create a calendar event")
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "Title", description: "Event title")
    public var title: String

    @Parameter(title: "Start Time", description: "ISO8601 start time")
    public var startTime: String

    @Parameter(title: "End Time", description: "ISO8601 end time")
    public var endTime: String

    @Parameter(title: "Location", description: "Event location", default: "")
    public var location: String

    public init() {}

    public init(title: String, startTime: String, endTime: String, location: String = "") {
        self.title = title
        self.startTime = startTime
        self.endTime = endTime
        self.location = location
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        return .result(
            value: "Calendar event created: '\(title)' from \(startTime) to \(endTime)",
            dialog: "Calendar event created: \(title)"
        )
    }
}

// App Shortcuts Provider
@available(iOS 17.0, *)
public struct JARVISShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskJarvisIntent(),
            phrases: [
                "Ask \(.applicationName) about \(.parameter.question)",
                "Ask \(.applicationName) \(.parameter.question)",
                "Hey \(.applicationName), \(.parameter.question)"
            ],
            shortTitle: "Ask JARVIS",
            systemImageName: "mic.fill"
        )

        AppShortcut(
            intent: AskJarvisAboutIntent(),
            phrases: [
                "Ask \(.applicationName) about \(.parameter.topic)",
                "\(.applicationName), tell me about \(.parameter.topic)"
            ],
            shortTitle: "Ask About Topic",
            systemImageName: "book.fill"
        )

        AppShortcut(
            intent: ControlJarvisIntent(),
            phrases: [
                "\(.applicationName) \(.parameter.action) \(.parameter.value)",
                "Tell \(.applicationName) to \(.parameter.action)"
            ],
            shortTitle: "Control JARVIS",
            systemImageName: "slider.horizontal.3"
        )

        AppShortcut(
            intent: JarvisQueryIntent(),
            phrases: [
                "Ask \(.applicationName) \(.parameter.query)",
                "Query \(.applicationName) \(.parameter.query)"
            ],
            shortTitle: "Query JARVIS",
            systemImageName: "magnifyingglass"
        )

        AppShortcut(
            intent: CreateReminderIntent(),
            phrases: [
                "\(.applicationName) remind me \(.parameter.text) \(.parameter.when)",
                "Remind me \(.parameter.text) \(.parameter.when)"
            ],
            shortTitle: "Set Reminder",
            systemImageName: "bell.fill"
        )

        AppShortcut(
            intent: SendMessageIntent(),
            phrases: [
                "\(.applicationName) message \(.parameter.contact) \(.parameter.message)",
                "Send \(.parameter.message) to \(.parameter.contact) via \(.parameter.platform)"
            ],
            shortTitle: "Send Message",
            systemImageName: "message.fill"
        )

        AppShortcut(
            intent: GetWeatherIntent(),
            phrases: [
                "\(.applicationName) weather in \(.parameter.location)",
                "What's the weather in \(.parameter.location)"
            ],
            shortTitle: "Weather",
            systemImageName: "cloud.sun.fill"
        )

        AppShortcut(
            intent: CreateCalendarEventIntent(),
            phrases: [
                "\(.applicationName) schedule \(.parameter.title) at \(.parameter.startTime)",
                "Create event \(.parameter.title) for \(.parameter.startTime)"
            ],
            shortTitle: "Create Event",
            systemImageName: "calendar.badge.plus"
        )

        AppShortcut(
            intent: ControlSmartHomeIntent(),
            phrases: [
                "\(.applicationName) \(.parameter.action) \(.parameter.device)",
                "\(.applicationName) turn \(.parameter.action) the \(.parameter.device)"
            ],
            shortTitle: "Smart Home",
            systemImageName: "house.fill"
        )

        AppShortcut(
            intent: CreateCalendarEventIntent(),
            phrases: [
                "\(.applicationName) schedule \(.parameter.title) at \(.parameter.startTime)",
                "Create event \(.parameter.title) for \(.parameter.startTime)"
            ],
            shortTitle: "Create Event",
            systemImageName: "calendar.badge.plus"
        )
    }
}

@available(iOS 17.0, *)
public struct JARVISParameterSummary: ParameterSummaryProvider {
    public static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$question) using \(\.$useVoice ? \"voice\" : \"text\")")
    }
}