# auto-dj

`auto-dj` turns a recording of a [DJ.Studio](https://dj.studio) mix into an album: one gapless AAC file per track, with
the track's own tags, the DJ as album artist, one cover, a cue sheet and a tracklist.

You plan and mix in DJ.Studio. auto-dj reads the mix from DJ.Studio's database, read-only: the tracks in order, their
files, tags and ISRCs, and the mix's plan (each track's mix-in and mix-out cues, its planned jumps, each transition's
length and bass swap). It finds each track in the recording by its sound, where the plan brings it in, and cuts at the
planned bass swap. So the recording can be DJ.Studio's own WAV export of the mix or a live recording of you playing it
([ADR 0026](docs/decisions/0026-albums-from-dj-studio-mixes.md),
[ADR 0017](docs/decisions/0017-split-recordings-by-alignment.md)).

It's a native macOS app and command-line tool in Swift
([ADR 0018](docs/decisions/0018-rewrite-as-a-native-macos-app.md)) on AVFoundation and Accelerate, with no external
tools or services. The documentation site (`mise run serve`, published at <https://oss.bitwisemedia.uk/auto-dj/>) has
every option.

> auto-dj used to cue Rekordbox tracks and prepare sets. DJ.Studio does that now, so that code is gone; ADRs 0001–0025
> record it.

## Setup (macOS)

```sh
brew install mise
cd ~/Repos/bitwise-media-group/auto-dj
git submodule update --init         # the shared toolchain, mounted at .mise/
mise trust --all                    # once per clone
mise install                        # Swift and XcodeGen at the pinned versions
mise run build                      # the auto-dj CLI, in $(swift build -c release --show-bin-path)
mise run app-run                    # the AutoDJ app (signed Debug build, launched; needs Xcode)
```

It needs macOS 15 and Xcode (for the macOS SDK). The app carries the same CLI inside it, so with the app installed you
can put that on `PATH` instead of building it:

```sh
ln -s /Applications/AutoDJ.app/Contents/MacOS/auto-dj ~/.local/bin/auto-dj
```

auto-dj finds DJ.Studio's database through `root-folder` in `~/Library/Application Support/DJ.Studio/config.json` (by
default `~/Music/DJ.Studio`); `--studio-dir` or `DJ_STUDIO_DIR` overrides it.

## Making an album

```sh
auto-dj mixes                                             # the mixes, newest first, with their keys
auto-dj "Full Circle" ~/Desktop/full-circle.wav \
  --art ~/Desktop/cover.jpg --dj "Deavon"                 # align, report, export
```

`album` is the default command (`auto-dj album "<mix>" <recording>` is the same). The mix is its name (exactly, or any
unique part), its key or a link holding it. Into `--out` (default `~/.cache/auto-dj/albums/<mix>`) it writes:

| File                      | What                                                                                   |
| ------------------------- | -------------------------------------------------------------------------------------- |
| `alignment.json`          | Each track's status, where it was heard, its fit and its `cut`                         |
| `NN - Artist - Title.m4a` | The track: 256 kb/s AAC, its own tags, the mix as album, the DJ as album artist, cover |
| `<album>.cue`             | A cue sheet for the whole recording, one track per cut                                 |
| `tracklist.txt`, `.json`  | `h:mm:ss  Artist – Title` for each track (the JSON adds each track's ISRC)             |

The report lists each track's cut, status (`ok`, `low-confidence`, `not-found`, `no-audio`) and confidence, with notes
on loops and jumps. To move a cut, edit `alignment.json` (a track's `cut`, `h:mm:ss.sss`; clear it to leave the track
out, or give a `no-audio` streaming track one) and run the same command again: it reuses the file. `--realign` starts
over (keeping cuts you edited), `--no-export` only aligns, `--no-trim` keeps the silence at either end. The album
defaults to the mix's export title (`--album`), the album artist to the mix's artist (`--dj`) and the date to the
recording's (`--date`).

The app is one window: pick the mix, the recording and the cover, press **Align**, check the cuts on the timeline, then
**Export Album**.

## Development

The shared [toolchain](https://github.com/bitwise-media-group/toolchain) submodule at `.mise/` provides the common gates
(license, prose, shell and workflow lint); `tasks.toml` adds the Swift build, test, format and lint, the Xcode tasks and
the CLI tasks (`mise run album …`, `mise run mixes`, `mise run cue -- <args>`). `make <task>` and `mise run <task>` are
interchangeable.

```sh
mise run fmt        # swift format, license headers, prettier for markdown
mise run lint       # swift format lint --strict, license, prose, shell and workflow checks
mise run test       # swift test + coverage -> coverage/ (synthetic tracks, fixture databases; no DJ.Studio needed)
mise run build      # swift build -c release (AutoDJKit + the auto-dj CLI)
mise run gen        # AutoDJ.xcodeproj from project.yml (XcodeGen; after adding/removing app files)
mise run app-build  # the app, unsigned
mise run pr         # all of the above, then ./commit.sh if present
mise run serve      # docs site on http://localhost:8004
```

AutoDJKit uses Apple frameworks, so `build` and `test` skip on Linux; Xcode Cloud builds the app and runs `swift test`
first (`ci_scripts/ci_post_clone.sh`).

Renovate bumps the submodule to each new toolchain tag (`.gitmodules` records the tag in `branch`). Don't run
`mise lock` here: the lockfile lives in the toolchain.

## Layout

```text
Package.swift        AutoDJKit + the auto-dj CLI (SwiftPM)
Sources/AutoDJKit/
  Config/            paths (DJ.Studio's folder, the work folder), errors
  DJStudio/          DJ.Studio's database, read-only: mixes, versions, tracks, tags, beat grids, phrases
  Audio/             AVFoundation decode and decimation
  Features/          band energies via vDSP (cache: <work>/features/*.f32.lzfse)
  Recording/         the album: align the mix's tracks with the recording, pick the cuts, encode and tag
  Num/, Text/        percentiles and windows; report and file-name formatting
Sources/AutoDJCommands/  the commands (swift-argument-parser)
Sources/AutoDJCLI/   the auto-dj entry point (also embedded in the app as Contents/MacOS/auto-dj)
Tests/               Swift Testing (synthetic tracks, fixture databases)
App/                 the macOS app (SwiftUI); project.yml -> AutoDJ.xcodeproj (XcodeGen)
```
