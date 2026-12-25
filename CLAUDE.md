# auto-dj

`auto-dj` turns a recording (WAV) of a DJ.Studio mix into an album: gapless AAC `.m4a` per track with the tracks' tags,
the DJ as album artist, cover art, a cue sheet and a tracklist. It used to cue Rekordbox tracks and prepare sets; that
was all removed when Deavon moved to DJ.Studio v5 (ADR 0026). Read the ADRs in `docs/decisions/` (MADR, `NNNN-title.md`)
before changing behaviour: what it does now is 0026 (DJ.Studio, the grid), 0017 (the alignment and the export) and 0018
(Swift, the app); 0001–0016 and 0019–0025 are superseded history. Record a new decision as the next-numbered ADR (see
`docs/decisions/index.md`).

- Swift (ADR 0018): the `AutoDJKit` library and the `auto-dj` CLI (swift-argument-parser) in `Package.swift`, the macOS
  app in `App/` (SwiftUI, one window, Developer ID, no App Sandbox) on AutoDJKit. `mise run build` / `mise run test`, or
  `mise run album "<mix>" <wav> --art <cover>` / `mise run mixes` (CLI tasks in `tasks.toml`, via `scripts/cli.sh`). No
  ffmpeg: audio is AVFoundation, DSP is Accelerate. macOS only; on Linux `build`/`test` skip, and Xcode Cloud builds the
  app after `swift test` (`ci_scripts/ci_post_clone.sh`).
- The commands live in `AutoDJCommands` (`album`, the default, and `mixes`); `Sources/AutoDJCLI/AutoDJCLI.swift` is the
  entry point for both SwiftPM's `auto-dj` and the Xcode `auto-dj` tool target, which the app embeds as
  `Contents/MacOS/auto-dj` (signed and notarized with it; there is no separate CLI release).
- DJ.Studio (`Sources/AutoDJKit/DJStudio`): only ever read its database (`<root-folder>/Database/<table>/…`, one JSON
  file per record, some tables sharded `<table>/<xx>/<key>`; layout in ADR 0026). Never write to it. Its layout is
  undocumented: fail with the record that couldn't be read rather than guess.
- The alignment (`Sources/AutoDJKit/Recording`) keeps its calibrated thresholds (ADR 0017); change them only with a
  check against real recordings.
- App: `project.yml` → committed `AutoDJ.xcodeproj` (XcodeGen). Run `mise run gen` after adding/removing app files, then
  `mise run app-build` (unsigned) or `mise run app-run` (signed Debug build, launched).
- Toolchain: the `.mise/` submodule (bitwise-media-group/toolchain, common tasks; the Swift ones are in `tasks.toml`).
  Run `mise run fmt` then `mise run lint` before committing (`swift format` with `.swift-format`); never run `mise lock`
  here.
- Keep behaviour, not bytes: prefer Swift/Apple primitives.
- Tests: `mise run test` (Swift Testing; synthetic tracks and fixture databases written in the tests, no DJ.Studio
  needed).
- Docs site: Zensical (`zensical.toml`, `docs/`, `overrides/`); `mise run serve` / `mise run docs-build`.
