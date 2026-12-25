// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

/// Reads mixes from DJ.Studio's local database (docs/decisions/0026-albums-from-dj-studio-mixes.md).
///
/// DJ.Studio keeps one JSON file per record under <root>/Database/<table>/, some tables sharded
/// into two-character folders (<table>/<shard>/<key>). A mix is a `projects-meta-table` record
/// listing its saved versions; a version (`projects-table`) lists its tracks in order
/// (`mixList`: a mix item key and a library key each). A library record (`audio-library-table`)
/// has the file and its tags; a structure record (`track-structures-table`) the beat grid and
/// phrases, keyed by the mix item (as edited in that mix) or else by the library track. How the
/// mix plays each track is its mix item's record (`mix-data-table/<version>/<item>`: `mixMap`,
/// the track's beats in the order the mix plays them, and its mix-in and mix-out cues) and the
/// version's transitions (`autoEffects`, keyed by the outgoing mix item: length in beats and
/// effects, the bass swap at `effectCenter`; a transition without one takes over in its middle).
///
/// Only reads: DJ.Studio may stay open.
public enum DJStudio {
    /// One mix, as listed.
    public struct Summary: Sendable, Equatable, Identifiable {
        /// The mix's key (it stays the same across versions).
        public var id: String
        public var name: String
        public var artist: String
        public var genre: String
        public var trackCount: Int
        /// Seconds.
        public var duration: Double
        public var lastModified: Date?
        /// The current version's key.
        public var version: String
        public var isMashup: Bool
    }

    /// One track of a mix.
    public struct Track: Sendable, Equatable {
        /// Its position in the mix (1-based).
        public var no: Int
        /// DJ.Studio's library key for the track.
        public var id: String
        /// The mix item's key.
        public var itemKey: String
        public var tags: Tags
        /// The audio file, nil when it isn't on this machine (`missing` says why).
        public var path: String?
        public var missing: String?
        /// The beat grid and phrases (nil when DJ.Studio has no structure for it).
        public var grid: Grid?
        /// How the mix plays it (nil when DJ.Studio has no mix data for it).
        public var plan: MixAlign.Plan?

        /// The title for reports: the tag's, else the library record's name.
        public var title: String { tags.title }
    }

    /// One version of a mix, with its tracks.
    public struct Mix: Sendable, Equatable {
        /// The mix's key.
        public var id: String
        /// The version's key.
        public var version: String
        public var name: String
        /// The title DJ.Studio exports the mix under (its name when unset).
        public var title: String
        public var artist: String
        public var genre: String
        public var lastModified: Date?
        public var tracks: [Track]
    }

    /// DJ.Studio's database folder.
    public struct Database: Sendable {
        public var root: String

        public init(_ root: String) { self.root = root }

        public init(_ paths: Paths) { root = paths.studioDB }

        /// The mixes and mashups, most recently changed first (deleted ones left out).
        public func mixes() throws -> [Summary] {
            let dir = path("projects-meta-table")
            guard Self.isDir(dir) else {
                throw AutoDJError("\(root): not DJ.Studio's database (no projects-meta-table); see --studio-dir")
            }
            var out: [Summary] = []
            for key in try FileManager.default.contentsOfDirectory(atPath: dir) where !key.hasPrefix(".") {
                guard let m = try? meta(key), m.isDeleted != true, let v = currentVersion(m) else { continue }
                out.append(
                    Summary(
                        id: m.key, name: m.name ?? "", artist: m.artist ?? "", genre: m.genre ?? "",
                        trackCount: m.trackCount ?? 0, duration: m.duration ?? 0,
                        lastModified: Self.date(m.lastModified), version: v, isMashup: m.isMashup ?? false))
            }
            return out.sorted { ($0.lastModified ?? .distantPast) > ($1.lastModified ?? .distantPast) }
        }

        /// The mix ref names, at its current version: a mix key, a version key, a link or text
        /// holding either, or the mix's name (exactly, ignoring case; else a unique part of it).
        public func mix(_ ref: String) throws -> Mix {
            let r = ref.trimmingCharacters(in: .whitespacesAndNewlines)
            if let id = Self.uuid(in: r) {
                if let m = try? meta(id), let v = currentVersion(m) { return try load(version: v, meta: m) }
                if Self.isFile(path("projects-table", id)) { return try load(version: id, meta: nil) }
            }
            let all = try mixes()
            var hits = all.filter { $0.name.caseInsensitiveCompare(r) == .orderedSame }
            if hits.isEmpty { hits = all.filter { $0.name.localizedCaseInsensitiveContains(r) } }
            guard let first = hits.first else {
                throw AutoDJError("no DJ.Studio mix named \"\(r)\" (auto-dj mixes lists them)")
            }
            if hits.count > 1 {
                let names = hits.map { "  \($0.name)  (\($0.id))" }.joined(separator: "\n")
                throw AutoDJError("\"\(r)\" names \(hits.count) mixes; pass one's key:\n\(names)")
            }
            return try load(version: first.version, meta: try meta(first.id))
        }

        // ------------------------------------------------------------ records

        func load(version: String, meta m: MetaJSON?) throws -> Mix {
            let p: ProjectJSON = try read(path("projects-table", version))
            let m = m ?? p.metaKey.flatMap { try? meta($0) }
            let items = p.mixList ?? []
            var tracks: [Track] = []
            for (i, item) in items.enumerated() {
                tracks.append(track(i + 1, item))
            }
            let plans = Self.plans(items.map { mixData($0.key) }, items.map(\.key), p.autoEffects ?? [])
            for i in tracks.indices { tracks[i].plan = plans[i] }
            let name = m?.name ?? p.name ?? ""
            let title = m?.exportTitle.flatMap { $0.isEmpty ? nil : $0 } ?? name
            return Mix(
                id: m?.key ?? p.metaKey ?? version, version: version, name: name, title: title,
                artist: m?.artist ?? p.artist ?? "", genre: m?.genre ?? p.genre ?? "",
                lastModified: Self.date(p.lastModified ?? m?.lastModified), tracks: tracks)
        }

        func track(_ no: Int, _ item: ItemJSON) -> Track {
            let lib: LibraryJSON? = sharded("audio-library-table", item.libraryKey).flatMap { try? read($0) }
            var t = Track(no: no, id: item.libraryKey, itemKey: item.key, tags: Tags())
            let tag = lib?.tag
            let name = lib?.name ?? ""
            t.tags.title = Self.clean(tag?.title?.value ?? "")
            if t.tags.title.isEmpty { t.tags.title = name.hasPrefix("/") ? "" : Self.clean(name) }
            t.tags.artist = Self.clean(tag?.artist?.value ?? "")
            t.tags.genre = Self.clean(tag?.genre?.value ?? "")
            t.tags.label = Self.clean(tag?.label?.value ?? "")
            t.tags.comment = Self.clean(tag?.comment?.value ?? "")
            t.tags.year = Int(tag?.releaseYear?.value ?? "") ?? Int((tag?.year?.value ?? "").prefix(4)) ?? 0
            t.tags.isrc = Self.clean(lib?.isrc ?? "")
            let candidates = [lib?.externalRec?.fileLocationPath, lib?.externalRec?.lastKnownFilePath, name]
                .compactMap { $0 }.filter { $0.hasPrefix("/") }
            t.path = candidates.first { FileManager.default.fileExists(atPath: $0) }
            if t.path == nil {
                if lib == nil {
                    t.missing = "not in DJ.Studio's library"
                } else if let c = candidates.first {
                    t.missing = "file not found: \(c)"
                } else {
                    t.missing = "streaming (\(lib?.kind ?? "no file"))"
                }
            }
            t.grid = grid(item.key) ?? grid(item.libraryKey)
            return t
        }

        /// A mix item's mix data, nil when it has none.
        func mixData(_ itemKey: String) -> MixDataJSON? {
            let p = path("mix-data-table", itemKey)
            return Self.isFile(p) ? try? read(p) : nil
        }

        /// Each track's plan from its mix data and the transitions (keyed by the outgoing mix
        /// item): it comes in on its mix-in cue (the first track on its first beat) as the
        /// transition into it starts, and the transition out starts on its mix-out cue. Cue beats
        /// index `mixMap`, as DJ.Studio's own transitions read them.
        static func plans(_ data: [MixDataJSON?], _ keys: [String], _ effects: [EffectJSON]) -> [MixAlign.Plan?] {
            // where in each transition the incoming track takes over: its bass swap, else (a
            // crossfade, a bass fade) its middle, rounded down to a phrase (16 beats from where
            // the incoming track comes in, which DJ.Studio puts on a phrase), or a bar when short
            var fades: [String: (beats: Int, swap: Double)] = [:]
            for e in effects {
                guard let k = e.mixTrackKey, e.isDisabled != true else { continue }
                let beats = Int((e.duration ?? 0).rounded())
                let swap = (e.effects ?? []).first { ($0.effectName ?? "").hasPrefix("AE_Bass_Swap") }
                let step = beats >= 2 * Grid.phrase ? Grid.phrase : 4
                let middle = Double(beats / 2 / step * step)
                fades[k] = (beats, swap.map { ($0.effectParams?.effectCenter ?? 0.5) * Double(beats) } ?? middle)
            }
            return data.indices.map { i -> MixAlign.Plan? in
                guard let d = data[i], let map = d.mixMap, map.count >= 2 else { return nil }
                let cues = (d.cueData?.systemCuePoints ?? []).filter { $0.type == 0 }.map { Int($0.beat.rounded()) }
                    .sorted()
                let last = i == data.count - 1
                guard i == 0 || !cues.isEmpty, last || cues.count >= 2 else { return nil }
                let enter = i == 0 ? 0 : cues[0]
                let out = fades[keys[i]]
                // no transition into it (a hard cut): it takes over as it comes in
                let swap: Double? = i == 0 ? nil : Double(enter) + (fades[keys[i - 1]]?.swap ?? 0)
                return MixAlign.Plan(
                    beats: map.map(\.time), numbers: map.map(\.trackBeatIx), enter: enter,
                    exit: last ? nil : cues[cues.count - 1], fadeOut: last ? 0 : out?.beats ?? 0, swap: swap)
            }
        }

        /// The beat grid and phrases of a structure record.
        func grid(_ key: String) -> Grid? {
            guard let p = sharded("track-structures-table", key), let s: StructureJSON = try? read(p),
                let bd = s.beatData, bd.count >= 2
            else { return nil }
            // a phrase's startBeatNr indexes the beats in order (from 0, like mixMap and the cues),
            // not their nr: the first beat is often nr -1, a beat before the file starts
            let beats = bd.sorted { $0.nr < $1.nr }
            let phrases = (s.phraseData ?? []).map { $0.startBeatNr + 1 }
            return Grid(beats: beats.map(\.time), phrases: phrases)
        }

        func meta(_ key: String) throws -> MetaJSON { try read(path("projects-meta-table", key)) }

        /// The newest saved version that is on disk.
        func currentVersion(_ m: MetaJSON) -> String? {
            let vs = (m.versions ?? []).enumerated().sorted {
                ($0.element.lastModified ?? 0, $0.offset) < ($1.element.lastModified ?? 0, $1.offset)
            }
            return vs.reversed().map(\.element.key).first { Self.isFile(path("projects-table", $0)) }
        }

        func path(_ parts: String...) -> String {
            parts.reduce(root) { ($0 as NSString).appendingPathComponent($1) }
        }

        /// A record of a table that may be sharded: <table>/<key>, else <table>/<shard>/<key>.
        func sharded(_ table: String, _ key: String) -> String? {
            let direct = path(table, key)
            if Self.isFile(direct) { return direct }
            let dir = path(table)
            for shard in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where shard.count <= 2 {
                let p = path(table, shard, key)
                if Self.isFile(p) { return p }
            }
            return nil
        }

        func read<T: Decodable>(_ p: String) throws -> T {
            guard let data = FileManager.default.contents(atPath: p) else {
                throw AutoDJError("\(p): can't read it")
            }
            do {
                return try JSONDecoder().decode(T.self, from: data)
            } catch {
                throw AutoDJError("\(p): not a DJ.Studio record DJ.Studio's version is known to write (\(error))")
            }
        }

        // ------------------------------------------------------------ helpers

        static func isFile(_ p: String) -> Bool {
            var d: ObjCBool = false
            return FileManager.default.fileExists(atPath: p, isDirectory: &d) && !d.boolValue
        }

        static func isDir(_ p: String) -> Bool {
            var d: ObjCBool = false
            return FileManager.default.fileExists(atPath: p, isDirectory: &d) && d.boolValue
        }

        /// White space runs collapsed.
        static func clean(_ s: String) -> String {
            s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        }

        /// The first UUID in s (a key, or a link holding one), lower-cased.
        static func uuid(in s: String) -> String? {
            guard
                let r = s.range(
                    of: "[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}",
                    options: .regularExpression)
            else { return nil }
            return s[r].lowercased()
        }

        static func date(_ s: String?) -> Date? {
            guard let s else { return nil }
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = f.date(from: s) { return d }
            f.formatOptions = [.withInternetDateTime]
            return f.date(from: s)
        }
    }

    // ---------------------------------------------------------------- the records' JSON

    /// A JSON value read as text whatever its type (DJ.Studio writes years as strings or numbers).
    struct Loose: Decodable {
        var value: String

        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let s = try? c.decode(String.self) {
                value = s
            } else if let i = try? c.decode(Int.self) {
                value = String(i)
            } else if let x = try? c.decode(Double.self) {
                value = String(x)
            } else {
                value = ""
            }
        }
    }

    struct MetaJSON: Decodable {
        var key: String
        var name: String?
        var artist: String?
        var genre: String?
        var versions: [VersionJSON]?
        var isDeleted: Bool?
        var isMashup: Bool?
        var lastModified: String?
        var trackCount: Int?
        var duration: Double?
        var exportTitle: String?
    }

    struct VersionJSON: Decodable {
        var key: String
        var lastModified: Double?
    }

    struct ProjectJSON: Decodable {
        var name: String?
        var artist: String?
        var genre: String?
        var metaKey: String?
        var lastModified: String?
        var mixList: [ItemJSON]?
        var autoEffects: [EffectJSON]?
    }

    /// A transition, keyed by its outgoing mix item.
    struct EffectJSON: Decodable {
        var mixTrackKey: String?
        /// Beats.
        var duration: Double?
        var isDisabled: Bool?
        var effects: [EffectItemJSON]?
    }

    struct EffectItemJSON: Decodable {
        var effectName: String?
        var effectParams: EffectParamsJSON?
    }

    struct EffectParamsJSON: Decodable {
        /// Where in the transition (0...1) the effect is centred.
        var effectCenter: Double?
    }

    struct MixDataJSON: Decodable {
        var mixMap: [MapJSON]?
        var cueData: CueDataJSON?
    }

    struct MapJSON: Decodable {
        var time: Double
        var trackBeatIx: Int
    }

    struct CueDataJSON: Decodable {
        var systemCuePoints: [CueJSON]?
    }

    struct CueJSON: Decodable {
        var beat: Double
        /// 0: the mix-in and mix-out cues.
        var type: Int
    }

    struct ItemJSON: Decodable {
        var key: String
        var libraryKey: String
    }

    struct LibraryJSON: Decodable {
        var name: String?
        var kind: String?
        var isrc: String?
        var tag: TagJSON?
        var externalRec: ExternalJSON?
    }

    struct TagJSON: Decodable {
        var title, artist, genre, label, comment, releaseYear, year: Loose?
    }

    struct ExternalJSON: Decodable {
        var fileLocationPath: String?
        var lastKnownFilePath: String?
    }

    struct StructureJSON: Decodable {
        var beatData: [BeatJSON]?
        var phraseData: [PhraseJSON]?
    }

    struct BeatJSON: Decodable {
        var nr: Int
        var time: Double
    }

    struct PhraseJSON: Decodable {
        var startBeatNr: Int
    }
}

/// A track's metadata, as the album's files carry them.
public struct Tags: Sendable, Codable, Equatable {
    public var title = ""
    public var artist = ""
    public var composer = ""
    public var genre = ""
    public var label = ""
    public var comment = ""
    public var year = 0
    public var isrc = ""

    public init() {}
}
