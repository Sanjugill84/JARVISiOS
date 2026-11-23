import Foundation
import Combine
import OSLog
import CoreData

@MainActor
public final class RAGService: ObservableObject {
    public static let shared = RAGService()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "RAGService")

    // Configuration
    @Published public var isIndexing = false
    @Published public var indexingProgress: Double = 0
    @Published public var indexedDocumentCount = 0
    @Published public var lastIndexedAt: Date?

    // Configuration
    @Published public var chunkSize = 512
    @Published public var chunkOverlap = 50
    @Published public var maxResults = 5
    @Published public var similarityThreshold = 0.7

    // Embedding model
    private let embeddingModel = "nomic-embed-text"
    private let ollamaURL = "http://127.0.0.1:11434"

    // Vector store (in-memory for now, can be replaced with Core Data + vector extension)
    private var documents: [RAGDocument] = []
    private var embeddings: [[Float]] = []

    // Document processing queue
    private let processingQueue = DispatchQueue(label: "com.jarvis.rag.processing", qos: .userInitiated)

    private init() {
        loadIndex()
    }

    // MARK: - Document Management

    public func addDocument(_ document: RAGDocument) async {
        documents.append(document)
        await indexDocument(document)
        await saveIndex()
    }

    public func addDocuments(_ newDocuments: [RAGDocument]) async {
        for doc in newDocuments {
            documents.append(doc)
            await indexDocument(doc)
        }
        await saveIndex()
    }

    public func removeDocument(id: UUID) async {
        documents.removeAll { $0.id == id }
        rebuildEmbeddings()
        await saveIndex()
    }

    public func clearIndex() {
        documents.removeAll()
        embeddings.removeAll()
        indexedDocumentCount = 0
        saveIndex()
    }

    // MARK: - Document Processing

    private func indexDocument(_ document: RAGDocument) async {
        let chunks = chunkText(document.content)

        for (index, chunk) in chunks.enumerated() {
            let embedding = await generateEmbedding(for: chunk)

            let chunkDoc = RAGDocument(
                id: UUID(),
                title: "\(document.title) - Part \(index + 1)/\(chunks.count)",
                content: chunk,
                source: document.source,
                sourceID: document.id,
                chunkIndex: index,
                totalChunks: chunks.count,
                metadata: document.metadata,
                embedding: embedding,
                createdAt: Date()
            )

            documents.append(chunkDoc)
            embeddings.append(embedding)
        }

        await MainActor.run {
            self.indexedDocumentCount = self.documents.count
            self.lastIndexedAt = Date()
        }
    }

    private func chunkText(_ text: String) -> [String] {
        let words = text.split(separator: " ")
        var chunks: [String] = []
        var currentChunk: [String] = []
        var currentLength = 0

        for word in words {
            let wordLength = word.count + 1 // +1 for space
            if currentLength + wordLength > chunkSize && !currentChunk.isEmpty {
                chunks.append(currentChunk.joined(separator: " "))
                // Overlap: keep last few words
                let overlapWords = min(chunkOverlap / 5, currentChunk.count)
                currentChunk = Array(currentChunk.suffix(overlapWords))
                currentLength = currentChunk.joined(separator: " ").count
            }
            currentChunk.append(String(word))
            currentLength += wordLength
        }

        if !currentChunk.isEmpty {
            chunks.append(currentChunk.joined(separator: " "))
        }

        return chunks.isEmpty ? [text] : chunks
    }

    // MARK: - Embedding Generation

    private func generateEmbedding(for text: String) async -> [Float] {
        let url = URL(string: "\(ollamaURL)/api/embeddings")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode([
            "model": embeddingModel,
            "prompt": text
        ])

        do {
            let (data, _) = try await URLSession.shared.data(for: URLRequest(url: url))
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let embedding = json["embedding"] as? [Double] {
                return embedding.map { Float($0) }
            }
        } catch {
            logger.warning("Embedding generation failed: \(error)")
        }

        // Fallback: random embedding (for testing)
        return (0..<768).map { _ in Float.random(in: -1...1) }
    }

    public func generateEmbedding(for text: String) async -> [Float] {
        return await generateEmbedding(for: text)
    }

    // MARK: - Search

    public func search(query: String, limit: Int? = nil, threshold: Float? = nil) async -> [RAGSearchResult] {
        let queryEmbedding = await generateEmbedding(for: query)
        let limit = limit ?? maxResults
        let threshold = threshold ?? similarityThreshold

        var results: [(RAGDocument, Float)] = []

        for (index, doc) in documents.enumerated() {
            guard index < embeddings.count else { continue }
            let similarity = cosineSimilarity(queryEmbedding, embeddings[index])
            if similarity >= threshold {
                results.append((documents[index], similarity))
            }
        }

        results.sort { $0.1 > $1.1 }

        return results.prefix(limit).map { doc, score in
            RAGSearchResult(
                document: $0,
                score: score,
                snippet: extractSnippet(from: $0.content, query: query)
            )
        }
    }

    private func cosineSimilarity(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0 }

        var dotProduct: Float = 0
        var normA: Float = 0
        var normB: Float = 0

        for i in 0..<a.count {
            dotProduct += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }

        let magnitude = sqrt(normA) * sqrt(normB)
        guard magnitude > 0 else { return 0 }
        return dotProduct / magnitude
    }

    private func extractSnippet(from text: String, query: String) -> String {
        let sentences = text.split(separator: ".")
        let queryWords = Set(query.lowercased().split(separator: " "))

        var bestSentence = ""
        var maxMatches = 0

        for sentence in sentences {
            let words = Set(sentence.lowercased().split(separator: " "))
            let matches = words.intersection(queryWords).count
            if matches > maxMatches {
                maxMatches = matches
                bestSentence = String(sentence).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        return bestSentence.isEmpty ? String(text.prefix(200)) : bestSentence
    }

    // MARK: - Index Persistence

    private func saveIndex() {
        do {
            let data = try JSONEncoder().encode(documents)
            try data.write(to: indexFileURL())
            logger.info("Saved RAG index with \(documents.count) documents")
        } catch {
            logger.error("Failed to save RAG index: \(error)")
        }
    }

    private func loadIndex() {
        let url = indexFileURL()
        guard FileManager.default.fileExists(atPath: url.path) else {
            logger.info("No existing RAG index found")
            return
        }

        do {
            let data = try Data(contentsOf: url)
            documents = try JSONDecoder().decode([RAGDocument].self, from: data)
            rebuildEmbeddings()
            indexedDocumentCount = documents.count
            logger.info("Loaded RAG index with \(documents.count) documents")
        } catch {
            logger.error("Failed to load RAG index: \(error)")
        }
    }

    private func rebuildEmbeddings() {
        // Note: In production, we'd store embeddings separately
        // For now, we'll regenerate on demand
        embeddings = []
    }

    private func indexFileURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("rag_index.json")
    }

    // MARK: - Document Ingestion Helpers

    public func ingestFile(at url: URL) async throws -> RAGDocument {
        let content: String

        if url.pathExtension.lowercased() == "pdf" {
            // PDF parsing would go here
            throw RAGError.notImplemented("PDF parsing not implemented")
        } else if url.pathExtension.lowercased() == "txt" || url.pathExtension.lowercased() == "md" {
            let content = try String(contentsOf: url, encoding: .utf8)
            return await ingestText(content, source: url.lastPathComponent)
        } else {
            throw RAGError.unsupportedFormat
        }
    }

    public func ingestText(_ text: String, source: String, metadata: [String: String] = [:]) async -> RAGDocument {
        let document = RAGDocument(
            id: UUID(),
            title: source,
            content: text,
            source: source,
            metadata: metadata,
            embedding: [],
            createdAt: Date()
        )

        await addDocument(document)
        return document
    }

    public func ingestDirectory(at url: URL) async throws -> [RAGDocument] {
        let fileManager = FileManager.default
        let supportedExtensions = ["txt", "md", "pdf", "rtf"]

        let files = try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: [.pathExtensionKey])
            .filter { supportedExtensions.contains($0.pathExtension.lowercased()) }

        var documents: [RAGDocument] = []

        for file in files {
            do {
                let doc = try await ingestFile(at: file)
                documents.append(doc)
            } catch {
                logger.warning("Failed to ingest \(file.lastPathComponent): \(error)")
            }
        }

        return documents
    }

    // MARK: - Statistics

    public func getStats() -> RAGStats {
        RAGStats(
            documentCount: documents.count,
            totalChunks: documents.count,
            totalCharacters: documents.reduce(0) { $0 + $1.content.count },
            lastIndexed: lastIndexedAt,
            indexedDocumentCount: indexedDocumentCount
        )
    }
}

// MARK: - Models

public struct RAGDocument: Identifiable, Codable, Sendable {
    public let id: UUID
    public let title: String
    public let content: String
    public let source: String
    public let sourceID: UUID?
    public let chunkIndex: Int
    public let totalChunks: Int
    public let metadata: [String: String]
    public let embedding: [Float]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        content: String,
        source: String,
        sourceID: UUID? = nil,
        chunkIndex: Int = 0,
        totalChunks: Int = 1,
        metadata: [String: String] = [:],
        embedding: [Float] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.source = source
        self.sourceID = sourceID
        self.chunkIndex = chunkIndex
        self.totalChunks = totalChunks
        self.metadata = metadata
        self.embedding = embedding
        self.createdAt = createdAt
    }
}

public struct RAGSearchResult: Identifiable, Sendable {
    public let id = UUID()
    public let document: RAGDocument
    public let score: Float
    public let snippet: String

    public var displayText: String {
        "\(document.title) (score: \(String(format: "%.2f", score)))\n\(snippet)"
    }
}

public struct RAGStats: Sendable {
    public let documentCount: Int
    public let totalChunks: Int
    public let totalCharacters: Int
    public let lastIndexed: Date?
    public let indexedDocumentCount: Int
}

public enum RAGError: LocalizedError, Sendable {
    case unsupportedFormat
    case notImplemented(String)
    case embeddingFailed(String)
    case indexCorrupted
    case storageFull

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat: return "Unsupported file format"
        case .notImplemented(let msg): return "Not implemented: \(msg)"
        case .embeddingFailed(let msg): return "Embedding failed: \(msg)"
        case .indexCorrupted: return "Index corrupted"
        case .storageFull: return "Storage full"
        }
    }
}

// MARK: - Document Ingestion Extensions

extension RAGService {
    public func ingestFromClipboard() async {
        guard let string = UIPasteboard.general.string, !string.isEmpty else { return }
        await ingestText(string, source: "clipboard", metadata: ["source": "clipboard"])
    }

    public func ingestFromShareSheet(_ items: [Any]) async {
        for item in items {
            if let text = item as? String {
                await ingestText(text, source: "share_sheet")
            } else if let url = item as? URL {
                try? await ingestFile(at: url)
            }
        }
    }

    public func ingestWebPage(url: URL) async throws {
        // In production, fetch and parse HTML
        throw RAGError.notImplemented("Web page ingestion")
    }
}

// MARK: - Advanced Search

extension RAGService {
    public func hybridSearch(query: String, limit: Int = 5) async -> [RAGSearchResult] {
        // Combine vector search with keyword search
        let vectorResults = await search(query: query, limit: limit * 2)
        // In production, add BM25 keyword search and combine
        return Array(vectorResults.prefix(limit))
    }

    public func searchBySource(_ source: String, query: String, limit: Int = 5) async -> [RAGSearchResult] {
        let allResults = await search(query: query, limit: limit * 2)
        return allResults.filter { $0.document.source == source }.prefix(limit).map { $0 }
    }

    public func getDocumentContext(documentID: UUID, contextWindow: Int = 2) async -> String? {
        guard let index = documents.firstIndex(where: { $0.id == documentID }) else { return nil }

        let start = max(0, index - contextWindow)
        let end = min(documents.count, index + contextWindow + 1)

        return documents[start..<end].map { $0.content }.joined(separator: "\n\n")
    }
}