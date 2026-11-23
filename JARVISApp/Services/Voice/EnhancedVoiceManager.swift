import Foundation
import AVFoundation
import Speech
import AVFAudio
import Combine
import OSLog

@MainActor
public final class EnhancedVoiceManager: ObservableObject {
    public static let shared = EnhancedVoiceManager()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "EnhancedVoiceManager")

    // Core components
    private let toolRegistry = ToolRegistry.shared
    private let localLLM = LocalLLM.shared
    private let serverSync = ServerSync.shared
    private let ragService = RAGService.shared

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
    @Published public private(set) var currentMode: VoiceMode = .idle

    // Callbacks
    public var onTranscriptionUpdate: ((String, Bool) -> Void)?
    public var onSpeechStart: (() -> Void)?
    public var onSpeechEnd: ((String) -> Void)?
    public var onError: ((Error) -> Void)?
    public var onPermissionChange: ((PermissionStatus) -> Void)?
    public var onToolExecution: ((String, ToolResult) -> Void)?
    public var onRAGResults: (([RAGSearchResult]) -> Void)?

    // Configuration
    @Published public var settings: VoiceSettings = VoiceSettings() {
        didSet {
            applySettings()
        }
    }

    // Conversation
    private var conversationHistory: [Message] = []
    private let maxHistoryLength = 20
    private var currentSessionID = UUID().uuidString

    // RAG
    private var lastRAGQuery: String?
    private var lastRAGResults: [RAGSearchResult] = []

    // Voice Activity Detection
    private var vadThreshold: Float = 0.5
    private var silenceTimeout: TimeInterval = 2.0
    private var lastSpeechTime: Date?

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
        do {
            try audioSession.setCategory(.playAndRecord, mode: .spokenAudio, options: [.duckOthers, .allowBluetooth, .allowBluetoothA2DP, .allowAirPlay])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            logger.info("Audio session configured successfully")
        } catch {
            logger.error("Failed to configure audio session: \(error.localizedDescription)")
            errorMessage = "Audio session setup failed: \(error.localizedDescription)"
        }
    }

    private func loadPiperModel() {
        // Load Piper model from bundle or documents
        let bundle = Bundle.main
        let modelNames = [
            "hi_IN-priyamvada-medium.onnx",
            "hi_IN-priyamvada.onnx",
            "en_US-lessac-medium.onnx"
        ]

        for name in modelNames {
            if let path = Bundle.main.path(forResource: name, ofType: nil) {
                self.piperModelPath = path
                logger.info("Found Piper model: \(name)")
                break
            }
        }

        if piperModelPath == nil {
            // Try documents directory
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let modelURL = docs.appendingPathComponent("hi_IN-priyamvada-medium.onnx")
            if FileManager.default.fileExists(atPath: modelURL.path) {
                piperModelPath = modelURL.path
                logger.info("Found Piper model in documents")
            }
        }

        if let path = piperModelPath {
            initializePiper(path: path)
        }
    }

    private var piperModelPath: String?

    private func initializePiper(path: String) {
        do {
            self.piperSynthesizer = try PiperSynthesizer(modelPath: path)
            logger.info("Piper synthesizer initialized")
        } catch {
            logger.error("Failed to initialize Piper: \(error)")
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

        permissionStatus = status
        onPermissionChange?(status)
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

        currentTranscription = ""
        errorMessage = nil
        lastSpeechTime = Date()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = true

        if #available(iOS 17.0, *) {
            request.addsSpokenPunctuation = true
        }

        recognitionRequest = request

        let inputFormat = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
            self?.processAudioBuffer(buffer)
        }

        recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                self?.handleRecognitionResult(result, error: error)
            }
        }

        audioEngine.prepare()
        try audioEngine.start()

        await MainActor.run {
            self.isListening = true
            self.currentMode = .listening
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
            self.currentMode = .idle
        }

        logger.info("Stopped listening")
    }

    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        // Voice Activity Detection
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let frameLength = Int(buffer.frameLength)

        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) {
            sum += abs(channelData[i])
        }
        let rms = sum / Float(buffer.frameLength)

        let now = Date()
        if rms > vadThreshold {
            lastSpeechTime = now
        } else if let lastSpeech = lastSpeechTime,
                  now.timeIntervalSince(lastSpeech) > silenceTimeout {
            // Silence timeout - stop listening
            Task { @MainActor in
                if self.isListening {
                    self.stopListening()
                }
            }
        }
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
                self.currentMode = .processing
                self.onSpeechEnd?(transcription)

                // Process the final transcription
                Task {
                    await self.processUserInput(transcription)
                }
            }
        }
    }

    // MARK: - Process User Input (with RAG + Tools + LLM)

    private func processUserInput(_ text: String) async {
        await MainActor.run {
            self.isProcessing = true
            self.currentMode = .processing
        }

        // Add to conversation history
        let userMessage = Message(role: .user, content: text)
        conversationHistory.append(userMessage)
        if conversationHistory.count > maxHistoryLength {
            conversationHistory.removeFirst(conversationHistory.count - maxHistoryLength)
        }

        // Check for RAG query
        let ragResults = await ragService.search(query: text, limit: 3)
        if !ragResults.isEmpty {
            await MainActor.run {
                self.lastRAGQuery = text
                self.lastRAGResults = ragResults
            }
            self.onRAGResults?(ragResults)
        }

        // Get available tools for LLM
        let toolDefinitions = toolRegistry.getToolDefinitionsForLLM()

        // Build context with RAG results
        let ragContext = ragResults.isEmpty ? "" : "\n\nRelevant context:\n" + ragResults.map { "\($0.document.title): \($0.snippet)" }.joined(separator: "\n\n")

        // Prepare messages for LLM
        var messages: [[String: Any]] = []

        // System prompt
        var systemPrompt = settings.systemPrompt.isEmpty ? defaultSystemPrompt : settings.systemPrompt
        if !ragResults.isEmpty {
            systemPrompt += "\n\nRelevant context from knowledge base:\n" + ragResults.map { "\($0.document.title): \($0.snippet)" }.joined(separator: "\n\n")
        }

        messages.append(["role": "system", "content": systemPrompt])

        // Add conversation history
        for msg in conversationHistory.suffix(10) {
            messages.append(["role": msg.role.rawValue, "content": msg.content])
        }

        // Current user message
        messages.append(["role": "user", "content": text])

        do {
            if localLLM.isModelLoaded {
                // Use local LLM with tools
                await generateWithLocalLLM(messages: messages, toolDefinitions: toolRegistry.getToolDefinitionsForLLM())
            } else {
                // Use server with tools
                await generateWithServer(messages: messages, toolDefinitions: toolRegistry.getToolDefinitionsForLLM())
            }
        } catch {
            logger.error("Generation failed: \(error)")
            await handleError(error)
        }
    }

    private func generateWithLocalLLM(messages: [[String: Any]], toolDefinitions: [[String: Any]]) async {
        await MainActor.run {
            self.isProcessing = true
            self.currentMode = .processing
        }

        let tools = toolRegistry.getEnabledTools().map { $0.schema }

        await localLLM.generate(
            prompt: buildPrompt(from: messages),
            systemPrompt: nil,
            maxTokens: settings.maxTokens,
            temperature: settings.temperature,
            tools: tools,
            onToken: { token in
                Task { @MainActor in
                    self.handleStreamingToken(token)
                }
            },
            onComplete: { fullText in
                Task { @MainActor in
                    self.handleCompleteResponse(fullText)
                }
            },
            onError: { error in
                Task { @MainActor in
                    self.handleError(error)
                }
            }
        )
    }

    private func generateWithServer(messages: [[String: Any]], toolDefinitions: [[String: Any]]) async {
        await MainActor.run {
            self.isProcessing = true
            self.currentMode = .processing
        }

        await serverSync.streamChat(messages: messages, tools: toolDefinitions) { event in
            Task { @MainActor in
                self.handleStreamEvent(event)
            }
        }
    }

    private func handleStreamingToken(_ token: String) {
        currentTranscription += token
        onTranscriptionUpdate?(token, false)
    }

    private func handleStreamEvent(_ event: StreamEvent) {
        switch event.type {
        case "delta":
            if let text = event.text {
                currentTranscription += text
                onTranscriptionUpdate?(text, false)
            }
        case "done":
            if let text = event.text {
                handleCompleteResponse(text)
            }
            isProcessing = false
            currentMode = .idle
        case "error":
            if let error = event.error {
                handleError(VoiceError.synthesisFailed(event.error ?? "Unknown error"))
            }
            isProcessing = false
            currentMode = .idle
        case "tool_call":
            if let toolName = event.toolName, let args = event.arguments {
                executeTool(name: toolName, arguments: args)
            }
        default:
            break
        }
    }

    private func executeTool(name: String, arguments: [String: Any]) {
        Task {
            do {
                let result = try await toolRegistry.executeTool(name, arguments: arguments)
                await MainActor.run {
                    self.onToolExecution?(name, result)
                }
                // Feed tool result back to LLM
                // In production, this would continue the conversation
            } catch {
                logger.error("Tool execution failed: \(error)")
            }
        }
    }

    private func handleCompleteResponse(_ text: String) {
        isProcessing = false
        currentMode = .speaking
        onSpeechEnd?(text)

        // Add to conversation history
        let assistantMessage = Message(role: .assistant, content: text)
        conversationHistory.append(assistantMessage)

        // Speak the response
        speak(text)

        isProcessing = false
        currentMode = .idle
    }

    private func handleStreamEvent(_ event: StreamEvent) {
        switch event.type {
        case "delta":
            if let text = event.text {
                handleStreamingToken(text)
            }
        case "done":
            if let text = event.text {
                handleCompleteResponse(text)
            }
            isProcessing = false
            currentMode = .idle
        case "error":
            if let error = event.error {
                handleError(VoiceError.synthesisFailed(event.error ?? "Unknown error"))
            }
            isProcessing = false
            currentMode = .idle
        case "tool_call":
            if let toolName = event.toolName, let args = event.arguments {
                executeTool(name: toolName, arguments: args)
            }
        default:
            break
        }
    }

    private func handleError(_ error: Error) {
        logger.error("Voice error: \(error)")
        errorMessage = error.localizedDescription
        onError?(error)
        isProcessing = false
        currentMode = .error
    }

    // MARK: - TTS

    public func speak(_ text: String) async {
        await MainActor.run {
            self.isSpeaking = true
            self.currentMode = .speaking
        }

        defer {
            Task { @MainActor in
                self.isSpeaking = false
                self.currentMode = .idle
            }
        }

        do {
            if settings.ttsEngine == .piper || settings.ttsEngine == .auto {
                try await synthesizeWithPiper(text)
            } else {
                try await synthesizeWithSystem(text)
            }
        } catch {
            logger.error("TTS failed: \(error)")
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
                    self.logger.error("Piper synthesis failed: \(error)")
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
            delegate = SpeechDelegate(onFinish: {
                continuation.resume()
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
            self.currentMode = .idle
        }
    }

    deinit {
        stopAll()
    }
}

// MARK: - Supporting Types (reuse from VoiceManager)

public enum VoiceMode: String, Codable, Sendable {
    case idle = "idle"
    case listening = "listening"
    case processing = "processing"
    case speaking = "speaking"
    case error = "error"
}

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

// MARK: - Supporting Classes (SpeechDelegate, AudioPlayerDelegate, PiperSynthesizer)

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

// MARK: - Piper Synthesizer (Placeholder)

public final class PiperSynthesizer {
    private let modelPath: String

    public var rate: Float = 1.0

    public init(modelPath: String) throws {
        self.modelPath = modelPath
        print("[Piper] Initialized with model: \(modelPath)")
    }

    public func synthesize(_ text: String, voice: String = "default", rate: Float = 1.0) throws -> Data {
        // Placeholder - actual implementation would call Piper C API
        throw VoiceError.piperNotAvailable
    }
}