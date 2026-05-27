# Photogram — Agent Notes

Images → 3D model via Apple's `PhotogrammetrySession` (RealityKit Object
Capture). Reusable engine + CLI now; a SwiftUI app may follow.

## Architecture

- **`PhotogrammetryKit`** (library) is the engine and the source of truth for
  all capability. Add features *here*, not in the CLI. It wraps
  `PhotogrammetrySession` behind an `async` streaming API
  (`reconstruct(...) -> AsyncThrowingStream<ReconstructionEvent, Error>`).
- **`photogram`** (executable) is a thin CLI: subcommands `Convert` (default),
  `Info`, `Doctor`. Argument parsing only — no reconstruction logic lives here.
- A future Mac app should import `PhotogrammetryKit` unchanged and render the
  same `ReconstructionEvent` stream.

## Key facts (verified against the macOS 15 SDK)

- `PhotogrammetrySession` has **no literal object/area mode**. `CaptureMode`
  resolves to a combination: `object` = masking on + bounding box kept;
  `area` = masking off + `ignoreBoundingBox`. The object/area *capture* toggle
  lives in iOS `ObjectCaptureSession`, not here.
- Input is **photos only** — no mesh. `PhotogrammetrySample` carries image +
  optional depth map + gravity + object mask. iOS HEICs embed depth + gravity
  that the session reads automatically for better scale.
- The folder initializer reads a **flat** folder (non-recursive). Don't add a
  "recursive" flag to `convert` — the SDK won't honor it.
- Deployment target is **macOS 15** so all knobs are available without
  `#available` noise (16K textures, quad mesh, etc.).

## Conventions

- Engine enums conform to `ExpressibleByArgument` in `Sources/photogram/Arguments.swift`
  so they parse directly as CLI values. New enums → add the conformance there.
- Progress rendering lives in `Reporting.swift` (`tty` / `json` / `quiet`).
  The `--json` schema is documented in the README — keep them in sync.
- Bump the version in **both** `Photogram.swift` (`CommandConfiguration.version`)
  and `CHANGELOG.md`. Regenerate the man page with `make manpage`.

## Build / test / run

```bash
swift build && swift test
swift run photogram doctor
make install            # release build → ~/.local/bin
```
