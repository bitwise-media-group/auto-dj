---
description: Split a recording of a DJ.Studio mix into a gapless, tagged album with a cue sheet and tracklist.
---

# album

```text
auto-dj [album] "<mix>" <recording> --art COVER [--dj NAME] [--album NAME] [--date YYYY-MM-DD]
                [--out DIR] [--realign] [--no-export] [--no-trim]
```

`album` is the default command, so `auto-dj "Full Circle" mix.wav --art cover.jpg` runs it. It turns a recording of a
[DJ.Studio](https://dj.studio) mix into an album. The mix says which tracks are played, in what order, from which files,
with which tags, and how: each track's mix-in and mix-out cues, the jumps planned in it, and each transition's length
and bass swap. The audio says when.

Each track is found in the recording by its sound, at the tempo it was played (±10%), within 20 s of where the mix
brings it in over the previous track. A track with planned jumps is found stretch by stretch. Each file starts where the
mix hands over to its track: at the transition's bass swap, or in the middle of a transition without one (on a phrase).
A track the mix has no plan for (no mix data) is found anywhere and cut by ear, where it takes the bass over, snapped to
its phrase start ([ADR 0026](../decisions/0026-albums-from-dj-studio-mixes.md),
[ADR 0017](../decisions/0017-split-recordings-by-alignment.md)).

The recording can be DJ.Studio's own export of the mix (File › Export › WAV) or a live recording of you playing it.

`<mix>` is the mix's name (exactly, ignoring case, or any unique part of one), its key, or a link holding its key;
[`mixes`](mixes.md) lists them. DJ.Studio's database is only read, so DJ.Studio may stay open.

Into `--out` (default `~/.cache/auto-dj/albums/<mix>`):

| File                      | What                                                                                   |
| ------------------------- | -------------------------------------------------------------------------------------- |
| `alignment.json`          | Each track's status, where it was heard, its fit and its `cut`                         |
| `NN - Artist - Title.m4a` | The track: 256 kb/s AAC, its own tags, the mix as album, the DJ as album artist, cover |
| `<album>.cue`             | A cue sheet for the whole recording, one track per cut                                 |
| `tracklist.txt`, `.json`  | `h:mm:ss  Artist – Title` for each track (the JSON adds each track's ISRC)             |

## The report

```text
   no  cut           status           conf  title
    1  0:00:00.000   ok               0.97  Make You Move  (Original Mix)
    2  0:05:11.109   ok               0.93  Midnight Funk (Deeplomatik Mix)
                     ! jumps at 0:08:02.310 from 0:03:21.310 to 0:03:52.281 of the track (a loop or jump)
    …
```

| Status           | Meaning                                                                 |
| ---------------- | ----------------------------------------------------------------------- |
| `ok`             | Found with a score of 0.88 or more                                      |
| `low-confidence` | Found, but check it: a lower score, a short excerpt, a tempo at ±10%    |
| `not-found`      | Not heard in the recording: left out                                    |
| `no-audio`       | No audio file here (a streaming track or a missing file): give it a cut |

## Reviewing

`alignment.json` is the review step. Edit a track's `cut` (`h:mm:ss.sss` into the recording) to move where its file
starts, clear it (`""`) to leave the track out, or give a `no-audio` track a cut to put it in, then run the command
again: it reuses the file and its edits. `--realign` aligns from scratch, keeping cuts you edited. `--no-export` only
aligns and reports. If the mix's tracks have changed since the file was written, the command stops and asks for
`--realign`.

## Encoding

Each file is 256 kb/s AAC from Apple's encoder (AVFoundation). The recording is decoded once and split at exact samples,
and each file's edit list trims the encoder's priming and padding: every file is checked to play exactly its samples, so
the album plays back gaplessly as the mix. Each file keeps the track's title, artist, composer, genre, comment and label
(as grouping). The album is `--album` (default: the mix's export title, else its name), the album artist `--dj`
(default: the mix's artist), the date `--date` (default: the day the recording was made), and the cover `--art` (the
tracks' own art is not used).

The silence before the music and after it (below −60 dBFS) is left out of the first and last files, keeping 10 ms before
the first sound. `--no-trim` keeps it, so the files cover the whole recording.
