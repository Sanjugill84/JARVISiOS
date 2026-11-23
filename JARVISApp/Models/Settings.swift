import Foundation
import SwiftUI

public struct AppSettings: Codable, Equatable, Sendable {
    // API
    public var apiBaseURL: String
    public var apiToken: String
    public var autoConnect: Bool

    // Voice
    public var voiceSettings: VoiceSettings

    // LLM
    public var preferredModel: String
    public var maxTokens: Int
    public var temperature: Double
    public var systemPrompt: String

    // UI
    public var theme: AppTheme
    public var fontSize: CGFloat
    public var reducedMotion: Bool
    public var showTimestamps: Bool
    public var hapticFeedback: Bool

    // Privacy
    public var analyticsEnabled: Bool
    public var crashReporting: Bool
    public var localOnlyMode: Bool

    // Camera
    public var cameraPosition: CameraPosition
    public var cameraResolution: CameraResolution

    // Location
    public var locationEnabled: Bool
    public var locationPrecision: LocationPrecision
    public var backgroundLocation: Bool

    // Notifications
    public var notificationsEnabled: Bool
    public var proactiveNotifications: Bool
    public var notificationSound: Bool

    public init(
        apiBaseURL: String = "http://136.80.124.136:8080",
        apiToken: String = "",
        autoConnect: Bool = true,
        voiceSettings: VoiceSettings = VoiceSettings(),
        preferredModel: String = "jarvis-fast",
        maxTokens: Int = 512,
        temperature: Double = 0.7,
        systemPrompt: String = "",
        theme: AppTheme = .system,
        fontSize: CGFloat = 15,
        reducedMotion: Bool = false,
        showTimestamps: Bool = true,
        hapticFeedback: Bool = true,
        analyticsEnabled: Bool = false,
        crashReporting: Bool = true,
        localOnlyMode: Bool = false,
        cameraPosition: CameraPosition = .front,
        cameraResolution: CameraResolution = .hd720,
        locationEnabled: Bool = true,
        locationPrecision: LocationPrecision = .best,
        backgroundLocation: Bool = true,
        notificationsEnabled: Bool = true,
        proactiveNotifications: Bool = true,
        notificationSound: Bool = true
    ) {
        self.apiBaseURL = apiBaseURL
        self.apiToken = apiToken
        self.autoConnect = autoConnect
        self.voiceSettings = voiceSettings
        self.preferredModel = preferredModel
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.systemPrompt = systemPrompt
        self.theme = theme
        self.fontSize = fontSize
        self.reducedMotion = reducedMotion
        self.showTimestamps = showTimestamps
        self.hapticFeedback = hapticFeedback
        self.analyticsEnabled = analyticsEnabled
        self.crashReporting = crashReporting
        self.localOnlyMode = localOnlyMode
        self.cameraPosition = cameraPosition
        self.cameraResolution = cameraResolution
        self.locationEnabled = locationEnabled
        self.locationPrecision = locationPrecision
        self.backgroundLocation = backgroundLocation
        self.notificationsEnabled = notificationsEnabled
        self.proactiveNotifications = proactiveNotifications
        self.notificationSound = notificationSound
    }
}

public enum AppTheme: String, Codable, CaseIterable, Sendable {
    case light = "light"
    case dark = "dark"
    case system = "system"

    public var displayName: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "System"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

public enum CameraPosition: String, Codable, CaseIterable, Sendable {
    case front = "front"
    case back = "back"

    public var displayName: String {
        switch self {
        case .front: return "Front"
        case .back: return "Back"
        }
    }
}

public enum CameraResolution: String, Codable, CaseIterable, Sendable {
    case hd720 = "1280x720"
    case hd1080 = "1920x1080"
    case ultraHD = "3840x2160"

    public var displayName: String {
        switch self {
        case .hd720: return "720p HD"
        case .hd1080: return "1080p Full HD"
        case .ultraHD: return "4K Ultra HD"
        }
    }
}

public enum LocationPrecision: String, Codable, CaseIterable, Sendable {
    case best = "best"
    case high = "high"
    case medium = "medium"
    case low = "low"

    public var displayName: String {
        switch self {
        case .best: return "Best (Precise)"
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Low (Battery Saver)"
        }
    }
}

public struct FaceConfiguration: Codable, Equatable, Sendable {
    public var zoom: CGFloat
    public var centerX: CGFloat
    public var centerY: CGFloat
    public var mouthX: CGFloat
    public var mouthY: CGFloat
    public var mouthWidth: CGFloat
    public var mouthHeight: CGFloat
    public var eyesY: CGFloat
    public var updatedAt: Date

    public static let `default` = FaceConfiguration(
        zoom: 2.35,
        centerX: 0.5,
        centerY: 0.36,
        mouthX: 0.5,
        mouthY: 0.42,
        mouthWidth: 0.09,
        mouthHeight: 0.09,
        eyesY: 0.62,
        updatedAt: Date()
    )

    public init(
        zoom: CGFloat = 2.35,
        centerX: CGFloat = 0.5,
        centerY: CGFloat = 0.36,
        mouthX: CGFloat = 0.5,
        mouthY: CGFloat = 0.42,
        mouthWidth: CGFloat = 0.09,
        mouthHeight: CGFloat = 0.09,
        eyesY: CGFloat = 0.62,
        updatedAt: Date = Date()
    ) {
        self.zoom = zoom
        self.centerX = centerX
        self.centerY = centerY
        self.mouthX = mouthX
        self.mouthY = mouthY
        self.mouthWidth = mouthWidth
        self.mouthHeight = mouthHeight
        self.eyesY = eyesY
        self.updatedAt = updatedAt
    }
}