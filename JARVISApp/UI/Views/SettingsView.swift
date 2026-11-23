import SwiftUI
import OSLog

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettingsManager
    @EnvironmentObject var voiceManager: VoiceManager
    @EnvironmentObject var localLLM: LocalLLM
    @EnvironmentObject var serverSync: ServerSync
    @EnvironmentObject var locationManager: LocationManager
    @EnvironmentObject var cameraManager: CameraManager
    @Environment(\.dismiss) var dismiss

    @State private var showTokenAlert = false
    @State private var tokenInput = ""
    @State private var showFaceEditor = false

    var body: some View {
        NavigationStack {
            List {
                // Account Section
                Section("Account") {
                    if serverSync.apiToken.isEmpty {
                        Button(action: { showTokenAlert = true }) {
                            Label("Connect to JARVIS Server", systemImage: "server.rack")
                                .foregroundStyle(.cyan)
                        }
                    } else {
                        HStack {
                            Label("Connected", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            Button("Disconnect") {
                                serverSync.apiToken = ""
                                serverSync.disconnect()
                                KeychainHelper.deleteToken()
                            }
                            .font(.caption)
                            .foregroundStyle(.red)
                        }
                }
            }

            // Voice Section
            Section("Voice") {
                Picker("TTS Engine", selection: $settings.voiceSettings.ttsEngine) {
                    ForEach(VoiceSettings.TTSEngine.allCases) { engine in
                        Text(engine.displayName).tag(engine)
                    }
                }

                if settings.voiceSettings.ttsEngine != .system {
                    Picker("Voice", selection: $settings.voiceSettings.ttsVoice) {
                        ForEach(voiceManager.availableVoices(), id: \.id) { voice in
                            Text(voice.id).tag(voice.id)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Speech Rate")
                        Spacer()
                        Text(settings.voiceSettings.ttsRate, format: .number.precision(.fractionLength(2)))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.voiceSettings.ttsRate, in: 0.6...1.6, step: 0.05)
                }

                Picker("STT Language", selection: $settings.voiceSettings.sttLanguage) {
                    Text("Hindi").tag("hi-IN")
                    Text("English").tag("en-US")
                    Text("Auto").tag("auto")
                }

                Toggle("Wake Word", isOn: $settings.voiceSettings.wakeWordEnabled)
                if settings.voiceSettings.wakeWordEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Sensitivity")
                            Spacer()
                            Text(settings.voiceSettings.wakeWordSensitivity, format: .number.precision(.fractionLength(2)))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.voiceSettings.wakeWordSensitivity, in: 0.1...1.0, step: 0.05)

                        HStack {
                            Text("Threshold")
                            Spacer()
                            Text(settings.voiceSettings.wakeWordThreshold, format: .number.precision(.fractionLength(2)))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.voiceSettings.wakeWordThreshold, in: 0.1...1.0, step: 0.05)
                    }
                }

                Toggle("Auto Listen", isOn: $settings.voiceSettings.autoListen)
            }

            // LLM Section
            Section("Language Model") {
                Picker("Model", selection: $settings.preferredModel) {
                    Text("jarvis-fast (Fast)").tag("jarvis-fast")
                    Text("jarvis-core (Quality)").tag("jarvis-core")
                    Text("jarvis-mini (Light)").tag("jarvis-mini")
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Max Tokens")
                        Spacer()
                        Text("\(settings.maxTokens)")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(
                        get: { Double(settings.maxTokens) },
                        set: { settings.maxTokens = Int($0) }
                    ), in: 128...2048, step: 128)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Temperature")
                        Spacer()
                        Text(settings.temperature, format: .number.precision(.fractionLength(2)))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.temperature, in: 0.0...1.5, step: 0.1)
                }

                TextField("System Prompt", text: $settings.systemPrompt, axis: .vertical)
                    .lineLimit(3...6)
            }

            // Local LLM Section
            Section("Local LLM") {
                if localLLM.isModelLoaded {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        VStack(alignment: .leading) {
                            Text(localLLM.currentModel?.name ?? "Loaded")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text(localLLM.currentModel?.displayName ?? "")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    Spacer()
                    Button("Unload") {
                        localLLM.unloadModel()
                    }
                    .font(.caption)
                    .foregroundStyle(.red)
                } else {
                    HStack {
                        Image(systemName: "cpu")
                            .foregroundStyle(.orange)
                        Text("No model loaded")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Load Model") {
                            Task {
                                if let model = localLLM.availableModels.first {
                                    try? await localLLM.loadModel(model)
                                }
                            }
                            .font(.caption)
                        }
                }
            }

            // Camera Section
            Section("Camera") {
                Picker("Camera", selection: $settings.cameraPosition) {
                    Text("Front").tag(CameraPosition.front)
                    Text("Back").tag(CameraPosition.back)
                }

                Picker("Resolution", selection: $settings.cameraResolution) {
                    ForEach(CameraResolution.allCases) { res in
                        Text(res.displayName).tag(res)
                    }
                }
            }

            // Location Section
            Section("Location") {
                Toggle("Location Services", isOn: $settings.locationEnabled)
                if settings.locationEnabled {
                    Picker("Precision", selection: $settings.locationPrecision) {
                        ForEach(LocationPrecision.allCases) { precision in
                            Text(precision.displayName).tag(precision)
                        }
                    }
                    Toggle("Background Location", isOn: $settings.backgroundLocation)
                }
            }

            // Notifications Section
            Section("Notifications") {
                Toggle("Enabled", isOn: $settings.notificationsEnabled)
                if settings.notificationsEnabled {
                    Toggle("Proactive", isOn: $settings.proactiveNotifications)
                    Toggle("Sound", isOn: $settings.notificationSound)
                }
            }

            // Appearance Section
            Section("Appearance") {
                Picker("Theme", selection: $settings.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Font Size")
                        Spacer()
                        Text("\(Int(settings.fontSize))pt")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.fontSize, in: 12...24, step: 1)
                }

                Toggle("Reduced Motion", isOn: $settings.reducedMotion)
                Toggle("Show Timestamps", isOn: $settings.showTimestamps)
                Toggle("Haptic Feedback", isOn: $settings.hapticFeedback)
            }

            // Privacy Section
            Section("Privacy") {
                Toggle("Analytics", isOn: $settings.analyticsEnabled)
                Toggle("Crash Reporting", isOn: $settings.crashReporting)
                Toggle("Local Only Mode", isOn: $settings.localOnlyMode)
            }

            // Advanced Section
            Section("Advanced") {
                Button("Clear Cache") {
                    // Clear caches
                }
                .foregroundStyle(.orange)

                Button("Reset Settings") {
                    settings.resetToDefaults()
                }
                .foregroundStyle(.red)

                NavigationLink("Logs", destination: LogsView())
            }

            // About Section
            Section("About") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("1.0.0")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Build")
                    Spacer()
                    Text("2024.11")
                        .foregroundStyle(.secondary)
                }
                Link("GitHub", destination: URL(string: "https://github.com/jarvis-ios")!)
                Link("Privacy Policy", destination: URL(string: "https://jarvis.ai/privacy")!)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") {
                    dismiss()
                }
            }
        }
        .alert("Enter API Token", isPresented: $showTokenAlert) {
            TextField("JARVIS_API_TOKEN", text: $tokenInput)
            Button("Save") {
                if !tokenInput.isEmpty {
                    ServerSync.shared.apiToken = tokenInput
                    ServerSync.shared.baseURL = settings.apiBaseURL
                    Task { await ServerSync.shared.connect() }
                    KeychainHelper.saveToken(tokenInput)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter your JARVIS API token to connect to the server.")
        }
    }
}

// MARK: - Supporting Views

struct LogsView: View {
    @State private var logs: [String] = []

    var body: some View {
        List(logs, id: \.self) { log in
            Text(log)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .navigationTitle("Logs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") {
                    // Clear logs
                }
            }
        }
        .onAppear {
            // Load logs
        }
    }
}