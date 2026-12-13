// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

/// One track of an imported playlist and what the library has of it (ADR 0025).
public struct ImportMatch: Sendable, Equatable, Identifiable {
    public enum Status: String, Sendable {
        /// The library has this mix (or, for an original / extended / radio version, one of those).
        case found
        /// The library has the song, but only in another mix (a remix of it, or the original of a
        /// remix): reported, never picked unless the DJ chooses it.
        case otherVersion
        /// The library doesn't have the song.
        case missing
    }

    /// The track's position in the playlist (0-based).
    public var id: Int
    public var source: ExternalTrack
    public var status: Status
    /// The library's tracks for it, best first: the match (found), the other mixes
    /// (otherVersion), or none (missing).
    public var tracks: [String]
    /// A Beatport search for it, to buy the track (or the mix) the library is missing.
    public var beatport: URL
}

/// Matches an imported playlist's tracks with the library's (ADR 0025): the same song (its
/// title without mix names or featured artists), by at least one of the same artists, in the
/// same mix. Original, extended and radio versions count as one mix; remixes count by remixer.
public enum TrackMatch {
    public static func match(_ pl: ExternalPlaylist, library: [LibraryTrack]) -> [ImportMatch] {
        var bySong: [String: [(LibraryTrack, Song)]] = [:]
        for t in library {
            let s = song(title: t.title, artists: t.artist.isEmpty ? [] : [t.artist])
            if !s.base.isEmpty { bySong[s.base, default: []].append((t, s)) }
        }
        return pl.tracks.enumerated().map { i, x in
            let s = song(title: x.title, artists: x.artists)
            let same = (bySong[s.base] ?? []).filter { _, l in
                s.artists.isEmpty || l.artists.isEmpty || !s.artists.isDisjoint(with: l.artists)
            }
            let exact = same.filter { $0.1.version == s.version }
            let url = beatportSearch(s)
            if !exact.isEmpty {
                return ImportMatch(id: i, source: x, status: .found, tracks: rank(exact).map(\.id), beatport: url)
            }
            if !same.isEmpty {
                return ImportMatch(id: i, source: x, status: .otherVersion, tracks: rank(same).map(\.id), beatport: url)
            }
            return ImportMatch(id: i, source: x, status: .missing, tracks: [], beatport: url)
        }
    }

    /// The found tracks, in playlist order, each once: the picks a set is built around.
    public static func picks(_ ms: [ImportMatch]) -> [String] {
        var seen = Set<String>()
        return ms.compactMap { m in m.status == .found ? m.tracks.first : nil }.filter { seen.insert($0).inserted }
    }

    /// Analysed tracks first, then extended mixes, then the shortest title.
    static func rank(_ xs: [(LibraryTrack, Song)]) -> [LibraryTrack] {
        func key(_ t: LibraryTrack) -> (Int, Int, Int) {
            let order: [LibraryTrack.Analysis: Int] = [.analysed: 0, .missing: 1, .noAudio: 2]
            return (order[t.analysis]!, t.title.localizedCaseInsensitiveContains("extended") ? 0 : 1, t.title.count)
        }
        return xs.map(\.0).sorted { key($0) < key($1) }
    }

    // ---------------------------------------------------------------- songs

    /// A title and its artists, normalised for matching.
    struct Song: Equatable {
        /// The title without mix names or featured artists: "levels".
        var base: String
        /// Every artist credited, featured ones included, one name each: ["avicii"].
        var artists: Set<String>
        /// The mix's distinguishing words: [] for an original / extended / radio version,
        /// ["tiesto"] for "Tiësto Remix", ["dub"] for "Dub Mix".
        var version: Set<String>
        /// The title as Beatport is searched for it: no featured artists or generic mix names.
        var search: String
        /// The first credit as written ("KI/KI"), for the search.
        var mainArtist: String
    }

    /// Words that only say which kind of mix it is, not which one.
    static let generic: Set<String> = [
        "original", "extended", "radio", "club", "mix", "edit", "version", "remaster", "remastered", "single", "album",
        "main", "remix", "rework", "bootleg", "flip", "refix", "re", "rmx", "the", "explicit", "clean", "dirty",
        "mixed", "intro", "orignal",
    ]

    /// Words that make a title's trailing " - ..." or a bracket a mix name ("Levels - Radio Edit",
    /// "(Tiësto Remix)"); a bracket without one is part of the title ("So Easy (To Fall In Love)").
    static let mixWords: Set<String> = [
        "mix", "remix", "edit", "version", "rework", "dub", "remaster", "remastered", "vip", "bootleg", "flip",
        "extended", "radio", "club", "instrumental", "live", "acoustic", "refix", "rmx", "original", "orignal",
        "acapella", "intro",
    ]

    static func song(title: String, artists: [String]) -> Song {
        var t = title
        var versions: [String] = []
        var named: [String] = []
        var credited = artists.flatMap(names)
        // "Levels - Radio Edit", Spotify's way of naming a mix
        if let r = t.ranges(of: /\s+[-–—]\s+/).last {
            let tail = String(t[r.upperBound...])
            if !Set(words(tail)).isDisjoint(with: mixWords) {
                versions.append(tail)
                t = String(t[..<r.lowerBound])
            }
        }
        // "(feat. X)", "[Tiësto Remix]", "(Original Mix)"; other brackets are left out on both sides,
        // as services differ on keeping them ("So Easy (To Fall In Love)" vs "So Easy")
        var rest = ""
        var from = t.startIndex
        for m in t.matches(of: /\(([^()]*)\)|\[([^\[\]]*)\]/) {
            let inner = String(m.output.1 ?? m.output.2 ?? "")
            if let f = inner.firstMatch(of: /^(?i)(feat\.?|ft\.?|featuring|with)\s+/) {
                credited += names(String(inner[f.range.upperBound...]))
            } else if !Set(words(inner)).isDisjoint(with: mixWords) {
                versions.append(inner)
            }
            rest += t[from..<m.range.lowerBound]
            from = m.range.upperBound
        }
        t = rest + t[from...]
        // "Title feat. X"
        if let f = t.firstMatch(of: /(?i)\s(feat\.?|ft\.?|featuring)\s/) {
            credited += names(String(t[f.range.upperBound...]))
            t = String(t[..<f.range.lowerBound])
        }
        var version = Set<String>()
        for v in versions {
            let w = words(v).filter { !generic.contains($0) && Int($0) == nil }
            if !w.isEmpty { named.append(v) }
            version.formUnion(w)
        }
        let core = t.trimmingCharacters(in: .whitespaces)
        var base = normal(core.replacingOccurrences(of: "&", with: " and "))
        if base.hasPrefix("the ") { base.removeFirst(4) }
        return Song(
            base: base, artists: Set(credited), version: version,
            search: ([core] + named).joined(separator: " "),
            mainArtist: artists.first?.trimmingCharacters(in: .whitespaces) ?? "")
    }

    /// One credit's names: "A & B feat. C" -> ["a", "b", "c"]. Both sides are split alike, so a
    /// band with "&" in its name still matches itself.
    static func names(_ credit: String) -> [String] {
        fold(credit).split(
            separator: /\s*(?:,|&|\+|\/|;|\band\b|\bfeat\.?|\bft\.?|\bfeaturing\b|\bvs\.?|\bx\b|\bwith\b)\s*/
        )
        .map { n -> String in
            var x = normal(String(n))
            if x.hasPrefix("the ") { x.removeFirst(4) }
            return x
        }.filter { !$0.isEmpty }
    }

    /// Lower case without accents: "Tiësto" -> "tiesto".
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
    }

    /// Letters and digits only, single-spaced: "Don't Stop (Me)" -> "dont stop me".
    static func normal(_ s: String) -> String {
        var x = fold(s).replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
        x = x.replacing(/[^a-z0-9]+/, with: " ")
        return x.trimmingCharacters(in: .whitespaces)
    }

    static func words(_ s: String) -> [String] { normal(s).split(separator: " ").map(String.init) }

    // ---------------------------------------------------------------- Beatport

    /// Beatport's track search for a track: its main artist and title (with the remix, if any).
    public static func beatportSearch(_ t: ExternalTrack) -> URL {
        beatportSearch(song(title: t.title, artists: t.artists))
    }

    static func beatportSearch(_ s: Song) -> URL {
        let q = [s.mainArtist, s.search].filter { !$0.isEmpty }.joined(separator: " ")
        // RFC 3986 unreserved characters only (CharacterSet.alphanumerics would keep "ë")
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let enc = q.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return URL(string: "https://www.beatport.com/search/tracks?q=\(enc)")!
    }
}
