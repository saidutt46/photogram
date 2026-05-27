import ArgumentParser

@main
struct Photogram: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "photogram",
        abstract: "Turn a folder of images into a 3D model using Apple's Object Capture.",
        discussion: """
            photogram wraps Apple's PhotogrammetrySession (RealityKit Object
            Capture). Point `convert` at a folder of photos of an object or a
            scene and it writes a USDZ (or OBJ) model.

            Quick start:
              photogram convert ./shoe-photos shoe.usdz --mode object --detail full
              photogram info ./shoe-photos
              photogram doctor

            `convert` is the default, so this also works:
              photogram ./shoe-photos shoe.usdz
            """,
        version: "0.1.0",
        subcommands: [Convert.self, Info.self, Doctor.self],
        defaultSubcommand: Convert.self)
}
