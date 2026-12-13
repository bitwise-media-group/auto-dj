---
description:
  Match a Spotify or Apple Music playlist, or a pasted track list, with the library, as picks to build a set around,
  with Beatport searches for the tracks you don't have.
---

# import-playlist

```text
auto-dj import-playlist <link | file | -> [--missing]
```

Reads a **public Spotify or Apple Music playlist** from its share link, or a **track list** (a file, or `-` for stdin),
and lists which of its tracks are in your Rekordbox library:

```text
Spotify "mint": 75 tracks, 7 in the library, 0 in another mix, 68 missing
  missing  KI/KI - This One Is For All The Ravers                    https://www.beatport.com/search/tracks?q=KI%2FKI%20This%20One%20Is%20For%20All%20The%20Ravers
  missing  PAWSA - WORLDWIDE                                         https://www.beatport.com/search/tracks?q=PAWSA%20WORLDWIDE
  found    Kolter - Hey Everybody                                    Hey Everybody (Extended Mix)
  found    Chris Lorenzo, Chromeo - Fancy Footwork                   Fancy Footwork (Extended Mix)
  ...
Next: auto-dj build-set --picks-from "https://open.spotify.com/playlist/..."  (7 picks)
```

- **found**: the library has the same song, by one of the same artists, in the same mix. Original, extended and radio
  versions count as one mix; the library's extended mix is preferred.
- **version**: the library has the song only in another mix (a remix, or the original of a remix). It isn't picked.
- **missing**: with a Beatport track search for it. It's a search, not a checked match: check the mix before buying.

Nothing is written. Build a set around the found tracks with [`build-set --picks-from`](build-set.md), which takes the
same link or file. In the app, **Import Playlist…** in the Library does the same and adds the ticked tracks to your
picks; tick a "version" row to pick the mix you have instead.

## Sources

| Source        | How                                                                                                   |
| ------------- | ----------------------------------------------------------------------------------------------------- |
| Spotify       | A playlist link (`open.spotify.com/playlist/...`). Only its first 100 tracks: export larger ones.     |
| Apple Music   | A public playlist link (`music.apple.com/.../playlist/...`).                                          |
| Track list    | One `Artist - Title` per line, an M3U, or a CSV / tab-separated export with title and artist columns. |
| Beatport etc. | Copy the tracks as a track list: Beatport doesn't let other apps read its playlists.                  |

The playlists are read from the pages Spotify and Apple serve to anyone, so no account or API key is needed; if a
service changes its page, the import fails with an error and a pasted export still works
([ADR 0025](../decisions/0025-import-playlists-as-picks.md)).

| Flag        | Meaning                                         |
| ----------- | ----------------------------------------------- |
| `--missing` | Only list the tracks that aren't in the library |
