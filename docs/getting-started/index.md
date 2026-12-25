# Getting started

auto-dj turns a recording of a [DJ.Studio](https://dj.studio) mix into an album: one gapless AAC file per track, with
the track's own tags, your name as album artist, one cover, a cue sheet and a tracklist. You plan and mix in DJ.Studio;
auto-dj reads the mix (its tracks, their files and tags, and its plan: the mix-in and mix-out cues and the transitions)
and finds each track in the recording by its sound, where the plan brings it in, so it works with DJ.Studio's own export
of the mix and with a live recording of you playing it. Each file starts at the mix's planned bass swap.

## Install (macOS)

auto-dj is a native macOS app and a command-line tool, both built from this repository in Swift. They need macOS 15 and
Xcode (for the macOS SDK); the repository pins the Swift toolchain through [mise](https://mise.jdx.dev):

```sh
brew install mise
git clone https://github.com/bitwise-media-group/auto-dj.git
cd auto-dj
git submodule update --init   # the shared toolchain, mounted at .mise/
mise trust --all              # once per clone
mise install                  # Swift and XcodeGen at the pinned versions
mise run build                # the auto-dj CLI, in $(swift build -c release --show-bin-path)
mise run app-run              # the AutoDJ app (signed Debug build, launched)
```

The app carries the same CLI inside it. With the app installed, link that onto `PATH` instead of building it:

```sh
ln -s /Applications/AutoDJ.app/Contents/MacOS/auto-dj ~/.local/bin/auto-dj
```

## Make an album

1. In DJ.Studio, export the mix as WAV, or record yourself playing it.
2. Find the mix: `auto-dj mixes`.
3. Make the album:

   ```sh
   auto-dj "Full Circle" ~/Desktop/full-circle.wav --art ~/Desktop/cover.jpg --dj "Deavon"
   ```

4. Check the report. To move a cut, edit `alignment.json` in the album's folder and run the same command again.

In the app: pick the mix, the recording and the cover, press **Align**, check the cuts, then **Export Album**.

See [`album`](../commands/album.md) for every option.
