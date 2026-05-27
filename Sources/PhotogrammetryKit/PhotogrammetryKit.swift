import Foundation
import RealityKit

/// The phase the engine is currently working through. Mirrors
/// `PhotogrammetrySession.Output.ProcessingStage`.
public enum ProcessingStage: String, Sendable {
    case preProcessing
    case imageAlignment
    case pointCloudGeneration
    case meshGeneration
    case textureMapping
    case optimization

    init?(_ stage: PhotogrammetrySession.Output.ProcessingStage) {
        switch stage {
        case .preProcessing: self = .preProcessing
        case .imageAlignment: self = .imageAlignment
        case .pointCloudGeneration: self = .pointCloudGeneration
        case .meshGeneration: self = .meshGeneration
        case .textureMapping: self = .textureMapping
        case .optimization: self = .optimization
        @unknown default: return nil
        }
    }
}

/// Progress and lifecycle events streamed during a reconstruction.
public enum ReconstructionEvent: Sendable {
    /// Fraction of processing complete, 0.0...1.0.
    case progress(Double)
    /// The engine moved into a new processing stage.
    case stage(ProcessingStage)
    /// Estimated seconds remaining, when the engine can provide it.
    case estimatedTimeRemaining(TimeInterval)
    /// All input images have been ingested.
    case inputComplete
    /// A sample image was unusable and skipped, with a human-readable reason.
    case invalidSample(id: Int, reason: String)
    /// A sample was skipped (typically a near-duplicate).
    case skippedSample(id: Int)
    /// The engine downsampled inputs to fit available memory.
    case automaticDownsampling
    /// The model file was written successfully to this URL.
    case finished(outputURL: URL)
}

/// Errors surfaced by ``PhotogrammetryEngine``.
public enum PhotogrammetryError: Error, LocalizedError {
    case unsupportedHardware
    case noImagesFound(URL)
    case inputNotADirectory(URL)
    case requestFailed(underlying: Error)
    case processingCancelled

    public var errorDescription: String? {
        switch self {
        case .unsupportedHardware:
            return "This Mac does not support Object Capture / PhotogrammetrySession."
        case .noImagesFound(let url):
            return "No images found in \(url.path)."
        case .inputNotADirectory(let url):
            return "Input path is not a directory: \(url.path)."
        case .requestFailed(let underlying):
            return "Reconstruction failed: \(underlying.localizedDescription)"
        case .processingCancelled:
            return "Reconstruction was cancelled."
        }
    }
}

/// Wraps Apple's `PhotogrammetrySession` behind a simple async/streaming API
/// that both the CLI and a future SwiftUI app can reuse unchanged.
public struct PhotogrammetryEngine: Sendable {

    public init() {}

    /// True if the current hardware can run Object Capture.
    public static var isSupported: Bool {
        PhotogrammetrySession.isSupported
    }

    /// Image extensions PhotogrammetrySession accepts as input.
    public static let supportedImageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "dng",
    ]

    /// A breakdown of the usable input images in a folder.
    public struct ImageInventory: Sendable {
        /// Count of usable images keyed by lowercased extension.
        public let countsByExtension: [String: Int]
        /// Count of files whose extension is not a supported image type.
        public let unsupportedCount: Int

        public var total: Int { countsByExtension.values.reduce(0, +) }
    }

    /// Inventory the usable input images in `folder` (non-recursive — matching
    /// how `PhotogrammetrySession` reads a folder).
    public static func inventory(in folder: URL) -> ImageInventory {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
        var counts: [String: Int] = [:]
        var unsupported = 0
        for url in contents {
            let ext = url.pathExtension.lowercased()
            if supportedImageExtensions.contains(ext) {
                counts[ext, default: 0] += 1
            } else if (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                unsupported += 1
            }
        }
        return ImageInventory(countsByExtension: counts, unsupportedCount: unsupported)
    }

    /// Number of usable input images in `folder` (non-recursive).
    public static func imageCount(in folder: URL) -> Int {
        inventory(in: folder).total
    }

    /// Engine input limits on this OS, when available (macOS 14+).
    public static var maxInputImages: Int? {
        if #available(macOS 14.0, *) { PhotogrammetrySession.limits.maximumNumberOfInputImages }
        else { nil }
    }

    /// Maximum input image dimension on this OS, when available (macOS 14+).
    public static var maxInputImageDimension: Int? {
        if #available(macOS 14.0, *) { PhotogrammetrySession.limits.maximumInputImageDimension }
        else { nil }
    }

    /// Run a reconstruction, streaming progress as it goes.
    ///
    /// - Parameters:
    ///   - inputFolder: Directory of input images (non-recursive).
    ///   - outputFile: Destination `.usdz` (or `.obj`) file.
    ///   - config: All session/request knobs. Defaults match Apple's.
    /// - Returns: A stream that finishes after `.finished`, or throws a
    ///   ``PhotogrammetryError``.
    public func reconstruct(
        inputFolder: URL,
        outputFile: URL,
        config: ReconstructionConfig = ReconstructionConfig()
    ) -> AsyncThrowingStream<ReconstructionEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.run(
                        inputFolder: inputFolder,
                        outputFile: outputFile,
                        config: config,
                        continuation: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(
        inputFolder: URL,
        outputFile: URL,
        config: ReconstructionConfig,
        continuation: AsyncThrowingStream<ReconstructionEvent, Error>.Continuation
    ) async throws {
        guard Self.isSupported else { throw PhotogrammetryError.unsupportedHardware }

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: inputFolder.path, isDirectory: &isDir) else {
            throw PhotogrammetryError.noImagesFound(inputFolder)
        }
        guard isDir.boolValue else {
            throw PhotogrammetryError.inputNotADirectory(inputFolder)
        }
        guard Self.imageCount(in: inputFolder) > 0 else {
            throw PhotogrammetryError.noImagesFound(inputFolder)
        }

        // Ensure the output's parent directory exists.
        try FileManager.default.createDirectory(
            at: outputFile.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        if let checkpoint = config.checkpointDirectory {
            try FileManager.default.createDirectory(
                at: checkpoint, withIntermediateDirectories: true)
        }

        let session: PhotogrammetrySession
        do {
            session = try PhotogrammetrySession(
                input: inputFolder, configuration: config.sessionConfiguration())
        } catch {
            throw PhotogrammetryError.requestFailed(underlying: error)
        }

        let request = PhotogrammetrySession.Request.modelFile(
            url: outputFile,
            detail: config.detail.requestDetail,
            geometry: config.regionOfInterest?.geometry())

        do {
            try session.process(requests: [request])
        } catch {
            throw PhotogrammetryError.requestFailed(underlying: error)
        }

        for try await output in session.outputs {
            try Task.checkCancellation()
            switch output {
            case .requestProgress(_, let fraction):
                continuation.yield(.progress(fraction))

            case .requestProgressInfo(_, let info):
                if let stage = info.processingStage.flatMap(ProcessingStage.init) {
                    continuation.yield(.stage(stage))
                }
                if let remaining = info.estimatedRemainingTime {
                    continuation.yield(.estimatedTimeRemaining(remaining))
                }

            case .inputComplete:
                continuation.yield(.inputComplete)

            case .invalidSample(let id, let reason):
                continuation.yield(.invalidSample(id: id, reason: reason))

            case .skippedSample(let id):
                continuation.yield(.skippedSample(id: id))

            case .automaticDownsampling:
                continuation.yield(.automaticDownsampling)

            case .requestComplete:
                continuation.yield(.finished(outputURL: outputFile))

            case .requestError(_, let error):
                throw PhotogrammetryError.requestFailed(underlying: error)

            case .processingCancelled:
                throw PhotogrammetryError.processingCancelled

            case .processingComplete:
                // All requests done; the stream ends here.
                return

            case .stitchingIncomplete:
                break

            @unknown default:
                break
            }
        }
    }
}
