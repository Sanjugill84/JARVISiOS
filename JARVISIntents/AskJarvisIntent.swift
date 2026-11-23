import Foundation
import AppIntents
import SwiftUI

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

    public init() {}

    public init(question: String, useVoice: Bool = false) {
        self.question = question
        self.useVoice = useVoice
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // This would connect to your JARVIS server
        // For now, return a placeholder response
        let response = await sendToJARVIS(question: question)

        return .result(
            value: response,
            dialog: IntentDialog(stringLiteral: response)
        )
    }

    private func sendToJARVIS(question: String) async -> String {
        // In a real implementation, this would call your JARVIS server
        // For now, return a simulated response
        return "I received your question: \(question). This is a simulated response from JARVIS iOS app."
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

// App Shortcuts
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
    }
}

// App Shortcut Parameter Summary
@available(iOS 17.0, *)
public struct JARVISParameterSummary: ParameterSummaryProvider {
    public static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$question) using \(\.$useVoice ? \"voice\" : \"text\")")
    }
}