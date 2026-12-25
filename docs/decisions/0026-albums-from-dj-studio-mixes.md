---
status: accepted
date: 2026-12-25
decision-makers: Deavon
---

# Make albums from DJ.Studio mixes, cut on their plan, and drop everything else

## Context and Problem Statement

DJ.Studio v5 now does what auto-dj was built for: it analyses tracks (beat grid, phrases, key), checks keys, plans
transitions, previews the mix and exports it. Deavon plans sets there now, and no longer cues tracks or prepares sets in
Rekordbox. The one auto-dj capability DJ.Studio lacks is turning a recording of a mix into an album: one gapless, tagged
file per track with the album's cover, a cue sheet and a tracklist ([0017](0017-split-recordings-by-alignment.md)). That
split worked from a Rekordbox play history ([0016](0016-create-playlists-from-histories.md)). What should auto-dj
become, and where should it get the mix's tracks from?

## Decision Drivers

- Keep the album: sample-exact cuts, gapless AAC files, the track's own tags, the DJ as album artist, one cover, a cue
  sheet and a tracklist, and the reviewable `alignment.json`.
- A much simpler interface: a mix, a WAV and a cover in, an album out.
- Work whether the WAV is DJ.Studio's own export of the mix or a live recording of it being played.
- Never write to DJ.Studio's data, and don't depend on DJ.Studio running.

## Considered Options

- Read the mix from DJ.Studio's local database and find each track in the recording by its sound alone (the existing
  alignment)
- Read the mix and its plan (each track's mix-in and mix-out cues, its beats as the mix plays them, the transitions'
  lengths and bass swaps) and use it to say where to look for each track and where to cut, with the sound giving the
  timing
- Rebuild DJ.Studio's timeline from the plan and its tempo line to get the cuts without listening
- Take a tracklist or cue sheet exported from DJ.Studio
- Ask the running DJ.Studio for the mix through its MCP connector

## Decision Outcome

Chosen option: "read the mix and its plan, and let the sound give the timing". DJ.Studio doesn't store a mix's timeline
in seconds: it works it out at runtime from the tempo line. But the plan it stores, in beats, doesn't depend on tempo.
As a transition starts, the outgoing track is on its mix-out cue and the incoming one on its mix-in cue. The bass swap
is a known number of the incoming track's beats later. That says where to look for each track, relative to where the
previous one is heard, and where its file starts. Only the sound can say when each transition actually happened. A live
recording's transitions are started by hand and drift by a few seconds, and an export follows a tempo line that isn't
stored exactly. So the timeline isn't rebuilt without listening.

Sound alone was the first version, and it fell short on the first real recording. On "Release Party" (REC032, a live
recording that followed the mix) it rated 9 tracks `ok`, 6 `low-confidence` and missed one. A whole-recording search,
with a dozen probes from each whole track, finds tracks that are only partly played unreliably. A tracklist export adds
a manual step and loses the files and beat grids. The connector needs DJ.Studio running and an online session. It was
used once, to check how DJ.Studio reads its own records (below).

**Reading a mix** (`DJStudio.Database`, read-only, so DJ.Studio may stay open). DJ.Studio keeps one JSON file per record
under `<root>/Database/<table>/`, where `<root>` is the `root-folder` in DJ.Studio's `config.json` (by default
`~/Music/DJ.Studio`). Some tables are sharded into two-character folders (`<table>/<shard>/<key>`), so a record is
looked up directly and then in each shard.

- `projects-meta-table/<mix key>`: the mix (name, artist, genre, export title, `isDeleted`) and its saved `versions`.
  The newest version on disk is the mix.
- `projects-table/<version key>`: the version's `mixList`, the tracks in order, each a mix item key and a library key,
  and its transitions (`autoEffects`, each keyed by its outgoing mix item: `duration` in beats and `effects`; an
  `AE_Bass_Swap…` effect swaps the bass at `effectCenter`, a fraction of the transition).
- `mix-data-table/<version>/<item>`: how the mix plays the track. `mixMap` lists the track's beats in the order the mix
  plays them (`time`, `trackBeatIx`), so a planned jump is a gap in `trackBeatIx`. The type-0 `systemCuePoints` are the
  mix-in and mix-out cues, as indexes into `mixMap`.
- `audio-library-table/<shard>/<library key>`: the track's file (`externalRec.fileLocationPath`, else
  `lastKnownFilePath`, else `name`) and tags (title, artist, genre, label, comment, release year, ISRC). Streaming
  tracks (Beatport) have no file and come out `no-audio`, so their cut is set by hand as before.
- `track-structures-table/<shard>/<mix item key>`: the beat grid (`beatData`, ordered by `nr`; it usually starts a beat
  before the file) and phrases (`phraseData[].startBeatNr`) as edited in that mix. If the mix item has none, the library
  track's own structure is used.

A mix is named by its key, a version's key, any text holding one (a link), or its name: exactly (ignoring case), else a
unique part of one.

**The plan** (`MixAlign.Plan`, per track). The first track plays from its first beat. Every other track comes in on its
mix-in cue as the transition into it starts. The transition out starts on the track's mix-out cue and lasts the
transition's `duration` beats. The incoming track takes over (and its file starts) at the bass swap, at `effectCenter`
of the transition. A transition without a swap (a crossfade, a bass fade) takes over at its middle, rounded down to a
phrase from the mix-in cue, or to a bar when shorter than two phrases. DJ.Studio's own reading of these records was
checked through its MCP connector on 2026-12-25, for both mixes. Each transition starts on the mix beat where its
incoming track starts. `inAtTrackBeat` is the mix-in cue. `outAtTrackBeat` is `trackBeatIx` at the mix-out cue's
`mixMap` index: Innerbass's mix-out cue 353 is its beat 609, after two planned jumps. The first track starts on its
first beat even when its mix-in cue is later.

**Aligning with the plan.** Each track is searched for within 20 s (`planSlackSec`) of where the plan brings it in,
counted from where the previous track was found. Its probes cover the whole track densely, one every probe length, which
the narrow window makes affordable. A live transition can be audible outside the planned stretch: Building Bridges was
heard about 130 beats before its mix-in cue. With a dozen probes, whether a clean, distinctive stretch is among the best
three is luck. A track with planned jumps is searched once per stretch, where the plan puts that stretch. Its path
through the recording is then one piece per planned stretch rather than a trace, which can miss a jump made inside a
transition, or see a jump where a repetitive track lines up a phrase off. A stretch is fitted on its own probes where
heard. One heard only under the other track keeps the plan's position. The cut is the planned takeover, mapped into the
recording through the incoming track's fit. The bass takeover heard in the recording is still worked out and kept in
`alignment.json`, but it is too rough in a mix full of EQ moves to second-guess the plan. Without a plan (no mix data),
a track is found and cut by ear as in [0017](0017-split-recordings-by-alignment.md). The fine fit now searches tempo and
position together. Tuning one, then the other, failed when probes spread over minutes pinned the position to the wrong
tempo: on Papi the right fit scored 0.93 and the search settled on 0.79.

**Phrases.** `phraseData[].startBeatNr` indexes the beats in order from 0, like `mixMap` and the cues: it is not their
`nr`. Track 2's mix-in cue 65 is its phrase starting at 65, its 66th beat (`nr` 64). Reading it as `nr` put every phrase
a beat late on most tracks. DJ.Studio's first phrase starts on the track's first beat (often the one before the file),
off the bar grid the others follow. So the 16-beat grid is anchored where most phrases start (mod 16), and only phrase
starts on that bar position count. Phrases now only matter for the cut by ear.

**What stays.** The alignment's thresholds ([0017](0017-split-recordings-by-alignment.md)) and `alignment.json`. The
file now names the mix's key and version, and refuses to be reused if the mix's tracks changed. The export stays: Apple
AAC 256 kb/s `.m4a`, gapless, checked sample-exact. So do the cue sheet and the tracklist, which now carries each
track's ISRC. The album defaults to the mix's export title, the album artist to the mix's artist and the date to the
recording's creation date.

**What goes.** Everything that read or wrote Rekordbox (`master.db` and SQLCipher, ANLZ, `SafeWrite`, the cue template,
the rules and `evaluate`, `plan`/`review`/`apply`, `cue-sync`, `usb-check`), sets (`set`, `build-set`, key checks, the
transition cache, previews and the render engine), `import-playlist`, the demo set, the play histories, and
`recording --write` (playlists and cached transitions). The E/G "transition as played" analysis only fed the transition
cache, so it goes too. The command line is `auto-dj album "<mix>" <mix.wav> --art <cover>` (the default command, so
`auto-dj "<mix>" …` works) and `auto-dj mixes`. The app is one window: pick the mix, the recording and the cover, align,
review the cuts, export.

### Consequences

- Good, because the whole tool is one step: a mix, a WAV and a cover in, an album out, with the cuts reviewable.
- Good, because the cuts are the mix's own transitions, not guesses, and tracks played only in part or with jumps are
  found where the plan puts them.
- Good, because it works for DJ.Studio exports and for live recordings alike, and DJ.Studio's data is only ever read.
- Good, because the code shrinks to the alignment and the export (about a fifth of what it was), with no Rekordbox
  safety rules to keep.
- Bad, because DJ.Studio's database layout is undocumented. If a DJ.Studio update changes it, reading the mix fails with
  the record that couldn't be read, rather than guessing.
- Bad, because a live recording that departs from the plan is still cut by the plan, as far as the searches allow:
  transitions started up to 20 s off, a swap made a phrase early. Check its report and move cuts in `alignment.json`.
- Bad, because a mix of streaming tracks has nothing to align against: those cuts are set by hand.

### Confirmation

`DJStudioTests` read a fixture database laid out like DJ.Studio's (sharded tables, two saved versions, a deleted mix, a
streaming track, a missing file, per-item and per-track structures, mix data with a planned jump, a bass swap and a
crossfade) and resolve mixes by name, part of a name, key, version key and link. `PlanTests` check beat times and played
stretches through a jump. `GridTests` check that the off-grid first phrase doesn't count. `AlignmentTests` render four
synth tracks and mix three at 126 BPM, with a 64-beat jump in one. Every track is found (the unplayed one isn't). By
ear, every cut lands within a beat of the bass swap; with the plan, within 20 ms of it, through the jump.

On REC032 ("Release Party", 57 minutes, 16 tracks, recorded live on 2026-12-24), the plan's predicted offsets matched
the ones found by sound within a few seconds, after a constant 13–19 s start offset. With the plan, 15 tracks are `ok`
(0.89–0.99) and one `low-confidence`: Innerbass (0.87), whose first planned stretch lies wholly under BABYLON in a
156-beat transition. None is missed. Innerbass's cut, 0:22:51.776, is within a second of 0:22:50.9 worked out by hand
from the plan. On 2026-12-25, a recording built from the first three tracks of the real "Full Circle" mix found all
three (confidence 0.93–0.99) and left the other 13 out (0.23–0.66).
