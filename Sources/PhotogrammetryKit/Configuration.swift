import Foundation
import RealityKit
import simd

// MARK: - Detail

/// Level of detail for the reconstructed model.
/// Maps to `PhotogrammetrySession.Request.Detail`.
///
/// Use ``custom`` together with ``ReconstructionConfig/customDetail`` to drive
/// polygon count, texture resolution, and which texture maps are baked.
public enum Detail: String, CaseIterable, Sendable {
    case preview, reduced, medium, full, raw, custom

    var requestDetail: PhotogrammetrySession.Request.Detail {
        switch self {
        case .preview: return .preview
        case .reduced: return .reduced
        case .medium: return .medium
        case .full: return .full
        case .raw: return .raw
        case .custom: return .custom
        }
    }
}

// MARK: - Sample ordering

/// Hint about the spatial ordering of the input images. `.sequential` is a big
/// speedup when frames were captured in a smooth path (e.g. video frames).
public enum SampleOrdering: String, CaseIterable, Sendable {
    case unordered, sequential

    var configValue: PhotogrammetrySession.Configuration.SampleOrdering {
        switch self {
        case .unordered: return .unordered
        case .sequential: return .sequential
        }
    }
}

// MARK: - Feature sensitivity

/// How aggressively the engine searches for surface features. `.high` helps on
/// low-texture / smooth objects at the cost of time.
public enum FeatureSensitivity: String, CaseIterable, Sendable {
    case normal, high

    var configValue: PhotogrammetrySession.Configuration.FeatureSensitivity {
        switch self {
        case .normal: return .normal
        case .high: return .high
        }
    }
}

// MARK: - Capture mode

/// High-level reconstruction intent. `PhotogrammetrySession` has no literal
/// mode switch — this resolves to a combination of object-masking and
/// bounding-box behavior that matches how iOS Object Capture treats each case.
public enum CaptureMode: String, CaseIterable, Sendable {
    /// A single object on a surface: segment it from the background and crop to
    /// its bounding box.
    case object
    /// A whole scene / room: no segmentation, reconstruct everything in view.
    case area

    /// Default `isObjectMaskingEnabled` for this mode.
    public var objectMasking: Bool { self == .object }
    /// Default `ignoreBoundingBox` for this mode.
    public var ignoreBoundingBox: Bool { self == .area }
}

// MARK: - Mesh primitive

/// Topology of the generated mesh (macOS 15+).
public enum MeshPrimitive: String, CaseIterable, Sendable {
    case triangle, quad

    var configValue: PhotogrammetrySession.Configuration.MeshPrimitive {
        switch self {
        case .triangle: return .triangle
        case .quad: return .quad
        }
    }
}

// MARK: - Custom detail

/// Maximum baked texture resolution. Maps to
/// `CustomDetailSpecification.TextureDimension`.
public enum TextureDimension: String, CaseIterable, Sendable {
    case oneK, twoK, fourK, eightK, sixteenK

    var configValue: PhotogrammetrySession.Configuration.CustomDetailSpecification.TextureDimension {
        switch self {
        case .oneK: return .oneK
        case .twoK: return .twoK
        case .fourK: return .fourK
        case .eightK: return .eightK
        case .sixteenK: return .sixteenK
        }
    }
}

/// Which PBR texture maps to bake. Combine in a set.
public enum TextureMap: String, CaseIterable, Sendable {
    case diffuse, normal, roughness, displacement, ambientOcclusion

    var optionValue: PhotogrammetrySession.Configuration.CustomDetailSpecification.TextureMapOutputs {
        switch self {
        case .diffuse: return .diffuseColor
        case .normal: return .normal
        case .roughness: return .roughness
        case .displacement: return .displacement
        case .ambientOcclusion: return .ambientOcclusion
        }
    }
}

/// Output image format for baked texture maps.
public enum TextureFormat: Sendable, Equatable {
    case png
    case jpeg(quality: Float)

    var configValue: PhotogrammetrySession.Configuration.CustomDetailSpecification.TextureFormat {
        switch self {
        case .png: return .png
        case .jpeg(let q): return .jpeg(compressionQuality: q)
        }
    }
}

/// Fine-grained controls applied only when ``Detail/custom`` is selected.
/// Mirrors `PhotogrammetrySession.Configuration.CustomDetailSpecification`.
public struct CustomDetail: Sendable, Equatable {
    /// Hard cap on output polygons. `nil` lets the engine decide.
    public var maximumPolygonCount: UInt?
    public var maximumTextureDimension: TextureDimension
    /// Which PBR maps to bake. Empty falls back to the SDK default.
    public var textureMaps: Set<TextureMap>
    public var textureFormat: TextureFormat

    public init(
        maximumPolygonCount: UInt? = nil,
        maximumTextureDimension: TextureDimension = .fourK,
        textureMaps: Set<TextureMap> = [.diffuse, .normal, .roughness, .ambientOcclusion],
        textureFormat: TextureFormat = .png
    ) {
        self.maximumPolygonCount = maximumPolygonCount
        self.maximumTextureDimension = maximumTextureDimension
        self.textureMaps = textureMaps
        self.textureFormat = textureFormat
    }

    func specification() -> PhotogrammetrySession.Configuration.CustomDetailSpecification {
        var spec = PhotogrammetrySession.Configuration.CustomDetailSpecification()
        if let count = maximumPolygonCount {
            spec.maximumPolygonCount = count
        }
        spec.maximumTextureDimension = maximumTextureDimension.configValue
        if !textureMaps.isEmpty {
            spec.outputTextureMaps = textureMaps.reduce(into: []) { $0.insert($1.optionValue) }
        }
        spec.textureFormat = textureFormat.configValue
        return spec
    }
}

// MARK: - Region of interest

/// An axis-aligned crop box, in meters, relative to the reconstructed scene's
/// origin. Geometry outside the box is discarded. Maps to
/// `PhotogrammetrySession.Request.Geometry` via `BoundingBox`.
public struct RegionOfInterest: Sendable, Equatable {
    public var min: SIMD3<Float>
    public var max: SIMD3<Float>

    public init(min: SIMD3<Float>, max: SIMD3<Float>) {
        self.min = min
        self.max = max
    }

    func geometry() -> PhotogrammetrySession.Request.Geometry {
        PhotogrammetrySession.Request.Geometry(bounds: BoundingBox(min: min, max: max))
    }
}

// MARK: - Reconstruction config

/// Every session-level knob `PhotogrammetrySession` exposes, with defaults that
/// match Apple's. Shared verbatim by the CLI and the future SwiftUI app.
public struct ReconstructionConfig: Sendable {
    /// High-level intent (object vs scene). Drives masking + bounding box
    /// unless overridden below.
    public var mode: CaptureMode
    public var detail: Detail
    public var ordering: SampleOrdering
    public var sensitivity: FeatureSensitivity
    public var meshPrimitive: MeshPrimitive
    /// Override object masking. `nil` derives it from ``mode``.
    public var objectMasking: Bool?
    /// Override bounding-box behavior. `nil` derives it from ``mode``.
    public var ignoreBoundingBox: Bool?
    /// Directory for intermediate checkpoints, enabling resume after a crash.
    public var checkpointDirectory: URL?
    /// Applied only when `detail == .custom`.
    public var customDetail: CustomDetail
    /// Optional crop box applied to the model request.
    public var regionOfInterest: RegionOfInterest?

    public init(
        mode: CaptureMode = .object,
        detail: Detail = .medium,
        ordering: SampleOrdering = .unordered,
        sensitivity: FeatureSensitivity = .normal,
        meshPrimitive: MeshPrimitive = .triangle,
        objectMasking: Bool? = nil,
        ignoreBoundingBox: Bool? = nil,
        checkpointDirectory: URL? = nil,
        customDetail: CustomDetail = CustomDetail(),
        regionOfInterest: RegionOfInterest? = nil
    ) {
        self.mode = mode
        self.detail = detail
        self.ordering = ordering
        self.sensitivity = sensitivity
        self.meshPrimitive = meshPrimitive
        self.objectMasking = objectMasking
        self.ignoreBoundingBox = ignoreBoundingBox
        self.checkpointDirectory = checkpointDirectory
        self.customDetail = customDetail
        self.regionOfInterest = regionOfInterest
    }

    /// Effective object-masking value after applying the mode default.
    public var effectiveObjectMasking: Bool { objectMasking ?? mode.objectMasking }
    /// Effective bounding-box value after applying the mode default.
    public var effectiveIgnoreBoundingBox: Bool { ignoreBoundingBox ?? mode.ignoreBoundingBox }

    /// Build the underlying SDK configuration.
    func sessionConfiguration() -> PhotogrammetrySession.Configuration {
        var config: PhotogrammetrySession.Configuration
        if let checkpoint = checkpointDirectory {
            config = PhotogrammetrySession.Configuration(checkpointDirectory: checkpoint)
        } else {
            config = PhotogrammetrySession.Configuration()
        }
        config.sampleOrdering = ordering.configValue
        config.featureSensitivity = sensitivity.configValue
        config.meshPrimitive = meshPrimitive.configValue
        config.isObjectMaskingEnabled = effectiveObjectMasking
        config.ignoreBoundingBox = effectiveIgnoreBoundingBox
        if detail == .custom {
            config.customDetailSpecification = customDetail.specification()
        }
        return config
    }
}
