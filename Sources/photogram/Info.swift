import ArgumentParser
import Foundation
import PhotogrammetryKit

struct Info: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "info",
        abstract: "Inspect an input folder: image count, formats, and usability.")

    @Argument(help: "Folder of input images.", completion: .directory)
    var input: String

    @Flag(help: "Emit JSON instead of text.")
    var json = false

    func run() throws {
        let url = URL(fileURLWithPath: input, isDirectory: true)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
              isDir.boolValue else {
            throw ValidationError("Not a folder: \(url.path)")
        }

        let inv = PhotogrammetryEngine.inventory(in: url)
        let byExt = inv.countsByExtension.sorted { $0.key < $1.key }

        if json {
            let obj: [String: Any] = [
                "folder": url.path,
                "totalImages": inv.total,
                "byExtension": inv.countsByExtension,
                "unsupportedFiles": inv.unsupportedCount,
                "usable": inv.total > 0,
            ]
            if let data = try? JSONSerialization.data(withJSONObject: obj),
               let line = String(data: data, encoding: .utf8) { print(line) }
            return
        }

        print("📂 \(url.path)")
        print("   images:     \(inv.total)")
        for (ext, n) in byExt {
            print("     .\(ext): \(n)")
        }
        if inv.unsupportedCount > 0 {
            print("   ignored:    \(inv.unsupportedCount) non-image file(s)")
        }
        if let limit = PhotogrammetryEngine.maxInputImages {
            print("   max images: \(limit) (this OS)")
        }
        if inv.total == 0 {
            print("   ⚠️  no usable images — convert will fail.")
        } else if inv.total < 10 {
            print("   ⚠️  few images — aim for 20–40 overlapping shots for good results.")
        } else {
            print("   ✅ ready to convert.")
        }
    }
}
