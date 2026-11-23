import SwiftUI
import OSLog

struct VoiceView: View {
    @EnvironmentObject var voiceManager: VoiceManager
    @EnvironmentObject var liveActivityManager: JARVISLiveActivityManager
    @EnvironmentObject var settings: AppSettingsManager
    @Environment(\.dismiss) var dismiss

    @State private var showWaveform = true
    @State private var waveformAmplitude: CGFloat = 0
    @State private var animationTimer: Timer?
    @State private var showWakeWordIndicator = false

    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                backgroundView

                VStack(spacing: 24) {
                    // Status Indicator
                    statusIndicatorView

                    // Waveform Visualization
                    if showWaveform {
                        WaveformView(amplitude: $waveformAmplitude, isActive: voiceManager.isListening || voiceManager.isSpeaking)
                            .frame(height: 120)
                            .padding(.horizontal, 40)
                    }

                    // Transcription
                    transcriptionView

                    Spacer()

                    // Main Voice Button
                    MainVoiceButton()

                    // Quick Actions
                    quickActionsView
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .navigationTitle("Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Test TTS") { testTTS() }
                        Button("Test STT") { testSTT() }
                        Button("Calibrate Mic") { calibrateMic() }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .onAppear {
                startWaveformAnimation()
                startLiveActivity()
            }
            .onDisappear {
                stopWaveformAnimation()
                endLiveActivity()
            }
        }
    }

    // MARK: - Background

    private var backgroundView: some View {
        ZStack {
            Color(hex: "05060c").ignoresSafeArea()

            // Animated background circles
            Circle()
                .fill(Color.cyan.opacity(0.1))
                .frame(width: 300, height: 300)
                .blur(radius: 80)
                .offset(x: -150, y: -200)

            Circle()
                .fill(Color.purple.opacity(0.08))
                .frame(width: 250, height: 250)
                .blur(radius: 60)
                .offset(x: 150, y: 300)
        }
    }

    // MARK: - Status Indicator

    private var statusIndicatorView: some View {
        VStack(spacing: 16) {
            // Status Badge
            HStack(spacing: 12) {
                Circle()
                    .fill(voiceManager.isListening ? Color.red : (voiceManager.isSpeaking ? Color.green : Color.gray))
                    .frame(width: 12, height: 12)
                    .overlay(
                        Circle()
                            .stroke(voiceManager.isListening ? Color.red : (voiceManager.isSpeaking ? Color.green : Color.gray), lineWidth: 2)
                    )
                    .shadow(
                        color: voiceManager.isListening ? .red.opacity(0.5) : (voiceManager.isSpeaking ? .green.opacity(0.5) : .clear),
                        radius: 8
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(voiceManager.isListening ? "Listening..." : (voiceManager.isSpeaking ? "Speaking..." : "Ready"))
                        .font(.headline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)

                    Text(voiceManager.isListening ? "Speak now..." : (voiceManager.isSpeaking ? "JARVIS is responding..." : "Tap to start"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Connection Status
                HStack(spacing: 4) {
                    Circle()
                        .fill(VoiceManager.shared.permissionStatus == .granted ? Color.green : Color.red)
                        .frame(width: 8, height: 8)
                    Text("Mic: \(VoiceManager.shared.permissionStatus == .granted ? "Ready" : "No Access")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white.opacity(0.03))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Color.white.opacity(0.05), lineWidth: 1)
                    )
            )
            .padding(.horizontal, 20)

            // Wake Word Indicator
            if settings.voiceSettings.wakeWordEnabled {
                HStack(spacing: 8) {
                    Image(systemName: "waveform.circle.fill")
                        .foregroundStyle(.cyan)
                        .symbolEffect(.variableColor.iterative, options: .repeating)
                    Text("Wake Word Active")
                        .font(.caption)
                        .foregroundStyle(.cyan)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { settings.voiceSettings.wakeWordEnabled },
                        set: { settings.voiceSettings.wakeWordEnabled = $0 }
                    })
                    .labelsHidden()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.cyan.opacity(0.1))
                )
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Transcription

    private var transcriptionView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !voiceManager.currentTranscription.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "waveform")
                            .foregroundStyle(.cyan)
                        Text(voiceManager.isListening ? "Listening..." : "Transcription")
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)
                    }

                    Text(voiceManager.currentTranscription)
                        .font(.body)
                        .foregroundStyle(.white)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.white.opacity(0.03))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(Color.white.opacity(0.05), lineWidth: 1)
                                )
                        )
                }
                .padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    // MARK: - Main Voice Button

    private var mainVoiceButton: some View {
        Button(action: {
            if VoiceManager.shared.isListening {
                VoiceManager.shared.stopListening()
            } else {
                Task {
                    try? await VoiceManager.shared.startListening()
                }
            }
        }) {
            ZStack {
                // Outer glow rings
                ForEach(0..<3) { i in
                    Circle()
                        .stroke(
                            VoiceManager.shared.isListening ? Color.red : Color.cyan,
                            lineWidth: 2
                        )
                        .frame(width: 120 + CGFloat(i * 30), height: 120 + CGFloat(i * 30))
                        .opacity(0.3 - Double(i) * 0.1)
                        .scaleEffect(1.0 + 0.1 * sin(Date().timeIntervalSince1970 * 2))
                        .animation(
                            Animation.easeInOut(duration: 1.5)
                                .repeatForever(autoreverses: true)
                                .delay(Double(i) * 0.3),
                            value: UUID()
                        )
                }

                // Main button
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.cyan,
                                    Color.purple
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 88, height: 88)
                        .shadow(
                            color: Color.cyan.opacity(0.5),
                            radius: 20,
                            x: 0, y: 8
                        )

                    Circle()
                        .stroke(Color.cyan.opacity(0.5), lineWidth: 2)
                        .frame(width: 88, height: 88)

                    Image(systemName: "mic.fill")
                        .font(.system(size: 32, weight: .medium))
                        .foregroundStyle(.white)
                        .symbolEffect(
                            .variableColor.iterative,
                            options: .repeating
                        )
                }
            }
        }
        .scaleEffect(1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.6), value: UUID())
    }
    .simultaneousGesture(
        LongPressGesture(minimumDuration: 0, maximumDistance: .infinity)
            .onChanged { _ in
                // Visual feedback on press
            }
        )
        .onLongPressGesture(minimumDuration: 0, maximumDistance: .infinity, pressing: { pressing in
            // Visual feedback on press
        }, perform: {})
    }
}

// MARK: - Quick Actions

private var quickActionsView: some View {
    HStack(spacing: 20) {
        QuickActionButton(icon: "camera.fill", label: "Camera", color: .orange) {
            // Open camera
        }

        QuickActionButton(icon: "photo.fill", label: "Vision", color: .orange) {
            // Vision analysis
        }

        QuickActionButton(icon: "location.fill", label: "Location", color: .blue) {
            // Location
        }

        QuickActionButton(icon: "gear", label: "Settings", color: .gray) {
            // Settings
        }
    }
    .padding(.horizontal, 20)
}

struct QuickActionButton: View {
    let icon: String
    let label: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(color)

                Text(label)
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white.opacity(0.03))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.05), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Waveform View

struct WaveformView: View {
    @Binding var amplitude: CGFloat
    let isActive: Bool

    @State private var bars: [CGFloat] = Array(repeating: 0.1, count: 30)

    var body: some View {
        GeometryReader { geometry in
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<bars.count, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(barColor(for: i))
                        .frame(width: (geometry.size.width - CGFloat(bars.count - 1) * 4) / CGFloat(bars.count))
                        .frame(height: max(4, geometry.size.height * bars[i]))
                }
            }
            .onAppear {
                startAnimation()
            }
        }
    }

    private func barColor(for index: Int) -> Color {
        let progress = Double(amplitude)
        let hue = 0.5 + (Double(amplitude) * 0.1) // Cyan to purple
        return Color(hue: hue, saturation: 0.8, brightness: 0.9)
    }

    private func startAnimation() {
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
            if !isActive {
                timer.invalidate()
                return
            }
            // Update bars with noise
        }
    }

    private func startAnimation() {
        // Animation handled by bars array updates
    }
}

// MARK: - Live Activity Helpers

private func startLiveActivity() {
    Task {
        await JARVISLiveActivityManager.shared.startVoiceSession()
    }
}

private func endLiveActivity() {
    Task {
        await JARVISLiveActivityManager.shared.endVoiceSession()
    }
}

private func startWaveformAnimation() {
    // Start waveform animation
    animationTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
        if VoiceManager.shared.isListening || VoiceManager.shared.isSpeaking {
            withAnimation(.easeOut(duration: 0.05)) {
                waveformAmplitude = CGFloat.random(in: 0.3...1.0)
            }
        } else {
            withAnimation(.easeOut(duration: 0.3)) {
                waveformAmplitude = 0.1
            }
        }
    }
}

private func stopWaveformAnimation() {
    animationTimer?.invalidate()
    animationTimer = nil
    withAnimation(.easeOut(duration: 0.3)) {
        waveformAmplitude = 0
    }
}

private func testTTS() {
    VoiceManager.shared.speak("This is a test of the text to speech system.")
}

private func testSTT() {
    Task {
        try? await VoiceManager.shared.startListening()
        // Auto-stop after 5 seconds
        try? await Task.sleep(nanoseconds: 5_000_000_000)
        VoiceManager.shared.stopListening()
    }
}

private func calibrateMic() {
    // Mic calibration
}