import SwiftUI
import SwiftData
import OSLog

@main
struct JARVISApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    @StateObject private var voiceManager = VoiceManager.shared
    @StateObject private var localLLM = LocalLLM.shared
    @StateObject private var serverSync = ServerSync.shared
    @StateObject private var locationManager = LocationManager.shared
    @StateObject private var cameraManager = CameraManager.shared
    @StateObject private var liveActivityManager = JARVISLiveActivityManager.shared
    @StateObject private var settings = AppSettingsManager.shared

    @State private var showSettings = false
    @State private var showGate = false
    @State private var isLoading = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isLoading {
                    LoadingView()
                        .transition(.opacity)
                } else if showGate {
                    GateView()
                        .transition(.opacity.combined(with: .scale))
                } else {
                    ContentView()
                        .transition(.opacity.combined(with: .slide))
                }
            }
            .environmentObject(voiceManager)
            .environmentObject(localLLM)
            .environmentObject(serverSync)
            .environmentObject(locationManager)
            .environmentObject(cameraManager)
            .environmentObject(liveActivityManager)
            .environmentObject(settings)
            .preferredColorScheme(settings.currentTheme.colorScheme)
            .animation(.easeInOut(duration: 0.3), value: isLoading)
            .animation(.easeInOut(duration: 0.3), value: showGate)
            .task {
                await initializeApp()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                Task {
                    if !isLoading && !showGate {
                        await serverSync.connect()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                // App going to background
            }
        }
    }

    private func initializeApp() async {
        // Initialize services
        await VoiceManager.shared.requestPermissions()
        await LocalLLM.shared.discoverModels()
        await LocationManager.shared.requestAuthorization()

        // Check for existing token
        if let token = KeychainHelper.loadToken() {
            ServerSync.shared.apiToken = token
            ServerSync.shared.baseURL = settings.apiBaseURL
            await ServerSync.shared.connect()
        }

        await MainActor.run {
            withAnimation(.easeOut(duration: 0.5)) {
                isLoading = false
            }

            if ServerSync.shared.apiToken.isEmpty {
                showGate = true
            }
        }
    }
}

// MARK: - App Delegate

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Configure audio session for background audio
        configureAudioSession()

        // Register for remote notifications
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        requestNotificationPermissions()

        // Register for Siri Shortcuts
        INPreferences.requestSiriAuthorization { status in
            print("Siri authorization: \(status.rawValue)")
        }

        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // Handle push token for voice notifications
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.duckOthers, .allowBluetooth, .allowBluetoothA2DP, .allowAirPlay])
            try session.setActive(true)
        } catch {
            print("Audio session setup failed: \(error)")
        }
    }

    private func requestNotificationPermissions() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge, .criticalAlert]) { granted, error in
            if let error = error {
                print("Notification permission error: \(error)")
            }
        }
    }
}

// MARK: - Scene Delegate

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        window?.rootViewController = UIHostingController(rootView: ContentViewWrapper())
        window?.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        Task { @MainActor in
            await ServerSync.shared.connect()
        }
    }

    func sceneWillResignActive(_ scene: UIScene) {
        // Save state
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        // Handle deep links
    }
}

// MARK: - Notification Delegate

class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        // Handle notification tap
        completionHandler()
    }
}

// MARK: - Keychain Helper

struct KeychainHelper {
    static let service = "com.jarvis.ios"
    static let tokenKey = "jarvis_api_token"

    static func saveToken(_ token: String) {
        let data = token.data(using: .utf8)!
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: tokenKey,
            kSecValueData as String: data
        ]

        SecItemDelete(query as CFDictionary)
        SecItemAdd(query as CFDictionary, nil)
    }

    static func loadToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: tokenKey,
            kSecReturnData as String: kCFBooleanTrue!,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8) else {
            return nil
        }
        return token
    }

    static func deleteToken() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: tokenKey
        ]
        SecItemDelete(query as CFDictionary)
    }
}