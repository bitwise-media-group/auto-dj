// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import ArgumentParser
import AutoDJKit
import Foundation

struct ImportCmd: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "import-playlist",
        abstract: "match a Spotify / Apple Music playlist with the library (picks for build-set)",
        discussion: """
            Reads a public Spotify or Apple Music playlist (its share link), or a track list (a file, or -
            for stdin: one "Artist - Title" per line, an M3U, or a CSV / tab-separated export), and lists
            which of its tracks are in the Rekordbox library, which are there only in another mix, and
            which are missing, with a Beatport search for each. Nothing is written. Build a set around the
            tracks found with `build-set --picks-from`.

                auto-dj import-playlist "https://open.spotify.com/playlist/..."
                auto-dj build-set --picks-from "https://music.apple.com/gb/playlist/..." --tracks 24
            """)
    @OptionGroup var g: Globals
    @Argument(help: "a Spotify or Apple Music playlist link, a track list file, or - (stdin)") var source: String
    @Flag(help: "only list the tracks that aren't in the library") var missing = false

    func run() async throws {
        let (pl, ms, lib) = try await importPlaylist(source, g.paths)
        print(importSummary(pl, ms))
        for m in ms where !missing || m.status != .found {
            print(importLine(m, lib))
        }
        let picks = TrackMatch.picks(ms)
        if !picks.isEmpty && !missing {
            print("\nNext: auto-dj build-set --picks-from \"\(source)\"  (\(picks.count) picks)")
        }
    }
}

/// Reads the playlist at source (a link, a track list file, or - for stdin) and matches it with
/// the library. Returns the library by ID, for printing.
func importPlaylist(_ source: String, _ p: Paths) async throws -> (
    ExternalPlaylist, [ImportMatch], [String: LibraryTrack]
) {
    var input = source
    let file = Config.expandUser(source)
    if source == "-" {
        input = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
    } else if FileManager.default.fileExists(atPath: file) {
        // Music's Export Playlist writes UTF-16; usedEncoding reads its byte order mark
        var enc = String.Encoding.utf8
        input = try String(contentsOfFile: file, usedEncoding: &enc)
    }
    let pl = try await PlaylistImport.load(input)
    let tracks = try Library.tracks(RekordboxDB.readCopy(p.masterDB).sql, featureDir: p.featureDir)
    let ms = TrackMatch.match(pl, library: tracks)
    return (pl, ms, Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }))
}

/// "Spotify playlist "Name": 50 tracks, 12 in the library, 3 in another mix, 35 missing".
func importSummary(_ pl: ExternalPlaylist, _ ms: [ImportMatch]) -> String {
    func n(_ s: ImportMatch.Status) -> Int { ms.filter { $0.status == s }.count }
    let what = pl.service == .text ? "Track list" : "\(pl.service.rawValue) \"\(pl.name)\""
    var s =
        "\(what): \(ms.count) tracks, \(n(.found)) in the library, "
        + "\(n(.otherVersion)) in another mix, \(n(.missing)) missing"
    if pl.truncated {
        s +=
            pl.service == .spotify
            ? "\n(Spotify's page lists only the first \(PlaylistImport.spotifyLimit) tracks: export the playlist "
                + "as CSV, e.g. with Exportify, to import all of it)"
            : "\n(the page lists \(pl.tracks.count) of the playlist's \(pl.total ?? 0) tracks)"
    }
    return s
}

/// One playlist track: what the library has of it, and the Beatport search when it's missing.
func importLine(_ m: ImportMatch, _ lib: [String: LibraryTrack]) -> String {
    let src = Text.padRight(Text.truncate(m.source.label, 56), 56)
    switch m.status {
    case .found:
        let t = lib[m.tracks[0]]
        let note = t?.analysis == .analysed ? "" : "  (not analysed: run features)"
        return "  found    \(src)  \(t?.title ?? m.tracks[0])\(note)"
    case .otherVersion:
        let others = m.tracks.compactMap { lib[$0]?.title }.prefix(2).joined(separator: "; ")
        return "  version  \(src)  you have: \(others)\n           \(m.beatport.absoluteString)"
    case .missing:
        return "  missing  \(src)  \(m.beatport.absoluteString)"
    }
}
