import Foundation
import AVFoundation
import Speech
import AVFAudio
import Combine
import OSLog

@MainActor
public final class VoiceManager: NSObject, ObservableObject {
    public static let shared = VoiceManager()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "VoiceManager")

    // Audio Engine
    private let audioEngine = AVAudioEngine()
    private let inputNode: AVAudioInputNode
    private let speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    // Piper TTS
    private var piperSynthesizer: PiperSynthesizer?
    private var audioPlayer: AVAudioPlayer?
    private var audioSession: AVAudioSession

    // State
    @Published public private(set) var isListening = false
    @Published public private(set) var isSpeaking = false
    @Published public private(set) var isProcessing = false
    @Published public private(set) var currentTranscription = ""
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var permissionStatus: PermissionStatus = .unknown

    // Configuration
    @Published public var settings: VoiceSettings = VoiceSettings() {
        didSet {
            applySettings()
        }
    }

    // Callbacks
    public var onTranscriptionUpdate: ((String, Bool) -> Void)?
    public var onSpeechStart: (() -> Void)?
    public var onSpeechEnd: ((String) -> Void)?
    public var onError: ((Error) -> Void)?
    public var onPermissionChange: ((PermissionStatus) -> Void)?

    // Piper
    private var piperModelPath: String?
    private let piperQueue = DispatchQueue(label: "com.jarvis.piper", qos: .userInitiated)

    // Audio session
    private let audioSessionQueue = DispatchQueue(label: "com.jarvis.audioSession", qos: .userInitiated)

    private override init() {
        self.inputNode = audioEngine.inputNode
        self.speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "hi-IN"))
        self.audioSession = AVAudioSession.sharedInstance()
        super.init()
        setupAudioSession()
        loadPiperModel()
        checkPermissions()
    }

    // MARK: - Setup

    private func setupAudioSession() {
        audioSessionQueue.async { [weak self] in
            guard let self = self else { return }
            do {
                try self.audioSession.setCategory(.playAndRecord, mode: .spokenAudio, options: [.duckOthers, .allowBluetooth, .allowBluetoothA2DP, .allowAirPlay])
                try self.audioSession.setActive(true, options: .notifyOthersOnDeactivation)
                self.logger.info("Audio session configured successfully")
            } catch {
                self.logger.error("Failed to configure audio session: \(error.localizedDescription)")
                Task { @MainActor in
                    self.errorMessage = "Audio session setup failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func loadPiperModel() {
        piperQueue.async { [weak self] in
            guard let self = self else { return }

            // Look for Piper model in app bundle
            let bundle = Bundle.main
            let modelNames = [
                "hi_IN-priyamvada-medium.onnx",
                "hi_IN-priyamvada.onnx",
                "en_US-lessac-medium.onnx"
            ]

            for name in modelNames {
                if let path = Bundle.main.path(forResource: name, ofType: nil) {
                    self.piperModelPath = path
                    self.logger.info("Found Piper model: \(name)")
                    break
                }
            }

            if self.piperModelPath == nil {
                // Try documents directory
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                let modelURL = docs.appendingPathComponent("hi_IN-priyamvada-medium.onnx")
                if FileManager.default.fileExists(atPath: modelURL.path) {
                    self.piperModelPath = modelURL.path
                    self.logger.info("Found Piper model in documents")
                }
            }

            if let path = self.piperModelPath {
                self.initializePiper(path: path)
            } else {
                self.logger.warning("No Piper model found, will use system TTS")
            }
        }
    }

    private func initializePiper(path: String) {
        do {
            self.piperSynthesizer = try PiperSynthesizer(modelPath: path)
            self.logger.info("Piper synthesizer initialized")
        } catch {
            self.logger.error("Failed to initialize Piper: \(error.localizedDescription)")
        }
    }

    private func checkPermissions() {
        let speechStatus = SFSpeechRecognizer.authorizationStatus()
        let micStatus = AVAudioApplication.shared.recordPermission

        let status: PermissionStatus
        if speechStatus == .authorized && micStatus == .granted {
            status = .granted
        } else if speechStatus == .denied || micStatus == .denied {
            status = .denied
        } else {
            status = .notDetermined
        }

        Task { @MainActor in
            self.permissionStatus = status
            self.onPermissionChange?(status)
        }
    }

    public func requestPermissions() async -> PermissionStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { speechStatus in
                AVAudioApplication.requestRecordPermission { micGranted in
                    let status: PermissionStatus
                    if speechStatus == .authorized && micGranted {
                        status = .granted
                    } else if speechStatus == .denied || !micGranted {
                        status = .denied
                    } else {
                        status = .notDetermined
                    }
                    Task { @MainActor in
                        self.permissionStatus = status
                        self.onPermissionChange?(status)
                    }
                    continuation.resume(returning: status)
                }
            }
        }
    }

    // MARK: - Settings

    private func applySettings() {
        speechRecognizer?.locale = Locale(identifier: settings.sttLanguage)
        if let piper = piperSynthesizer {
            piper.rate = settings.ttsRate
        }
    }

    // MARK: - Speech Recognition (STT)

    public func startListening() async throws {
        guard permissionStatus == .granted else {
            throw VoiceError.permissionDenied
        }

        guard !isListening else { return }

        try await configureAudioSession()

        // Reset state
        currentTranscription = ""
        errorMessage = nil

        // Configure recognition request
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true // On-device for privacy/speed
        request.addsPunctuation = true

        if #available(iOS 17.0, *) {
            request.addsSpokenPunctuation = true
        }

        recognitionRequest = request

        // Configure audio input
        let inputFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        // Start recognition
        recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                self?.handleRecognitionResult(result, error: error)
            }
        }

        audioEngine.prepare()
        try audioEngine.start()

        await MainActor.run {
            self.isListening = true
            self.onSpeechStart?()
        }

        logger.info("Started listening")
    }

    public func stopListening() {
        guard isListening else { return }

        audioEngine.stop()
        inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil

        Task { @MainActor in
            self.isListening = false
        }

        logger.info("Stopped listening")
    }

    private func handleRecognitionResult(_ result: SFSpeechRecognitionResult?, error: Error?) {
        if let error = error {
            logger.error("Recognition error: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            onError?(error)
            return
        }

        guard let result = result else { return }

        let transcription = result.bestTranscription.formattedString
        let isFinal = result.isFinal

        Task { @MainActor in
            self.currentTranscription = transcription
            self.onTranscriptionUpdate?(transcription, isFinal)

            if isFinal {
                self.isListening = false
                self.onSpeechEnd?(transcription)
            }
        }
    }

    // MARK: - Text-to-Speech (TTS)

    public func speak(_ text: String) async {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        await MainActor.run {
            self.isSpeaking = true
        }

        defer {
            Task { @MainActor in
                self.isSpeaking = false
            }
        }

        do {
            if settings.ttsEngine == .piper || settings.ttsEngine == .auto {
                try await synthesizeWithPiper(text)
            } else {
                try await synthesizeWithSystem(text)
            }
        } catch {
            logger.error("TTS failed: \(error.localizedDescription)")
            // Fallback to system
            if settings.ttsEngine != .system {
                try? await synthesizeWithSystem(text)
            }
        }
    }

    private func synthesizeWithPiper(_ text: String) async throws {
        guard let piper = piperSynthesizer else {
            throw VoiceError.piperNotAvailable
        }

        return try await withCheckedThrowingContinuation { continuation in
            piperQueue.async { [weak self] in
                guard let self = self else {
                    continuation.resume(throwing: VoiceError.piperNotAvailable)
                    return
                }

                do {
                    let audioData = try piper.synthesize(
                        text,
                        voice: self.settings.ttsVoice,
                        rate: self.settings.ttsRate
                    )

                    try await self.playAudioData(audioData)
                    continuation.resume()
                } catch {
                    self.logger.error("Piper synthesis failed: \(error.localizedDescription)")
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func synthesizeWithSystem(_ text: String) async throws {
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = settings.ttsRate
        utterance.pitchMultiplier = 1.1
        utterance.volume = 1.0

        if let voice = AVSpeechSynthesisVoice(identifier: settings.ttsVoice) {
            utterance.voice = voice
        } else if let voice = AVSpeechSynthesisVoice(language: settings.sttLanguage) {
            utterance.voice = voice
        }

        return try await withCheckedContinuation { continuation in
            let synthesizer = AVSpeechSynthesizer()
            var delegate: SpeechDelegate?
            delegate = SpeechDelegate(onFinish: { [weak self] in
                continuation.resume()
                self?.logger.debug("System TTS completed")
            }, onError: { error in
                continuation.resume(throwing: error)
            })
            objc_setAssociatedObject(synthesizer, "delegate", delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            synthesizer.delegate = delegate
            synthesizer.speak(utterance)
        }
    }

    private func playAudioData(_ data: Data) async throws {
        return try await withCheckedThrowingContinuation { continuation in
            do {
                audioPlayer = try AVAudioPlayer(data: data)
                audioPlayer?.prepareToPlay()

                let delegate = AudioPlayerDelegate(onFinish: {
                    continuation.resume()
                }, onError: { error in
                    continuation.resume(throwing: error)
                })
                audioPlayer?.delegate = delegate
                audioPlayer?.play()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    // MARK: - Audio Session

    private func configureAudioSession() async throws {
        return try await withCheckedThrowingContinuation { continuation in
            audioSessionQueue.async { [weak self] in
                guard let self = self else {
                    continuation.resume(throwing: VoiceError.audioSessionFailed)
                    return
                }

                do {
                    try self.audioSession.setCategory(.playAndRecord, mode: .spokenAudio, options: [.duckOthers, .allowBluetooth, .allowBluetoothA2DP, .allowAirPlay])
                    try self.audioSession.setActive(true, options: .notifyOthersOnDeactivation)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Cleanup

    public func stopAll() {
        stopListening()
        audioPlayer?.stop()
        audioPlayer = nil
        piperSynthesizer = nil
        audioEngine.stop()
        inputNode.removeTap(onBus: 0)

        Task { @MainActor in
            self.isListening = false
            self.isSpeaking = false
            self.isProcessing = false
        }
    }

    deinit {
        stopAll()
    }
}

// MARK: - Supporting Types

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

// MARK: - Speech Delegate

private final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    private let onFinish: () -> Void
    private let onError: (Error) -> Void

    init(onFinish: @escaping () -> Void, onError: @escaping (Error) -> Void) {
        self.onFinish = onFinish
        self.onError = onError
        super.init()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        onFinish()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        onFinish()
    }
}

// MARK: - Audio Player Delegate

private final class AudioPlayerDelegate: NSObject, AVAudioPlayerDelegate {
    private let onFinish: () -> Void
    private let onError: (Error) -> Void

    init(onFinish: @escaping () -> Void, onError: @escaping (Error) -> Void) {
        self.onFinish = onFinish
        self.onError = onError
        super.init()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if flag {
            onFinish()
        } else {
            onError(VoiceError.synthesisFailed("Playback failed"))
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        onError(error ?? VoiceError.synthesisFailed("Audio decode error"))
    }
}

// MARK: - Piper Synthesizer (Wrapper)

public final class PiperSynthesizer {
    private let modelPath: String
    private let handle: OpaquePointer?

    public var rate: Float = 1.0

    public init(modelPath: String) throws {
        self.modelPath = modelPath
        // Note: Actual Piper C API integration would go here
        // This is a placeholder for the actual C API integration
        self.handle = nil
        print("[Piper] Initialized with model: \(modelPath)")
    }

    public func synthesize(_ text: String, voice: String = "default", rate: Float = 1.0) throws -> Data {
        // Placeholder - actual implementation would call Piper C API
        // For now, return empty data to trigger fallback
        throw VoiceError.piperNotAvailable
    }

    deinit {
        // Cleanup C resources if any
    }
}