# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/), and the project aims to follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0] — 2026-05-26

Initial release. A working CLI over Apple's `PhotogrammetrySession`.

### Added
- **`PhotogrammetryKit`** library — an `async`, streaming wrapper around
  `PhotogrammetrySession`, reusable by the CLI and future apps. Exposes every
  session/request knob.
- **`photogram` CLI** with subcommands:
  - `convert` (default) — reconstruct a model from a folder of images.
  - `info` — inspect an input folder (image count, formats, usability).
  - `doctor` — check Object Capture support and engine limits.
- **Capture modes** — `--mode object|area` resolving to the right
  masking / bounding-box combination.
- **Full knob coverage** — detail (incl. `custom`), ordering, sensitivity,
  mesh primitive, object masking, bounding box, checkpoint dir, custom-detail
  polygon cap / texture size / texture maps / texture format, and a
  region-of-interest crop box.
- **Output styles** — live TTY progress (stage + ETA), `--json` line stream,
  and `--quiet`.
- **Safety** — overwrite guard (`--force`), output extension validation, and
  `--dry-run`.
- Unit tests, generated man page, and a `Makefile` install target.
