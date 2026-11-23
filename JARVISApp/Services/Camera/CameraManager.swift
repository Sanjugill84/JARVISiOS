import Foundation
import AVFoundation
import Vision
import UIKit
import Combine
import OSLog

@MainActor
public final class CameraManager: NSObject, ObservableObject {
    public static let shared = CameraManager()

    private let logger = Logger(subsystem: "com.jarvis.ios", category: "CameraManager")

    private let session = AVCaptureSession()
    private var videoDeviceInput: AVCaptureDeviceInput?
    private var photoOutput = AVCapturePhotoOutput()
    private var videoOutput = AVCaptureMovieFileOutput()

    @Published public private(set) var isSessionRunning = false
    @Published public private(set) var currentDevice: AVCaptureDevice?
    @Published public private(set) var isRecording = false
    @Published public private(set) var flashMode: AVCaptureDevice.FlashMode = .off
    @Published public private(set) var zoomFactor: CGFloat = 1.0
    @Published public private(set) var exposureMode: AVCaptureDevice.ExposureMode = .continuousAutoExposure
    @Published public private(set) var focusMode: AVCaptureDevice.FocusMode = .continuousAutoFocus

    // Vision
    private let visionQueue = DispatchQueue(label: "com.jarvis.vision", qos: .userInitiated)
    private let faceDetector = VNDetectFaceRectanglesRequest()
    private let textRecognizer = VNRecognizeTextRequest()
    private let barcodeDetector = VNDetectBarcodesRequest()

    // Photo capture
    private var photoCompletion: ((Data?) -> Void)?
    private var videoCompletion: ((URL?) -> Void)?

    // Settings
    @Published public var position: AVCaptureDevice.Position = .front
    @Published public var preset: AVCaptureSession.Preset = .hd1280x720
    @Published public var photoFormat: AVFileType = .jpeg
    public var photoQuality: Float = 0.9
    public var enableStabilization = true
    public var enableFaceDetection = true
    public var enableTextRecognition = true
    public var enableBarcodeDetection = true

    // Face detection
    @Published public private(set) var detectedFaces: [VNFaceObservation] = []
    @Published public private(set) var detectedText: [VNRecognizedTextObservation] = []
    @Published public private(set) var detectedBarcodes: [VNBarcodeObservation] = []

    // Preview
    public var previewLayer: AVCaptureVideoPreviewLayer?

    // Completion handlers
    private var faceDetectionCompletion: (([VNFaceObservation]) -> Void)?
    private var textRecognitionCompletion: (([VNRecognizedTextObservation]) -> Void)?
    private var barcodeDetectionCompletion: (([VNBarcodeObservation]) -> Void)?

    private override init() {
        super.init()
        setupSession()
    }

    // MARK: - Session Setup

    private func setupSession() {
        session.beginConfiguration()
        session.sessionPreset = preset

        // Add photo output
        if session.canAddOutput(photoOutput) {
            photoOutput.isHighResolutionCaptureEnabled = true
            photoOutput.maxPhotoQualityPrioritization = .quality
            session.addOutput(photoOutput)
        }

        // Add video output
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        // Video data output for frame processing
        let videoDataOutput = AVCaptureVideoDataOutput()
        videoDataOutput.setSampleBufferDelegate(self, queue: visionQueue)
        videoDataOutput.alwaysDiscardsLateVideoFrames = true
        videoDataOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        if session.canAddOutput(videoDataOutput) {
            session.addOutput(videoDataOutput)
        }

        session.commitConfiguration()
    }

    // MARK: - Session Control

    public func startSession(position: AVCaptureDevice.Position = .front) async throws {
        guard !isSessionRunning else { return }

        // Check authorization
        let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch authStatus {
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            if !granted { throw CameraError.permissionDenied }
        case .denied, .restricted:
            throw CameraError.permissionDenied
        case .authorized:
            break
        @unknown default:
            throw CameraError.permissionDenied
        }

        session.beginConfiguration()

        // Remove existing input
        if let input = videoDeviceInput {
            session.removeInput(input)
        }

        // Add new input
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            throw CameraError.deviceNotFound
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
                videoDeviceInput = input
                currentDevice = device
                self.position = position
            } else {
                throw CameraError.inputFailed
            }
        } catch {
            session.commitConfiguration()
            throw error
        }

        // Configure photo output
        photoOutput.isHighResolutionCaptureEnabled = true
        photoOutput.maxPhotoQualityPrioritization = .quality

        session.commitConfiguration()

        // Configure preview layer
        if previewLayer == nil {
            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.connection?.videoOrientation = .portrait
            previewLayer = preview
        }

        session.startRunning()
        isSessionRunning = true
        self.position = position

        logger.info("Camera session started with \(position == .front ? "front" : "back") camera")
    }

    public func stopSession() {
        session.stopRunning()
        isSessionRunning = false
        logger.info("Camera session stopped")
    }

    public func switchCamera() async throws {
        let newPosition: AVCaptureDevice.Position = position == .front ? .back : .front
        try await startSession(position: newPosition)
    }

    // MARK: - Camera Controls

    public func setZoomFactor(_ factor: CGFloat) {
        guard let device = currentDevice else { return }
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = max(1.0, min(factor, device.activeFormat.videoMaxZoomFactor))
            device.unlockForConfiguration()
        } catch {
            logger.error("Failed to set zoom: \(error)")
        }
    }

    public func setFocusPoint(_ point: CGPoint) {
        guard let device = currentDevice else { return }
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
                device.exposureMode = .autoExpose
            }
            device.unlockForConfiguration()
        } catch {
            logger.error("Failed to set focus: \(error)")
        }
    }

    public func setFlashMode(_ mode: AVCaptureDevice.FlashMode) {
        flashMode = mode
    }

    public func setExposureMode(_ mode: AVCaptureDevice.ExposureMode) {
        guard let device = currentDevice else { return }
        do {
            try device.lockForConfiguration()
            if device.isExposureModeSupported(mode) {
                device.exposureMode = mode
            }
            device.unlockForConfiguration()
        } catch {
            logger.error("Failed to set exposure mode: \(error)")
        }
    }

    public func setFocusMode(_ mode: AVCaptureDevice.FocusMode) {
        guard let device = currentDevice else { return }
        do {
            try device.lockForConfiguration()
            if device.isFocusModeSupported(mode) {
                device.focusMode = mode
            }
            device.unlockForConfiguration()
        } catch {
            logger.error("Failed to set focus mode: \(error)")
        }
    }

    public func setExposureBias(_ bias: Float) {
        guard let device = currentDevice else { return }
        do {
            try device.lockForConfiguration()
            device.setExposureTargetBias(bias) { _ in }
            device.unlockForConfiguration()
        } catch {
            logger.error("Failed to set exposure bias: \(error)")
        }
    }

    // MARK: - Photo Capture

    public func capturePhoto(completion: @escaping (Data?) -> Void) {
        photoCompletion = completion

        let settings = AVCapturePhotoSettings()
        settings.flashMode = flashMode
        settings.isHighResolutionPhotoEnabled = true
        settings.isAutoStillImageStabilizationEnabled = enableStabilization

        if #available(iOS 17.0, *) {
            settings.photoQualityPrioritization = .quality
        }

        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    // MARK: - Video Recording

    public func startRecording(to url: URL, completion: @escaping (URL?) -> Void) {
        guard !isRecording else { return }

        videoCompletion = completion

        let outputURL = url
        videoOutput.startRecording(to: outputURL, recordingDelegate: self)
        isRecording = true
    }

    public func stopRecording() {
        videoOutput.stopRecording()
        isRecording = false
    }

    // MARK: - Vision Processing

    public func detectFaces(in image: CIImage, completion: @escaping ([VNFaceObservation]) -> Void) {
        faceDetectionCompletion = completion
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        do {
            try handler.perform([faceDetector])
        } catch {
            logger.error("Face detection failed: \(error)")
        }
    }

    public func recognizeText(in image: CIImage, completion: @escaping ([VNRecognizedTextObservation]) -> Void) {
        textRecognitionCompletion = completion
        textRecognizer.recognitionLevel = .accurate
        textRecognizer.usesLanguageCorrection = true
        textRecognizer.recognitionLanguages = ["hi-IN", "en-US"]

        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        do {
            try handler.perform([textRecognizer])
        } catch {
            logger.error("Text recognition failed: \(error)")
        }
    }

    public func detectBarcodes(in image: CIImage, completion: @escaping ([VNBarcodeObservation]) -> Void) {
        barcodeDetectionCompletion = completion
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        do {
            try handler.perform([barcodeDetector])
        } catch {
            logger.error("Barcode detection failed: \(error)")
        }
    }

    public func analyzeImage(_ image: CIImage) async -> ImageAnalysisResult {
        var result = ImageAnalysisResult()

        // Run all detections in parallel
        async let faces = detectFacesAsync(image)
        async let text = recognizeTextAsync(image)
        async let barcodes = detectBarcodesAsync(image)

        result.faces = await faces
        result.text = await text
        result.barcodes = await barcodes

        return result
    }

    private func detectFacesAsync(_ image: CIImage) async -> [VNFaceObservation] {
        await withCheckedContinuation { continuation in
            detectFaces(in: image) { faces in
                continuation.resume(returning: faces)
            }
        }
    }

    private func recognizeTextAsync(_ image: CIImage) async -> [VNRecognizedTextObservation] {
        await withCheckedContinuation { continuation in
            recognizeText(in: image) { text in
                continuation.resume(returning: text)
            }
        }
    }

    private func detectBarcodesAsync(_ image: CIImage) async -> [VNBarcodeObservation] {
        await withCheckedContinuation { continuation in
            detectBarcodes(in: image) { barcodes in
                continuation.resume(returning: barcodes)
            }
        }
    }

    // MARK: - Preview Layer

    public func makePreviewLayer() -> AVCaptureVideoPreviewLayer {
        if previewLayer == nil {
            previewLayer = AVCaptureVideoPreviewLayer(session: session)
            previewLayer?.videoGravity = .resizeAspectFill
        }
        return previewLayer!
    }

    // MARK: - Cleanup

    public func stopAll() {
        previewLayer?.removeFromSuperlayer()
        previewLayer = nil
        stopSession()
    }

    deinit {
        stopSession()
    }
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CameraManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            logger.error("Photo capture error: \(error)")
            Task { @MainActor in
                self.photoCompletion?(nil)
            }
            return
        }

        guard let data = photo.fileDataRepresentation() else {
            Task { @MainActor in
                self.photoCompletion?(nil)
            }
            return
        }

        Task { @MainActor in
            self.photoCompletion?(data)
        }
    }
}

// MARK: - AVCaptureFileOutputRecordingDelegate

extension CameraManager: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        let url = error == nil ? outputFileURL : nil
        Task { @MainActor in
            self.videoCompletion?(error == nil ? outputFileURL : nil)
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)

        // Face detection
        Task { @MainActor in
            await self.processFrame(pixelBuffer)
        }
    }

    @MainActor
    private func processFrame(_ pixelBuffer: CVPixelBuffer) async {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)

        // Run vision requests
        if enableFaceDetection {
            await detectFacesInFrame(pixelBuffer)
        }

        if enableTextRecognition {
            await recognizeTextInFrame(pixelBuffer)
        }

        if enableBarcodeDetection {
            await detectBarcodesInFrame(pixelBuffer)
        }
    }

    private func detectFacesInFrame(_ pixelBuffer: CVPixelBuffer) async {
        let request = VNDetectFaceRectanglesRequest()
        request.revision = VNDetectFaceRectanglesRequestRevision1

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

        do {
            try handler.perform([request])
            if let results = request.results {
                self.detectedFaces = results
                self.faceDetectionCompletion?(results)
            }
        } catch {
            logger.debug("Face detection error: \(error)")
        }
    }

    private func recognizeTextInFrame(_ pixelBuffer: CVPixelBuffer) async {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["hi-IN", "en-US"]

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

        do {
            try handler.perform([request])
            if let results = request.results {
                self.detectedText = results
                self.textRecognitionCompletion?(results)
            }
        } catch {
            logger.debug("Text recognition error: \(error)")
        }
    }

    private func detectBarcodesInFrame(_ pixelBuffer: CVPixelBuffer) async {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr, .ean13, .ean8, .upce, .code128, .code39, .pdf417, .aztec, .dataMatrix]

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

        do {
            try handler.perform([request])
            if let results = request.results {
                self.detectedBarcodes = results
                self.barcodeDetectionCompletion?(results)
            }
        } catch {
            logger.debug("Barcode detection error: \(error)")
        }
    }
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CameraManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        Task { @MainActor in
            if let error = error {
                self.logger.error("Photo capture error: \(error)")
                self.photoCompletion?(nil)
            } else if let data = photo.fileDataRepresentation() {
                self.photoCompletion?(data)
            } else {
                self.photoCompletion?(nil)
            }
        }
    }
}

// MARK: - Errors

public enum CameraError: LocalizedError, Sendable {
    case permissionDenied
    case deviceNotFound
    case inputFailed
    case sessionFailed
    case captureFailed
    case recordingFailed
    case photoCaptureFailed
    case visionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied: return "Camera permission denied"
        case .deviceNotFound: return "Camera device not found"
        case .inputFailed: return "Failed to create camera input"
        case .sessionFailed: return "Camera session failed"
        case .captureFailed: return "Photo capture failed"
        case .recordingFailed: return "Video recording failed"
        case .photoCaptureFailed: return "Photo capture failed"
        case .visionFailed(let msg): return "Vision processing failed: \(msg)"
        }
    }
}

// MARK: - Image Analysis Result

public struct ImageAnalysisResult: Sendable {
    public var faces: [VNFaceObservation] = []
    public var text: [VNRecognizedTextObservation] = []
    public var barcodes: [VNBarcodeObservation] = []
    public var objects: [VNRecognizedObjectObservation] = []
    public var timestamp: Date = Date()

    public var hasResults: Bool {
        !faces.isEmpty || !text.isEmpty || !barcodes.isEmpty || !objects.isEmpty
    }

    public var primaryText: String {
        text.first?.topCandidates(1).first?.string ?? ""
    }

    public var faceCount: Int {
        faces.count
    }
}