import Foundation
import PhotogrammetryKit

/// Renders reconstruction progress in one of three styles. Human styles write
/// to stderr so a JSON/quiet stdout stays clean and pipe-friendly.
struct Reporter {
    let style: OutputStyle
    private var lastStage: ProcessingStage?

    init(style: OutputStyle) {
        self.style = style
    }

    // MARK: Lifecycle

    mutating func start(images: Int, mode: String, detail: String, output: URL) {
        switch style {
        case .tty:
            errln("📸 \(images) image(s) → \(output.lastPathComponent)  [mode: \(mode), detail: \(detail)]")
        case .quiet:
            break
        case .json:
            emit(["event": "start",
                  "images": images,
                  "mode": mode,
                  "detail": detail,
                  "output": output.path])
        }
    }

    mutating func handle(_ event: ReconstructionEvent) {
        switch event {
        case .stage(let stage):
            lastStage = stage
            switch style {
            case .tty: status(stage: stage, fraction: nil, eta: nil)
            case .json: emit(["event": "stage", "stage": stage.rawValue])
            case .quiet: break
            }
        case .progress(let fraction):
            switch style {
            case .tty: status(stage: lastStage, fraction: fraction, eta: nil)
            case .json: emit(["event": "progress",
                              "fraction": fraction,
                              "stage": lastStage?.rawValue as Any])
            case .quiet: break
            }
        case .estimatedTimeRemaining(let eta):
            switch style {
            case .tty: status(stage: lastStage, fraction: nil, eta: eta)
            case .json: emit(["event": "eta", "secondsRemaining": Int(eta)])
            case .quiet: break
            }
        case .inputComplete:
            note("✓ input ingested", jsonEvent: "inputComplete")
        case .invalidSample(let id, let reason):
            note("⚠️  sample \(id) skipped: \(reason)", jsonEvent: "invalidSample",
                 extra: ["id": id, "reason": reason])
        case .skippedSample(let id):
            note("• sample \(id) skipped (duplicate)", jsonEvent: "skippedSample",
                 extra: ["id": id])
        case .automaticDownsampling:
            note("ℹ️  auto-downsampling inputs to fit memory", jsonEvent: "automaticDownsampling")
        case .finished:
            break  // convert prints the final result with timing
        }
    }

    func finished(output: URL, seconds: Int) {
        switch style {
        case .tty:
            errln("\r\u{1B}[K✅ wrote \(output.path)  (\(seconds)s)")
        case .quiet:
            print(output.path)
        case .json:
            emit(["event": "finished", "output": output.path, "seconds": seconds])
        }
    }

    func failed(_ message: String) {
        switch style {
        case .tty, .quiet:
            FileHandle.standardError.write(Data("\n❌ \(message)\n".utf8))
        case .json:
            emit(["event": "error", "message": message])
        }
    }

    // MARK: Rendering helpers

    private mutating func note(_ message: String, jsonEvent: String,
                               extra: [String: Any] = [:]) {
        switch style {
        case .tty: errln("\r\u{1B}[K\(message)")
        case .quiet: break
        case .json: emit(["event": jsonEvent].merging(extra) { a, _ in a })
        }
    }

    /// Single-line, carriage-return progress on stderr.
    private func status(stage: ProcessingStage?, fraction: Double?, eta: TimeInterval?) {
        var parts: [String] = []
        if let stage { parts.append(stage.rawValue) }
        if let fraction { parts.append(String(format: "%3.0f%%", fraction * 100)) }
        if let eta { parts.append("~\(Int(eta))s left") }
        FileHandle.standardError.write(Data("\r\u{1B}[K   \(parts.joined(separator: "  "))".utf8))
    }

    private func errln(_ s: String) {
        FileHandle.standardError.write(Data((s + "\n").utf8))
    }

    private func emit(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let line = String(data: data, encoding: .utf8) else { return }
        print(line)
        fflush(stdout)
    }
}
