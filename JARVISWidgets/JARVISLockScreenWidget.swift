import Foundation
import WidgetKit
import SwiftUI
import OSLog

// MARK: - Lock Screen Widget

public struct JARVISLockScreenWidget: Widget {
    public let kind = "com.jarvis.ios.lockscreen"

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            LockScreenWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS")
        .description("Quick access to JARVIS voice assistant")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Provider

private struct Provider: TimelineProvider {
    public func placeholder(in context: Context) -> SimpleEntry {
        SimpleEntry(date: Date(), status: .idle, transcription: "", tokenCount: 0)
    }

    public func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> Void) {
        let entry = SimpleEntry(
            date: Date(),
            status: .idle,
            transcription: "Tap to activate",
            tokenCount: 0
        )
        completion(entry)
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<SimpleEntry>) -> Void) {
        let currentDate = Date()
        let entry = SimpleEntry(
            date: currentDate,
            status: .idle,
            transcription: "Tap to activate JARVIS",
            tokenCount: 0
        )

        let timeline = Timeline(entries: [entry], policy: .after(currentDate.addingTimeInterval(3600)))
        completion(timeline)
    }
}

// MARK: - Entry

public struct SimpleEntry: TimelineEntry {
    public let date: Date
    public let status: VoiceStatus
    public let transcription: String
    public let tokenCount: Int
}

// MARK: - Widget Views

public struct LockScreenWidgetView: View {
    var entry: SimpleEntry

    @Environment(\.widgetFamily) var family

    public var body: some View {
        switch family {
        case .accessoryCircular:
            CircularView(entry: entry)
        case .accessoryRectangular:
            RectangularView(entry: entry)
        case .accessoryInline:
            InlineView(entry: entry)
        default:
            CircularView(entry: entry)
        }
    }
}

// MARK: - Views

private struct CircularView: View {
    let entry: SimpleEntry

    var body: some View {
        ZStack {
            Circle()
                .fill(entry.status.color.opacity(0.2))

            Image(systemName: entry.status.icon)
                .font(.title2)
                .foregroundStyle(entry.status.color)
                .symbolEffect(entry.status.symbolEffect, options: .repeating)
        }
    }
}

private struct RectangularView: View {
    let entry: SimpleEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: entry.status.icon)
                    .foregroundStyle(entry.status.color)
                Text("JARVIS")
                    .font(.headline)
                    .fontWeight(.semibold)
                Spacer()
                if entry.tokenCount > 0 {
                    Text("\(entry.tokenCount) tok/s")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Text(entry.transcription.isEmpty ? "Tap to activate JARVIS" : entry.transcription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
}

private struct InlineView: View {
    let entry: SimpleEntry

    var body: some View {
        Label {
            Text(entry.transcription.isEmpty ? "Activate JARVIS" : entry.transcription)
        } icon: {
            Image(systemName: entry.status.icon)
                .foregroundStyle(entry.status.color)
                .symbolEffect(entry.status.symbolEffect, options: .repeating)
        }
    }
}

// MARK: - Status Extension

extension VoiceStatus {
    var displayName: String {
        switch self {
        case .idle: return "Idle"
        case .listening: return "Listening"
        case .processing: return "Processing"
        case .speaking: return "Speaking"
        case .completed: return "Completed"
        case .error: return "Error"
        }
    }

    var icon: String {
        switch self {
        case .idle: return "waveform.circle"
        case .listening: return "mic.circle.fill"
        case .processing: return "brain.head.profile"
        case .speaking: return "speaker.wave.3.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .idle: return .gray
        case .listening: return .cyan
        case .processing: return .purple
        case .speaking: return .green
        case .completed: return .green
        case .error: return .red
        }
    }

    var symbolEffect: SymbolEffect {
        switch self {
        case .idle: return .pulse
        case .listening: return .variableColor.iterative
        case .processing: return .rotate
        case .speaking: return .bounce
        case .completed: return .bounce
        case .error: return .wiggle
        }
    }
}

// MARK: - Home Screen Widget

public struct JARVISHomeWidget: Widget {
    public let kind = "com.jarvis.ios.homescreen"

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HomeProvider()) { entry in
            HomeWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Status")
        .description("JARVIS status and quick actions")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct HomeProvider: TimelineProvider {
    public func placeholder(in context: Context) -> HomeEntry {
        HomeEntry(date: Date(), status: .idle, lastMessage: "Ready", uptime: "0m", tokenCount: 0)
    }

    public func getSnapshot(in context: Context, completion: @escaping (HomeEntry) -> Void) {
        let entry = HomeEntry(date: Date(), status: .idle, lastMessage: "Ready", uptime: "0m", tokenCount: 0)
        completion(entry)
    }

    public func getTimeline(in context: Context, completion: @escaping (Timeline<HomeEntry>) -> Void) {
        let currentDate = Date()
        let entry = HomeEntry(date: currentDate, status: .idle, lastMessage: "Ready", uptime: "0m", tokenCount: 0)
        let timeline = Timeline(entries: [entry], policy: .after(currentDate.addingTimeInterval(3600)))
        completion(timeline)
    }
}

public struct HomeEntry: TimelineEntry {
    public let date: Date
    public let status: VoiceStatus
    public let lastMessage: String
    public let uptime: String
    public let tokenCount: Int
}

public struct HomeWidgetView: View {
    var entry: HomeEntry

    @Environment(\.widgetFamily) var family

    public var body: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(entry: entry)
        case .systemMedium:
            MediumWidgetView(entry: entry)
        case .systemLarge:
            LargeWidgetView(entry: entry)
        default:
            SmallWidgetView(entry: entry)
        }
    }
}

private struct SmallWidgetView: View {
    let entry: HomeEntry

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: entry.status.icon)
                .font(.title)
                .foregroundStyle(entry.status.color)
                .symbolEffect(entry.status.symbolEffect, options: .repeating)

            Text("JARVIS")
                .font(.caption)
                .fontWeight(.semibold)

            Text(entry.status.displayName)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

private struct MediumWidgetView: View {
    let entry: HomeEntry

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: entry.status.icon)
                        .foregroundStyle(entry.status.color)
                    Text("JARVIS")
                        .font(.headline)
                        .fontWeight(.semibold)
                }

                Text(entry.lastMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack {
                    Label(entry.uptime, systemImage: "clock")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if entry.tokenCount > 0 {
                        Label("\(entry.tokenCount) tok/s", systemImage: "bolt.fill")
                            .font(.caption2)
                            .foregroundStyle(.yellow)
                    }
                }
            }

            Spacer()

            Image(systemName: entry.status.icon)
                .font(.system(size: 40))
                .foregroundStyle(entry.status.color)
                .symbolEffect(entry.status.symbolEffect, options: .repeating)
        }
        .padding()
    }
}

private struct LargeWidgetView: View {
    let entry: HomeEntry

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: entry.status.icon)
                            .foregroundStyle(entry.status.color)
                        Text("JARVIS")
                            .font(.title2)
                            .fontWeight(.bold)
                    }

                    Text(entry.status.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: entry.status.icon)
                    .font(.system(size: 50))
                    .foregroundStyle(entry.status.color)
                    .symbolEffect(entry.status.symbolEffect, options: .repeating)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(entry.uptime, systemImage: "clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if entry.tokenCount > 0 {
                        Label("\(entry.tokenCount) tok/s", systemImage: "bolt.fill")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                    }
                }

                Text(entry.lastMessage)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
            }

            Spacer()

            HStack(spacing: 20) {
                QuickActionButton(icon: "mic.circle.fill", label: "Voice", action: "voice")
                QuickActionButton(icon: "camera.circle.fill", label: "Camera", action: "camera")
                QuickActionButton(icon: "text.bubble.fill", label: "Chat", action: "chat")
                QuickActionButton(icon: "gear.circle.fill", label: "Settings", action: "settings")
            }
        }
        .padding()
    }
}

private struct QuickActionButton: View {
    let icon: String
    let label: String
    let action: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.cyan)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}