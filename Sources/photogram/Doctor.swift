import ArgumentParser
import Foundation
import PhotogrammetryKit

struct Doctor: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "doctor",
        abstract: "Check whether this Mac can run Object Capture, and show limits.")

    @Flag(help: "Emit JSON instead of text.")
    var json = false

    func run() throws {
        let supported = PhotogrammetryEngine.isSupported
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let maxImages = PhotogrammetryEngine.maxInputImages
        let maxDim = PhotogrammetryEngine.maxInputImageDimension

        if json {
            let obj: [String: Any] = [
                "supported": supported,
                "os": os,
                "maxInputImages": maxImages as Any,
                "maxInputImageDimension": maxDim as Any,
            ]
            if let data = try? JSONSerialization.data(withJSONObject: obj),
               let line = String(data: data, encoding: .utf8) { print(line) }
            if !supported { throw ExitCode.failure }
            return
        }

        print("🩺 photogram doctor")
        print("   OS:                 \(os)")
        print("   Object Capture:     \(supported ? "✅ supported" : "❌ not supported")")
        if let maxImages { print("   max input images:   \(maxImages)") }
        if let maxDim { print("   max image dimension: \(maxDim) px") }
        if !supported {
            print("\n   This requires an Apple-silicon Mac (with adequate RAM/GPU) on macOS 15+.")
            throw ExitCode.failure
        }
    }
}
