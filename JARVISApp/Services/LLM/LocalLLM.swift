import Foundation
import Combine
import OSLog

@MainActor
public final class LocalLLM: ObservableObject {
    public static let shared = LocalLLM()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "LocalLLM")

    @Published public private(set) var isModelLoaded = false
    @Published public private(set) var isGenerating = false
    @Published public private(set) var currentModel: ModelInfo?
    @Published public private(set) var generationProgress: Double = 0
    @Published public private(set) var tokensGenerated = 0
    @Published public private(set) var tokensPerSecond: Double = 0
    @Published public private(set) var errorMessage: String?

    // Model management
    @Published public var availableModels: [ModelInfo] = []
    @Published public var selectedModel: ModelInfo?

    private let modelQueue = DispatchQueue(label: "com.jarvis.llm", qos: .userInitiated)
    private var llamaContext: LlamaContext?
    private var generationTask: Task<Void, Never>?

    // Model storage
    private let modelsDirectory: URL

    private override init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.modelsDirectory = documents.appendingPathComponent("Models", isDirectory: true)
        createModelsDirectoryIfNeeded()
        discoverModels()
    }

    // MARK: - Model Management

    private func createModelsDirectoryIfNeeded() {
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
    }

    public func discoverModels() {
        let fileManager = FileManager.default
        let modelExtensions = ["gguf", "ggml", "bin"]

        do {
            let files = try FileManager.default.contentsOfDirectory(at: modelsDirectory, includingPropertiesForKeys: [.fileSizeKey, .creationDateKey])
            let models = files.compactMap { url -> ModelInfo? in
                guard modelExtensions.contains(url.pathExtension.lowercased()) else { return nil }

                let attrs = try? url.resourceValues(forKeys: [.fileSizeKey, .creationDateKey])
                let size = attrs?.fileSize ?? 0
                let created = attrs?.creationDate ?? Date()

                let name = url.deletingPathExtension().lastPathComponent
                let format = ModelFormat(rawValue: url.pathExtension.lowercased()) ?? .gguf

                // Estimate parameters from filename
                let parameters = estimateParameters(from: url.lastPathComponent)
                let quantization = estimateQuantization(from: url.lastPathComponent)

                return ModelInfo(
                    id: UUID(),
                    name: name,
                    fileName: url.lastPathComponent,
                    localPath: url.path,
                    format: format,
                    size: Int64(size),
                    parameters: parameters,
                    quantization: quantization,
                    createdAt: created,
                    isDownloaded: true
                )
            }
            self.availableModels = models.sorted { $0.name < $1.name }

            if selectedModel == nil {
                self.selectedModel = availableModels.first
            }
        } catch {
            logger.error("Failed to discover models: \(error.localizedDescription)")
        }
    }

    private func estimateParameters(from filename: String) -> ModelParameters {
        let lower = filename.lowercased()
        if lower.contains("7b") || lower.contains("7-b") { return .sevenB }
        if lower.contains("13b") || lower.contains("13-b") { return .thirteenB }
        if lower.contains("3b") || lower.contains("3-b") || lower.contains("phi-3") { return .threeB }
        if lower.contains("1b") || lower.contains("1-b") { return .oneB }
        if lower.contains("0.5b") || lower.contains("0.5-b") { return .halfB }
        return .unknown
    }

    private func estimateQuantization(from filename: String) -> Quantization {
        let lower = filename.lowercased()
        if lower.contains("q8") { return .q8 }
        if lower.contains("q6") { return .q6 }
        if lower.contains("q5") { return .q5 }
        if lower.contains("q4") { return .q4 }
        if lower.contains("q3") { return .q3 }
        if lower.contains("q2") { return .q2 }
        return .unknown
    }

    // MARK: - Model Loading

    public func loadModel(_ model: ModelInfo) async throws {
        guard !isModelLoaded || currentModel?.id != model.id else { return }

        await MainActor.run {
            self.isGenerating = true
            self.errorMessage = nil
        }

        do {
            let context = try await loadModelAsync(model: model)

            await MainActor.run {
                self.llamaContext = context
                self.currentModel = model
                self.isModelLoaded = true
                self.isGenerating = false
                self.selectedModel = model
                self.errorMessage = nil
            }

            logger.info("Loaded model: \(model.name)")
        } catch {
            await MainActor.run {
                self.isGenerating = false
                self.errorMessage = error.localizedDescription
            }
            throw error
        }
    }

    private func loadModelAsync(model: ModelInfo) async throws -> LlamaContext {
        return try await withCheckedThrowingContinuation { continuation in
            modelQueue.async {
                do {
                    let context = try LlamaContext(
                        modelPath: model.localPath,
                        contextSize: 4096,
                        gpuLayers: 35, // Metal GPU layers
                        seed: UInt32.random(in: 0..<UInt32.max)
                    )
                    continuation.resume(returning: context)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public func unloadModel() {
        llamaContext = nil
        currentModel = nil
        isModelLoaded = false
        logger.info("Model unloaded")
    }

    // MARK: - Text Generation

    public func generate(
        prompt: String,
        systemPrompt: String? = nil,
        maxTokens: Int = 512,
        temperature: Double = 0.7,
        topP: Double = 0.9,
        topK: Int = 40,
        stopSequences: [String] = ["<|end|>", "<|user|>", "<|assistant|>"],
        onToken: @escaping (String) -> Void,
        onComplete: @escaping (String) -> Void,
        onError: @escaping (Error) -> Void
    ) {
        guard let context = llamaContext else {
            onError(LLMError.modelNotLoaded)
            return
        }

        generationTask?.cancel()
        generationTask = Task { @MainActor in
            await MainActor.run {
                self.isGenerating = true
                self.generationProgress = 0
                self.tokensGenerated = 0
                self.tokensPerSecond = 0
                self.errorMessage = nil
            }

            let startTime = CFAbsoluteTimeGetCurrent()
            var generatedText = ""
            var tokenCount = 0

            do {
                let fullPrompt = buildPrompt(userMessage: prompt, systemPrompt: systemPrompt)

                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    self.llamaContext?.generate(
                        prompt: fullPrompt,
                        maxTokens: maxTokens,
                        temperature: Float(temperature),
                        topP: Float(topP),
                        topK: Int32(topK),
                        stopSequences: stopSequences,
                        onToken: { token in
                            Task { @MainActor in
                                generatedText += token
                                tokenCount += 1
                                self.tokensGenerated = tokenCount

                                let elapsed = CFAbsoluteTimeGetCurrent() - startTime
                                if elapsed > 0 {
                                    self.tokensPerSecond = Double(tokenCount) / elapsed
                                }
                                self.generationProgress = min(1.0, Double(tokenCount) / Double(maxTokens))

                                onToken(token)
                            }
                        },
                        onComplete: { fullText in
                            generatedText = fullText
                            continuation.resume()
                        },
                        onError: { error in
                            continuation.resume(throwing: error)
                        }
                    )
                } catch {
                    continuation.resume(throwing: error)
                }

                await MainActor.run {
                    self.isGenerating = false
                    self.generationProgress = 1.0
                    onComplete(generatedText)
                }
            } catch {
                await MainActor.run {
                    self.isGenerating = false
                    self.errorMessage = error.localizedDescription
                }
                onError(error)
            }
        }
    }

    public func cancelGeneration() {
        generationTask?.cancel()
        llamaContext?.cancelGeneration()
        Task { @MainActor in
            self.isGenerating = false
        }
    }

    private func buildPrompt(userMessage: String, systemPrompt: String?) -> String {
        var prompt = ""

        if let system = systemPrompt, !system.isEmpty {
            prompt += "<|system|>\n\(system)\n"
        }

        prompt += "<|user|>\n\(userMessage)\n<|assistant|>\n"
        return prompt
    }

    // MARK: - Model Download

    public func downloadModel(from url: URL, filename: String, progress: @escaping (Double) -> Void) async throws -> ModelInfo {
        let destination = modelsDirectory.appendingPathComponent(filename)

        let (asyncBytes, response) = try await URLSession.shared.bytes(from: url)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw LLMError.downloadFailed("HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)")
        }

        let expectedLength = response.expectedContentLength > 0 ? Int(response.expectedContentLength) : 0
        var receivedBytes = 0
        var data = Data()

        for try await byte in asyncBytes {
            data.append(byte)
            receivedBytes += 1

            if expectedLength > 0 {
                await MainActor.run {
                    self.generationProgress = Double(receivedBytes) / Double(expectedLength)
                }
            }

            // Write in chunks to avoid memory issues
            if data.count > 1024 * 1024 { // 1MB chunks
                try data.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("download.tmp"), options: .atomic)
                data.removeAll()
            }
        }

        try data.write(to: destination, options: .atomic)

        await MainActor.run {
            self.discoverModels()
        }

        return ModelInfo(
            id: UUID(),
            name: URL(fileURLWithPath: filename).deletingPathExtension().lastPathComponent,
            fileName: filename,
            localPath: destination.path,
            format: .gguf,
            size: Int64(data.count),
            parameters: .unknown,
            quantization: .unknown,
            createdAt: Date(),
            isDownloaded: true
        )
    }

    // MARK: - Model Deletion

    public func deleteModel(_ model: ModelInfo) throws {
        try FileManager.default.removeItem(atPath: model.localPath)
        availableModels.removeAll { $0.id == model.id }

        if currentModel?.id == model.id {
            unloadModel()
        }
    }

    // MARK: - Model Info

    public func getModelInfo(_ model: ModelInfo) -> String {
        var info = """
        **\(model.name)**
        - Format: \(model.format.rawValue.uppercased())
        - Parameters: \(model.parameters.displayName)
        - Quantization: \(model.quantization.rawValue.uppercased())
        - Size: \(ByteCountFormatter.string(fromByteCount: model.size, countStyle: .file))
        - Path: \(model.localPath)
        """
        return info
    }
}

// MARK: - Model Info

public struct ModelInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let fileName: String
    public let localPath: String
    public let format: ModelFormat
    public let size: Int64
    public let parameters: ModelParameters
    public let quantization: Quantization
    public let createdAt: Date
    public let isDownloaded: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        fileName: String,
        localPath: String,
        format: ModelFormat,
        size: Int64,
        parameters: ModelParameters,
        quantization: Quantization,
        createdAt: Date = Date(),
        isDownloaded: Bool = true
    ) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.localPath = localPath
        self.format = format
        self.size = size
        self.parameters = parameters
        self.quantization = quantization
        self.createdAt = createdAt
        self.isDownloaded = isDownloaded
    }

    public var displayName: String {
        "\(name) (\(parameters.displayName), \(quantization.rawValue.uppercased()))"
    }
}

public enum ModelFormat: String, Codable, CaseIterable, Sendable {
    case gguf = "gguf"
    case ggml = "ggml"
    case mlx = "mlx"
    case bin = "bin"

    public var displayName: String { rawValue.uppercased() }
}

public enum ModelParameters: String, Codable, CaseIterable, Sendable {
    case halfB = "0.5B"
    case oneB = "1B"
    case threeB = "3B"
    case sevenB = "7B"
    case thirteenB = "13B"
    case unknown = "?"

    public var displayName: String { rawValue }
    public var approximateSizeGB: Double {
        switch self {
        case .halfB: return 0.5
        case .oneB: return 1.0
        case .threeB: return 2.0
        case .sevenB: return 4.5
        case .thirteenB: return 8.0
        case .unknown: return 0
        }
    }
}

public enum Quantization: String, Codable, CaseIterable, Sendable {
    case q2 = "q2_k"
    case q3 = "q3_k"
    case q4 = "q4_k_m"
    case q5 = "q5_k_m"
    case q6 = "q6_k"
    case q8 = "q8_0"
    case unknown = "?"

    public var displayName: String { rawValue }
    public var qualityScore: Int {
        switch self {
        case .q8: return 10
        case .q6: return 8
        case .q5: return 6
        case .q4: return 4
        case .q3: return 2
        case .q2: return 1
        case .unknown: return 0
        }
    }
}

public enum ModelParameters: String, Codable, CaseIterable, Sendable {
    case halfB = "0.5B"
    case oneB = "1B"
    case threeB = "3B"
    case sevenB = "7B"
    case thirteenB = "13B"
    case unknown = "?"

    public var displayName: String { rawValue }
}

// MARK: - Llama Context (Swift Wrapper)

public final class LlamaContext {
    private let contextHandle: OpaquePointer?
    private let modelPath: String

    public init(modelPath: String, contextSize: Int = 4096, gpuLayers: Int = 35, seed: UInt32) throws {
        // Placeholder for actual llama.cpp Swift binding
        // In production, use llama.cpp Swift bindings or MLX
        self.handle = nil
        logger.info("Initialized LLM context for: \(modelPath)")
        throw LLMError.notImplemented("Use llama.cpp Swift bindings or MLX")
    }

    public func generate(
        prompt: String,
        maxTokens: Int,
        temperature: Float,
        topP: Float,
        topK: Int32,
        stopSequences: [String],
        onToken: @escaping (String) -> Void,
        onComplete: @escaping (String) -> Void,
        onError: @escaping (Error) -> Void
    ) {
        // Placeholder - actual implementation uses llama.cpp Swift bindings
        logger.warning("LLM generation not implemented - use MLX or llama.cpp Swift bindings")
    }

    public func cancelGeneration() {
        // Cancel generation
    }

    deinit {
        // Cleanup
    }
}

// MARK: - Errors

public enum LLMError: LocalizedError, Sendable {
    case modelNotLoaded
    case modelNotFound
    case downloadFailed(String)
    case loadFailed(String)
    case generationFailed(String)
    case notImplemented(String)
    case invalidModelFormat
    case insufficientMemory

    public var errorDescription: String? {
        switch self {
        case .modelNotLoaded: return "No model loaded"
        case .modelNotFound: return "Model file not found"
        case .downloadFailed(let msg): return "Download failed: \(msg)"
        case .loadFailed(let msg): return "Failed to load model: \(msg)"
        case .generationFailed(let msg): return "Generation failed: \(msg)"
        case .notImplemented(let msg): return "Not implemented: \(msg)"
        case .invalidModelFormat: return "Invalid model format"
        case .insufficientMemory: return "Insufficient memory to load model"
        }
    }
}