import ArgumentParser
import PhotogrammetryKit

// Let the kit's enums be parsed directly as CLI argument values.
extension CaptureMode: ExpressibleByArgument {}
extension Detail: ExpressibleByArgument {}
extension SampleOrdering: ExpressibleByArgument {}
extension FeatureSensitivity: ExpressibleByArgument {}
extension MeshPrimitive: ExpressibleByArgument {}
extension TextureDimension: ExpressibleByArgument {}
extension TextureMap: ExpressibleByArgument {}

/// CLI-only enum so `--texture-format` parses without a quality payload.
enum TextureFormatArg: String, ExpressibleByArgument {
    case png, jpeg
}

/// How the convert command renders progress.
enum OutputStyle: String, ExpressibleByArgument {
    /// Live single-line progress on stderr (default for a terminal).
    case tty
    /// One JSON object per line on stdout, for scripts and the future UI.
    case json
    /// Only errors and the final output path.
    case quiet
}
