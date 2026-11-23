import Foundation
import Combine
import SwiftUI
import OSLog

@MainActor
public final class AppSettingsManager: ObservableObject {
    public static let shared = AppSettingsManager()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "Settings")

    private let defaults = UserDefaults.standard
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    // Published settings
    @Published public var apiBaseURL: String = "http://136.80.124.136:8080"
    @Published public var apiToken: String = ""
    @Published public var autoConnect: Bool = true

    @Published public var voiceSettings: VoiceSettings = VoiceSettings()

    @Published public var preferredModel: String = "jarvis-fast"
    @Published public var maxTokens: Int = 512
    @Published public var temperature: Double = 0.7
    @Published public var systemPrompt: String = ""

    @Published public var theme: AppTheme = .system
    @Published public var fontSize: CGFloat = 15
    @Published public var reducedMotion: Bool = false
    @Published public var showTimestamps: Bool = true
    @Published public var hapticFeedback: Bool = true

    @Published public var analyticsEnabled: Bool = false
    @Published public var crashReporting: Bool = true
    @Published public var localOnlyMode: Bool = false

    @Published public var cameraPosition: CameraPosition = .front
    @Published public var cameraResolution: CameraResolution = .hd720

    @Published public var locationEnabled: Bool = true
    @Published public var locationPrecision: LocationPrecision = .best
    @Published public var backgroundLocation: Bool = true

    @Published public var notificationsEnabled: Bool = true
    @Published public var proactiveNotifications: Bool = true
    @Published public var notificationSound: Bool = true

    @Published public var faceConfiguration: FaceConfiguration = FaceConfiguration.default

    private var cancellables = Set<AnyCancellable>()

    private init() {
        loadSettings()
        setupAutoSave()
    }

    private func loadSettings() {
        // API
        apiBaseURL = defaults.string(forKey: "apiBaseURL") ?? "http://136.80.124.136:8080"
        autoConnect = defaults.bool(forKey: "autoConnect")

        // Voice
        if let data = defaults.data(forKey: "voiceSettings"),
           let decoded = try? decoder.decode(VoiceSettings.self, from: data) {
            voiceSettings = decoded
        }

        // LLM
        preferredModel = defaults.string(forKey: "preferredModel") ?? "jarvis-fast"
        maxTokens = defaults.integer(forKey: "maxTokens") > 0 ? defaults.integer(forKey: "maxTokens") : 512
        temperature = defaults.double(forKey: "temperature") > 0 ? defaults.double(forKey: "temperature") : 0.7
        systemPrompt = defaults.string(forKey: "systemPrompt") ?? ""

        // UI
        if let themeRaw = defaults.string(forKey: "theme"),
           let theme = AppTheme(rawValue: themeRaw) {
            theme = theme
        }
        fontSize = defaults.double(forKey: "fontSize") > 0 ? CGFloat(defaults.double(forKey: "fontSize")) : 15
        reducedMotion = defaults.bool(forKey: "reducedMotion")
        showTimestamps = defaults.bool(forKey: "showTimestamps")
        hapticFeedback = defaults.bool(forKey: "hapticFeedback")

        // Privacy
        analyticsEnabled = defaults.bool(forKey: "analyticsEnabled")
        crashReporting = defaults.bool(forKey: "crashReporting")
        localOnlyMode = defaults.bool(forKey: "localOnlyMode")

        // Camera
        if let cameraPosRaw = defaults.string(forKey: "cameraPosition"),
           let pos = CameraPosition(rawValue: cameraPosRaw) {
            cameraPosition = pos
        }
        if let camResRaw = defaults.string(forKey: "cameraResolution"),
           let res = CameraResolution(rawValue: camResRaw) {
            cameraResolution = res
        }

        // Location
        locationEnabled = defaults.bool(forKey: "locationEnabled") ?? true
        if let locPrecRaw = defaults.string(forKey: "locationPrecision"),
           let prec = LocationPrecision(rawValue: locPrecRaw) {
            locationPrecision = prec
        }
        backgroundLocation = defaults.bool(forKey: "backgroundLocation") ?? true

        // Notifications
        notificationsEnabled = defaults.bool(forKey: "notificationsEnabled") ?? true
        proactiveNotifications = defaults.bool(forKey: "proactiveNotifications") ?? true
        notificationSound = defaults.bool(forKey: "notificationSound") ?? true

        // Face Config
        if let data = defaults.data(forKey: "faceConfiguration"),
           let decoded = try? decoder.decode(FaceConfiguration.self, from: data) {
            faceConfiguration = decoded
        }
    }

    private func setupAutoSave() {
        // API
        $apiBaseURL
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "apiBaseURL") }
            .store(in: &cancellables)

        $autoConnect
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "autoConnect") }
            .store(in: &cancellables)

        // Voice
        $voiceSettings
            .dropFirst()
            .sink { [weak self] newValue in
                if let data = try? self?.encoder.encode(newValue) {
                    self?.defaults.set(data, forKey: "voiceSettings")
                }
            }
            .store(in: &cancellables)

        // LLM
        $preferredModel
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "preferredModel") }
            .store(in: &cancellables)

        $maxTokens
            .dropFirst()
            .sink { [weak self] in self?.defaults.set(Int($0), forKey: "maxTokens") }
            .store(in: &cancellables)

        $temperature
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "temperature") }
            .store(in: &cancellables)

        $systemPrompt
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "systemPrompt") }
            .store(in: &cancellables)

        // UI
        $theme
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0.rawValue, forKey: "theme") }
            .store(in: &cancellables)

        $fontSize
            .dropFirst()
            .sink { [weak self] in self?.defaults.set(Double($0), forKey: "fontSize") }
            .store(in: &cancellables)

        $reducedMotion
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "reducedMotion") }
            .store(in: &cancellables)

        $showTimestamps
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "showTimestamps") }
            .store(in: &cancellables)

        $hapticFeedback
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "hapticFeedback") }
            .store(in: &cancellables)

        // Privacy
        $analyticsEnabled
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "analyticsEnabled") }
            .store(in: &cancellables)

        $crashReporting
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "crashReporting") }
            .store(in: &cancellables)

        $localOnlyMode
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "localOnlyMode") }
            .store(in: &cancellables)

        // Camera
        $cameraPosition
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0.rawValue, forKey: "cameraPosition") }
            .store(in: &cancellables)

        $cameraResolution
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0.rawValue, forKey: "cameraResolution") }
            .store(in: &cancellables)

        // Location
        $locationEnabled
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "locationEnabled") }
            .store(in: &cancellables)

        $locationPrecision
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0.rawValue, forKey: "locationPrecision") }
            .store(in: &cancellables)

        $backgroundLocation
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "backgroundLocation") }
            .store(in: &cancellables)

        // Notifications
        $notificationsEnabled
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "notificationsEnabled") }
            .store(in: &cancellables)

        $proactiveNotifications
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "proactiveNotifications") }
            .store(in: &cancellables)

        $notificationSound
            .dropFirst()
            .sink { [weak self] in self?.defaults.set($0, forKey: "notificationSound") }
            .store(in: &cancellables)

        // Face Config
        $faceConfiguration
            .dropFirst()
            .sink { [weak self] newValue in
                if let data = try? self?.encoder.encode(newValue) {
                    self?.defaults.set(data, forKey: "faceConfiguration")
                }
            }
            .store(in: &cancellables)
    }

    public func resetToDefaults() {
        defaults.removeObject(forKey: "apiBaseURL")
        defaults.removeObject(forKey: "autoConnect")
        defaults.removeObject(forKey: "voiceSettings")
        defaults.removeObject(forKey: "preferredModel")
        defaults.removeObject(forKey: "maxTokens")
        defaults.removeObject(forKey: "temperature")
        defaults.removeObject(forKey: "systemPrompt")
        defaults.removeObject(forKey: "theme")
        defaults.removeObject(forKey: "fontSize")
        defaults.removeObject(forKey: "reducedMotion")
        defaults.removeObject(forKey: "showTimestamps")
        defaults.removeObject(forKey: "hapticFeedback")
        defaults.removeObject(forKey: "analyticsEnabled")
        defaults.removeObject(forKey: "crashReporting")
        defaults.removeObject(forKey: "localOnlyMode")
        defaults.removeObject(forKey: "cameraPosition")
        defaults.removeObject(forKey: "cameraResolution")
        defaults.removeObject(forKey: "locationEnabled")
        defaults.removeObject(forKey: "locationPrecision")
        defaults.removeObject(forKey: "backgroundLocation")
        defaults.removeObject(forKey: "notificationsEnabled")
        defaults.removeObject(forKey: "proactiveNotifications")
        defaults.removeObject(forKey: "notificationSound")
        defaults.removeObject(forKey: "faceConfiguration")

        loadSettings()
    }

    // MARK: - Token Management

    public func saveToken(_ token: String) {
        apiToken = token
        KeychainHelper.saveToken(token)
    }

    public func loadToken() -> String? {
        return KeychainHelper.loadToken()
    }

    public func clearToken() {
        apiToken = ""
        KeychainHelper.deleteToken()
    }

    // MARK: - Export/Import

    public func exportSettings() -> Data? {
        let settings = SettingsExport(
            apiBaseURL: apiBaseURL,
            voiceSettings: voiceSettings,
            preferredModel: preferredModel,
            maxTokens: maxTokens,
            temperature: temperature,
            systemPrompt: systemPrompt,
            theme: theme,
            fontSize: fontSize,
            reducedMotion: reducedMotion,
            showTimestamps: showTimestamps,
            hapticFeedback: hapticFeedback,
            analyticsEnabled: analyticsEnabled,
            crashReporting: crashReporting,
            localOnlyMode: localOnlyMode,
            cameraPosition: cameraPosition,
            cameraResolution: cameraResolution,
            locationEnabled: locationEnabled,
            locationPrecision: locationPrecision,
            backgroundLocation: backgroundLocation,
            notificationsEnabled: notificationsEnabled,
            proactiveNotifications: proactiveNotifications,
            notificationSound: notificationSound,
            faceConfiguration: faceConfiguration
        )
        return try? encoder.encode(settings)
    }

    public func importSettings(from data: Data) throws {
        let imported = try decoder.decode(SettingsExport.self, from: data)
        apiBaseURL = imported.apiBaseURL
        voiceSettings = imported.voiceSettings
        preferredModel = imported.preferredModel
        maxTokens = imported.maxTokens
        temperature = imported.temperature
        systemPrompt = imported.systemPrompt
        theme = imported.theme
        fontSize = imported.fontSize
        reducedMotion = imported.reducedMotion
        showTimestamps = imported.showTimestamps
        hapticFeedback = imported.hapticFeedback
        analyticsEnabled = imported.analyticsEnabled
        crashReporting = imported.crashReporting
        localOnlyMode = imported.localOnlyMode
        cameraPosition = imported.cameraPosition
        cameraResolution = imported.cameraResolution
        locationEnabled = imported.locationEnabled
        locationPrecision = imported.locationPrecision
        backgroundLocation = imported.backgroundLocation
        notificationsEnabled = imported.notificationsEnabled
        proactiveNotifications = imported.proactiveNotifications
        notificationSound = imported.notificationSound
        faceConfiguration = imported.faceConfiguration
    }

    // MARK: - Theme Support

    public var currentTheme: ColorScheme? {
        switch theme {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

// MARK: - Settings Export/Import

private struct SettingsExport: Codable {
    let apiBaseURL: String
    let voiceSettings: VoiceSettings
    let preferredModel: String
    let maxTokens: Int
    let temperature: Double
    let systemPrompt: String
    let theme: AppTheme
    let fontSize: CGFloat
    let reducedMotion: Bool
    let showTimestamps: Bool
    let hapticFeedback: Bool
    let analyticsEnabled: Bool
    let crashReporting: Bool
    let localOnlyMode: Bool
    let cameraPosition: CameraPosition
    let cameraResolution: CameraResolution
    let locationEnabled: Bool
    let locationPrecision: LocationPrecision
    let backgroundLocation: Bool
    let notificationsEnabled: Bool
    let proactiveNotifications: Bool
    let notificationSound: Bool
    let faceConfiguration: FaceConfiguration
}