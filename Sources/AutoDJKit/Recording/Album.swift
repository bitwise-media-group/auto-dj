// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

/// Turns a recording of a DJ.Studio mix into an album (docs/decisions/0017-split-recordings-by-alignment.md,
/// docs/decisions/0026-albums-from-dj-studio-mixes.md): align the mix's tracks with the recording,
/// review alignment.json, then export one tagged .m4a per track with a cue sheet and tracklist.
public enum Album {
    /// The mix an album is made from.
    public struct Session: Sendable {
        public var mix: DJStudio.Mix

        public init(mix: DJStudio.Mix) { self.mix = mix }

        /// The tags of each track, by id.
        public var tags: [String: Tags] {
            Dictionary(mix.tracks.map { ($0.id, $0.tags) }, uniquingKeysWith: { a, _ in a })
        }

        /// The default output folder: <work>/albums/<mix title>.
        public func defaultOut(_ paths: Paths) -> String {
            (paths.albumsDir as NSString).appendingPathComponent(Text.slug(mix.title))
        }
    }

    /// Reads the mix from DJ.Studio's database.
    public static func load(_ paths: Paths, mix ref: String) throws -> Session {
        Session(mix: try DJStudio.Database(paths).mix(ref))
    }

    /// The existing alignment.json, or a fresh alignment of the mix against the recording
    /// (written to path). A realignment keeps the cuts edited by hand.
    public static func alignment(
        _ paths: Paths, _ s: Session, recording wav: String, path: String, realign: Bool,
        progress: @Sendable (String) -> Void = { _ in }
    ) async throws -> AlignmentFile {
        let old = try AlignmentFile.load(path)
        if let old, !realign {
            if old.recording != wav {
                throw AutoDJError("\(path) aligns \(old.recording), not \(wav): pass --realign or another --out")
            }
            if old.tracks.map(\.id) != s.mix.tracks.map(\.id) {
                throw AutoDJError(
                    "\(path) aligns another version of \"\(old.mix)\" (its tracks changed in DJ.Studio): pass --realign"
                )
            }
            progress("reusing \(path) (--realign to align again)")
            return old
        }
        let audio = try MixExport.probe(wav)
        progress("decoding the recording (\(MixAlign.formatTime(Double(audio.samples) / Double(audio.sampleRate))))")
        let recF = try Features.recordingFrames(featureDir: paths.featureDir, path: wav)
        let files = s.mix.tracks.compactMap(\.path)
        progress("decoding \(files.count) of \(s.mix.tracks.count) tracks (cached in \(paths.featureDir))")
        _ = try await Features.extractMany(files, featureDir: paths.featureDir, workers: 4)
        var inputs: [MixAlign.Input] = []
        for t in s.mix.tracks {
            var frames: Features.Frames?
            var missing = t.missing
            if let fp = t.path {
                do {
                    frames = try Features.frames(featureDir: paths.featureDir, audioPath: fp)
                } catch {
                    missing = "can't decode it: \(error)"
                    progress("  \(t.title): \(error)")
                }
            }
            inputs.append(
                MixAlign.Input(
                    no: t.no, id: t.id, title: t.title, grid: t.grid, frames: frames, missing: missing,
                    plan: t.plan))
        }
        progress("aligning \(inputs.count) tracks")
        var f = AlignmentFile(
            mix: s.mix.name, mixID: s.mix.id, mixVersion: s.mix.version, recording: wav,
            sampleRate: audio.sampleRate, channels: audio.channels, samples: audio.samples,
            tracks: MixAlign.align(
                recF, inputs, sampleRate: audio.sampleRate, samples: audio.samples, progress: progress))
        if let old {
            let n = f.keepEdits(from: old)
            if n > 0 { progress("kept \(n) hand-edited cut(s) from the earlier alignment") }
        }
        try FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try f.save(path)
        return f
    }

    /// The per-track table: cut, status, confidence, title, notes.
    public static func report(_ f: AlignmentFile) -> String {
        var b = "\(f.mix): \(f.tracks.count) tracks, recording \(f.duration)\n\n"
        b += "  \(Text.padLeft("no", 3))  \(Text.padRight("cut", 12))  \(Text.padRight("status", 14))  "
        b += "\(Text.padLeft("conf", 5))  title\n"
        for e in f.tracks {
            var cut = e.cut.isEmpty ? "-" : e.cut
            if !e.cut.isEmpty && e.edited(sampleRate: f.sampleRate) { cut += "*" }
            b += "  \(Text.padLeft(String(e.no), 3))  \(Text.padRight(cut, 12))  \(Text.padRight(e.status, 14))  "
            b += "\(Text.padLeft(String(format: "%.2f", e.confidence), 5))  \(e.title)\n"
            for n in e.notes { b += "  \(Text.padLeft("", 3))  \(Text.padRight("", 12))  ! \(n)\n" }
        }
        b += "\n(* = cut edited by hand)\n"
        return b
    }

    /// What an export writes.
    public struct ExportOptions: Sendable {
        /// The album artist ("" for the mix's artist).
        public var dj: String
        /// The cover, jpg or png.
        public var art: String
        /// Album name ("" for the mix's export title).
        public var album = ""
        /// Release date, yyyy-mm-dd ("" for the recording's date).
        public var date = ""
        /// Keep the silence before the first track and after the last one.
        public var noTrim = false

        public init(dj: String, art: String) {
            self.dj = dj
            self.art = art
        }
    }

    /// The album artist an export uses: the given one, else the mix's artist.
    public static func albumArtist(_ s: Session, _ dj: String) -> String {
        dj.isEmpty ? s.mix.artist : dj
    }

    /// The recording's date (its file's creation date), yyyy-mm-dd.
    public static func recordingDate(_ wav: String) -> String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: wav)
        guard let d = (attrs?[.creationDate] ?? attrs?[.modificationDate]) as? Date else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// Plans the files and, unless only planning, trims the silence, encodes them and writes the
    /// cue sheet and tracklist. Returns the tracks and the sheets written.
    public static func export(
        _ f: AlignmentFile, _ s: Session, recording wav: String, out: String, _ o: ExportOptions?,
        progress: @Sendable (String) -> Void = { _ in }
    ) async throws -> ([MixExport.ExportTrack], [String]) {
        var ts: [MixExport.ExportTrack]
        do {
            ts = try MixExport.plan(f, tags: s.tags, outDir: out)
        } catch {
            throw AutoDJError("alignment.json: \(error)")
        }
        guard let o else { return (ts, []) }
        let dj = albumArtist(s, o.dj)
        if dj.isEmpty { throw AutoDJError("the mix has no artist in DJ.Studio: pass --dj") }
        if !FileManager.default.fileExists(atPath: o.art) { throw AutoDJError("--art: no such file: \(o.art)") }
        if !o.noTrim { try MixExport.trimSilence(f, &ts, recording: wav) }
        let opt = MixExport.Options(
            recording: wav, outDir: out, album: o.album.isEmpty ? s.mix.title : o.album, dj: dj,
            date: o.date.isEmpty ? recordingDate(wav) : o.date, art: o.art)
        progress("encoding \(ts.count) tracks (Apple AAC, 256 kb/s) into \(out)")
        let total = ts.count
        try await MixExport.export(f, ts, opt) { progress("encoded \($0) of \(total)") }
        return (ts, try MixExport.writeSheets(f, ts, opt))
    }
}
