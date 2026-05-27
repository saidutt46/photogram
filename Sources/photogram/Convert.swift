import ArgumentParser
import Foundation
import PhotogrammetryKit

struct Convert: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "convert",
        abstract: "Reconstruct a 3D model from a folder of images.",
        discussion: """
            Examples:
              # Single object, high quality
              photogram convert ./shoe shoe.usdz --mode object --detail full --ordering sequential

              # Room / scene
              photogram convert ./room room.usdz --mode area --detail medium

              # Custom detail: cap polys + bake 8K JPEG maps
              photogram convert ./shoe shoe.usdz --detail custom \\
                --max-polygons 75000 --texture-size eightK \\
                --texture-maps diffuse normal roughness --texture-format jpeg

              # Machine-readable progress (for scripts / a UI)
              photogram convert ./shoe shoe.usdz --json
            """)

    // MARK: Positional

    @Argument(help: "Folder of input images (non-recursive).",
              completion: .directory)
    var input: String

    @Argument(help: "Output model file. Extension picks format: .usdz (default) or .obj.",
              completion: .file(extensions: ["usdz", "obj"]))
    var output: String?

    // MARK: Core quality knobs

    @Option(help: "Capture type: object (single item — masked + cropped to it) | area (scene/room — no mask, full extent).")
    var mode: CaptureMode = .object

    @Option(help: "Level of detail: preview | reduced | medium | full | raw | custom.")
    var detail: Detail = .medium

    @Option(help: "Image ordering hint: unordered | sequential (faster for video frames).")
    var ordering: SampleOrdering = .unordered

    @Option(help: "Feature search: normal | high (high helps on smooth/low-texture objects).")
    var sensitivity: FeatureSensitivity = .normal

    @Option(help: "Mesh topology: triangle | quad.")
    var meshPrimitive: MeshPrimitive = .triangle

    @Flag(inversion: .prefixedNo,
          help: "Override object masking for the chosen --mode (default follows mode).")
    var objectMasking: Bool?

    @Flag(inversion: .prefixedNo,
          help: "Override bounding-box handling for the chosen --mode (default follows mode).")
    var ignoreBoundingBox: Bool?

    @Option(help: "Checkpoint directory to enable resume after interruption.",
            completion: .directory)
    var checkpointDir: String?

    // MARK: Custom-detail knobs (used when --detail custom)

    @Option(help: "[custom] Max polygon count. Omit for engine default.")
    var maxPolygons: UInt?

    @Option(help: "[custom] Max texture size: oneK | twoK | fourK | eightK | sixteenK.")
    var textureSize: TextureDimension = .fourK

    @Option(parsing: .upToNextOption,
            help: "[custom] Texture maps to bake: diffuse normal roughness displacement ambientOcclusion.")
    var textureMaps: [TextureMap] = [.diffuse, .normal, .roughness, .ambientOcclusion]

    @Option(help: "[custom] Texture format: png | jpeg.")
    var textureFormat: TextureFormatArg = .png

    @Option(help: "[custom] JPEG quality 0.0–1.0 (only with --texture-format jpeg).")
    var jpegQuality: Float = 0.8

    // MARK: Region of interest

    @Option(parsing: .upToNextOption,
            help: "Crop box as 6 meters: minX minY minZ maxX maxY maxZ.")
    var roi: [Float] = []

    // MARK: Behavior

    @Flag(name: .shortAndLong, help: "Overwrite the output file if it already exists.")
    var force = false

    @Flag(help: "Validate inputs and print the resolved configuration without running.")
    var dryRun = false

    @Flag(help: "Emit machine-readable JSON progress on stdout (for scripts / a UI).")
    var json = false

    @Flag(name: .shortAndLong, help: "Suppress progress; print only the final path and errors.")
    var quiet = false

    // MARK: Run

    func validate() throws {
        if json && quiet {
            throw ValidationError("Choose one of --json or --quiet, not both.")
        }
        if !roi.isEmpty && roi.count != 6 {
            throw ValidationError("--roi needs exactly 6 numbers: minX minY minZ maxX maxY maxZ.")
        }
        if !(0...1).contains(jpegQuality) {
            throw ValidationError("--jpeg-quality must be between 0.0 and 1.0.")
        }
    }

    func run() async throws {
        guard PhotogrammetryEngine.isSupported else {
            throw ValidationError(
                "This Mac does not support Object Capture. Run `photogram doctor` for details.")
        }

        let inputURL = URL(fileURLWithPath: input, isDirectory: true)
        let outputURL = resolvedOutputURL(input: inputURL)

        try validateInput(inputURL)
        try validateOutput(outputURL)

        let config = buildConfig()
        let style: OutputStyle = json ? .json : (quiet ? .quiet : .tty)
        let inventory = PhotogrammetryEngine.inventory(in: inputURL)

        if dryRun {
            printDryRun(input: inputURL, output: outputURL, images: inventory.total, style: style)
            return
        }

        var reporter = Reporter(style: style)
        reporter.start(images: inventory.total, mode: mode.rawValue,
                       detail: detail.rawValue, output: outputURL)

        let engine = PhotogrammetryEngine()
        let start = Date()
        do {
            for try await event in engine.reconstruct(
                inputFolder: inputURL, outputFile: outputURL, config: config) {
                reporter.handle(event)
            }
            reporter.finished(output: outputURL, seconds: Int(Date().timeIntervalSince(start)))
        } catch {
            reporter.failed(error.localizedDescription)
            throw ExitCode.failure
        }
    }

    // MARK: Helpers

    private func resolvedOutputURL(input: URL) -> URL {
        if let output {
            return URL(fileURLWithPath: output)
        }
        let base = input.lastPathComponent.isEmpty ? "model" : input.lastPathComponent
        return URL(fileURLWithPath: base + ".usdz")
    }

    private func validateInput(_ inputURL: URL) throws {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: inputURL.path, isDirectory: &isDir) else {
            throw ValidationError("Input folder does not exist: \(inputURL.path)")
        }
        guard isDir.boolValue else {
            throw ValidationError("Input must be a folder, not a file: \(inputURL.path)")
        }
        guard PhotogrammetryEngine.inventory(in: inputURL).total > 0 else {
            throw ValidationError("No supported images found in \(inputURL.path). "
                + "Supported: \(PhotogrammetryEngine.supportedImageExtensions.sorted().joined(separator: ", ")).")
        }
    }

    private func validateOutput(_ outputURL: URL) throws {
        let ext = outputURL.pathExtension.lowercased()
        guard ext == "usdz" || ext == "obj" else {
            throw ValidationError("Output extension must be .usdz or .obj (got '.\(ext)').")
        }
        if FileManager.default.fileExists(atPath: outputURL.path) && !force {
            throw ValidationError("Output already exists: \(outputURL.path). Use --force to overwrite.")
        }
    }

    private func buildConfig() -> ReconstructionConfig {
        let format: TextureFormat = textureFormat == .jpeg ? .jpeg(quality: jpegQuality) : .png
        let custom = CustomDetail(
            maximumPolygonCount: maxPolygons,
            maximumTextureDimension: textureSize,
            textureMaps: Set(textureMaps),
            textureFormat: format)

        var region: RegionOfInterest?
        if roi.count == 6 {
            region = RegionOfInterest(
                min: SIMD3(roi[0], roi[1], roi[2]),
                max: SIMD3(roi[3], roi[4], roi[5]))
        }

        return ReconstructionConfig(
            mode: mode,
            detail: detail,
            ordering: ordering,
            sensitivity: sensitivity,
            meshPrimitive: meshPrimitive,
            objectMasking: objectMasking,
            ignoreBoundingBox: ignoreBoundingBox,
            checkpointDirectory: checkpointDir.map { URL(fileURLWithPath: $0, isDirectory: true) },
            customDetail: custom,
            regionOfInterest: region)
    }

    private func printDryRun(input: URL, output: URL, images: Int, style: OutputStyle) {
        let config = buildConfig()
        if style == .json {
            let obj: [String: Any] = [
                "event": "dryRun",
                "input": input.path,
                "output": output.path,
                "images": images,
                "mode": mode.rawValue,
                "detail": detail.rawValue,
                "ordering": ordering.rawValue,
                "sensitivity": sensitivity.rawValue,
                "meshPrimitive": meshPrimitive.rawValue,
                "objectMasking": config.effectiveObjectMasking,
                "ignoreBoundingBox": config.effectiveIgnoreBoundingBox,
            ]
            if let data = try? JSONSerialization.data(withJSONObject: obj),
               let line = String(data: data, encoding: .utf8) { print(line) }
            return
        }
        let lines = """
            Dry run — nothing written.
              input:            \(input.path)  (\(images) image(s))
              output:           \(output.path)
              mode:             \(mode.rawValue)
              detail:           \(detail.rawValue)
              ordering:         \(ordering.rawValue)
              sensitivity:      \(sensitivity.rawValue)
              meshPrimitive:    \(meshPrimitive.rawValue)
              objectMasking:    \(config.effectiveObjectMasking)
              ignoreBoundingBox: \(config.effectiveIgnoreBoundingBox)
            """
        print(lines)
    }
}
