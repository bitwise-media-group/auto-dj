---
status: superseded by [0026](0026-albums-from-dj-studio-mixes.md)
date: 2026-12-13
decision-makers: Deavon
---

# Import Spotify and Apple Music playlists as picks, and link missing tracks to Beatport

## Context and Problem Statement

Sets are often sketched outside Rekordbox first: a Spotify or Apple Music playlist, a Beatport chart. To build a set
around one ([0021](0021-build-sets-around-picked-tracks.md)), the DJ had to find each of its tracks in the library and
pick it by hand, and work out which ones to buy. How should auto-dj read such a playlist, match it with the library, and
point at what's missing?

## Decision Drivers

- Use each service only the way it lets outside apps use it: no borrowed client credentials, no logging in on the DJ's
  behalf through someone else's client, nothing that gets round bot protection.
- No setup: a share link should be enough.
- A wrong match is worse than a missed one: a picked track shapes the whole set.
- Nothing is written to Rekordbox; the picks feed `build-set` and the app's Build Set as hand picks do.

## Considered Options

- Spotify / Apple Music: their public pages (Spotify's embed widget page, Apple's playlist page), or their official APIs
  (a Spotify developer app's client credentials, a MusicKit key)
- Beatport: its v4 API through the client its API-docs page uses (log in with the DJ's password), the client its embed
  widget uses, an in-app browser that reads the page the DJ opens, or a pasted track list
- Missing tracks: a Beatport search link, an exact Beatport track link, or adding them to the DJ's Beatport cart

## Decision Outcome

Chosen options: the **public pages** for Spotify and Apple Music, a **pasted track list** for everything else (Beatport
included), and a **Beatport search link** for missing tracks. The DJ chose not to use Beatport's API-docs or embed
clients (both are Beatport's own credentials, and logging in through them is against its terms) and found an in-app
browser overkill; Beatport's site is behind a Cloudflare challenge, so it can't be read directly either. Without the API
there is no exact track link and no cart: add-to-cart is left until Beatport offers outside apps a way to do it.

**Reading** (`PlaylistImport`):

- Spotify: `open.spotify.com/playlist/<id>` (or `spotify:playlist:<id>`) is read from
  `open.spotify.com/embed/playlist/<id>`, the page Spotify serves for embedding a playlist. Its Next.js data lists the
  tracks with their artists, but only the first 100, without the total: a page of 100 is reported as possibly cut short.
- Apple Music: `music.apple.com/<country>/playlist/...` is read from the page itself: its `serialized-server-data` has a
  header (name, `trackCount`) and a track list (title, artists). Fewer tracks than `trackCount` is reported.
- Requests say who they are (`User-Agent: AutoDJ/1.0`); both pages serve the same data to it.
- A track list: one `Artist - Title` per line (numbering, comments and file paths skipped), an M3U's `#EXTINF` lines, or
  a CSV / tab-separated table whose header names a title and an artist column (Exportify, TuneMyMusic, Music's Export
  Playlist). This is also how a playlist of more than 100 Spotify tracks, or a Beatport chart, gets in.
- Albums and other links are refused; a Beatport link is refused with a hint to paste the tracks.

**Matching** (`TrackMatch`): a playlist track is the library track with

1. the same **song**: the title without featured artists and mix names, folded (case, accents, apostrophes, `&` as
   `and`, a leading "the"). A trailing `- …` or a bracket is a mix name when it has a mix word (mix, remix, edit,
   extended, radio, dub, VIP…); other brackets ("So Easy (To Fall In Love)") are left out on both sides, as services
   differ on keeping them;
2. **an artist in common**: every credit split into names (on `,`, `&`, `feat.`, `x`, `vs.`…, both sides alike so a band
   with `&` in its name still matches itself), featured artists in the title included. A side with no artist matches
   any;
3. the same **mix**: the mix name's words without the generic ones (original, extended, radio, club, mix, edit, remix…).
   Original, extended and radio versions are one mix; "Tiësto Remix" is `{tiesto}`.

The same song in another mix is reported as **another version** and not picked unless the DJ ticks it. Among matches,
analysed tracks come first, then extended mixes, then the shortest title. The found tracks, in playlist order and each
once, are the picks.

**Missing tracks** link to Beatport's track search for the main artist and title (with the remix name, if any). It's a
search, not a verified match: the DJ checks the mix before buying.

**Where.** `auto-dj import-playlist <link|file|->` lists what was found, in another mix and missing (with the search
links); `build-set --picks-from <link|file|->` adds the found tracks to `--pick`'s, skipping any without Rekordbox
analysis, and `--tracks` defaults to the picks when there are more than 16. In the app, the Library's **Import
Playlist…** matches a link or a pasted list, shows each track's match with a checkbox (found ones ticked), Beatport
links and **Copy Missing**, and adds the ticked tracks to the picks.

### Consequences

- Good, because a playlist becomes picks in one step, with no account or key.
- Good, because a missing remix is never swapped for the original (or the reverse) without the DJ seeing it.
- Bad, because both pages are undocumented: a redesign breaks the import. It fails with a plain error naming the
  service, and a pasted export still works.
- Bad, because Spotify's page stops at 100 tracks, and Beatport playlists only come in as pasted text.
- Bad, because the Beatport link is a search: no exact link, no cart.
- Neutral, because matching is exact on the folded title: a misspelt title or a retitled release is reported missing
  rather than guessed at.

### Confirmation

`PlaylistImportTests` (trimmed copies of a real Spotify embed page and Apple Music page in `Fixtures/import/`, link
parsing, track lists and tables) and `TrackMatchTests` (songs, mixes, artists, accents, ranking, picks, Beatport
searches).

On the DJ's library (2026-12-13, 315 tracks): Spotify's "mint" (75 tracks) found 7, each the library's extended mix,
with no false matches. Every library title containing a missing track's title was checked by hand: all were other songs
or covers by other artists ("Smalltown Boy" by Kotiēr for Bronski Beat's). A pasted list of four library tracks and two
missing ones built a 10-track set around the four with no key clashes or vocal overlaps.
