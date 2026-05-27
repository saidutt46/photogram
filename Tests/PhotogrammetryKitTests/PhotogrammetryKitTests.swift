import Foundation
import Testing
@testable import PhotogrammetryKit

@Suite("Capture mode")
struct CaptureModeTests {
    @Test("object mode masks and keeps the bounding box")
    func objectDefaults() {
        #expect(CaptureMode.object.objectMasking == true)
        #expect(CaptureMode.object.ignoreBoundingBox == false)
    }

    @Test("area mode disables masking and ignores the bounding box")
    func areaDefaults() {
        #expect(CaptureMode.area.objectMasking == false)
        #expect(CaptureMode.area.ignoreBoundingBox == true)
    }
}

@Suite("ReconstructionConfig resolution")
struct ConfigTests {
    @Test("effective values follow the mode when not overridden")
    func followsMode() {
        let object = ReconstructionConfig(mode: .object)
        #expect(object.effectiveObjectMasking == true)
        #expect(object.effectiveIgnoreBoundingBox == false)

        let area = ReconstructionConfig(mode: .area)
        #expect(area.effectiveObjectMasking == false)
        #expect(area.effectiveIgnoreBoundingBox == true)
    }

    @Test("explicit overrides win over the mode")
    func overridesWin() {
        let config = ReconstructionConfig(
            mode: .area, objectMasking: true, ignoreBoundingBox: false)
        #expect(config.effectiveObjectMasking == true)
        #expect(config.effectiveIgnoreBoundingBox == false)
    }

    @Test("defaults match a sensible object capture")
    func defaults() {
        let config = ReconstructionConfig()
        #expect(config.mode == .object)
        #expect(config.detail == .medium)
        #expect(config.ordering == .unordered)
    }
}

@Suite("Image inventory")
struct InventoryTests {
    /// Build a temp folder with the given filenames, return its URL.
    private func makeFolder(_ names: [String]) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pgtest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for name in names {
            FileManager.default.createFile(
                atPath: dir.appendingPathComponent(name).path, contents: Data("x".utf8))
        }
        return dir
    }

    @Test("counts supported images by extension and ignores others")
    func counts() throws {
        let dir = try makeFolder([
            "a.heic", "b.HEIC", "c.jpg", "d.png", "notes.txt", "thumb.gif",
        ])
        defer { try? FileManager.default.removeItem(at: dir) }

        let inv = PhotogrammetryEngine.inventory(in: dir)
        #expect(inv.total == 4)
        #expect(inv.countsByExtension["heic"] == 2)  // case-insensitive
        #expect(inv.countsByExtension["jpg"] == 1)
        #expect(inv.countsByExtension["png"] == 1)
        #expect(inv.unsupportedCount == 2)            // txt + gif
    }

    @Test("empty folder yields zero usable images")
    func empty() throws {
        let dir = try makeFolder([])
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(PhotogrammetryEngine.inventory(in: dir).total == 0)
        #expect(PhotogrammetryEngine.imageCount(in: dir) == 0)
    }

    @Test("HEIC is a supported extension")
    func supported() {
        #expect(PhotogrammetryEngine.supportedImageExtensions.contains("heic"))
        #expect(!PhotogrammetryEngine.supportedImageExtensions.contains("gif"))
    }
}

@Suite("Region of interest")
struct ROITests {
    @Test("stores min and max corners")
    func corners() {
        let roi = RegionOfInterest(min: SIMD3(-1, -2, -3), max: SIMD3(1, 2, 3))
        #expect(roi.min == SIMD3<Float>(-1, -2, -3))
        #expect(roi.max == SIMD3<Float>(1, 2, 3))
    }
}
