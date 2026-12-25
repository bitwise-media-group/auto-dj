// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

@preconcurrency import AVFoundation
import AppKit
import Foundation
import Testing

@testable import AutoDJKit

@Suite struct AlignmentTests {
    @Test func times() throws {
        for s in [0, 1.2344, 59.9996, 3723.456] {
            #expect(abs(try MixAlign.parseTime(MixAlign.formatTime(s)) - s) <= 0.0005)
        }
        #expect(MixAlign.formatTime(3723.456) == "1:02:03.456")
        for bad in ["", "1:61:00", "a", "1:2:3:4", "-3"] {
            #expect(throws: (any Error).self) { try MixAlign.parseTime(bad) }
        }
        #expect(try MixAlign.parseTime("2:03.5") == 123.5)
    }

    @Test func correlatorMatchesDirect() {
        var g = SeededRandom(5)
        let x = (0..<1000).map { _ in g.float() * 2 - 1 }
        var q = (0..<64).map { _ in g.float() * 2 - 1 }
        _ = Signal.normalise(&q)
        let fast = Correlator(x).ncc(q)
        for L in [0, 17, 500, 936] {
            #expect(abs(fast[L] - Signal.pearson(q, Array(x[L..<L + 64]))) < 1e-9, "lag \(L)")
        }
    }

    /// n frames of random features with a 4-beat pulse and a slow arrangement, so every probe
    /// is distinct (seeded).
    func featureTrack(_ seed: UInt64, _ n: Int) -> [[Float]] {
        var rng = SeededRandom(seed)
        var section = 1.0
        return (0..<n).map { i in
            if i % 400 == 0 { section = 0.5 + rng.float() }
            let pulse = i % 20 == 0 ? 1.0 : 0.2
            return (0..<6).map { _ in Float(section * (pulse + 0.5 * rng.float())) }
        }
    }

    func frames(_ rows: [[Float]]) -> Features.Frames { Features.Frames(data: rows.flatMap { $0 }) }

    /// The whole alignment on feature-level tracks: B overlaps A's last 600 frames and takes
    /// over after 300 of them; C was never played.
    @Test func alignFeatures() throws {
        let A = featureTrack(1, 3000)
        let B = featureTrack(2, 3000)
        let C = featureTrack(3, 3000)
        let at = 2400  // B starts at A's frame 2400
        let rec = (0..<(at + B.count)).map { i in
            (0..<6).map { c -> Float in
                var v: Float = 0
                if i < A.count && i < at + 300 { v += A[i][c] }
                if i >= at && (c != 0 || i >= at + 300) { v += B[i - at][c] }  // B's bass only after the swap
                return v
            }
        }
        let inputs = [
            MixAlign.Input(no: 1, id: "a", title: "A", grid: nil, frames: frames(A)),
            MixAlign.Input(no: 2, id: "c", title: "C", grid: nil, frames: frames(C)),
            MixAlign.Input(no: 3, id: "b", title: "B", grid: nil, frames: frames(B)),
        ]
        let es = MixAlign.align(
            frames(rec), inputs, sampleRate: Int(Features.sr), samples: Int64(rec.count * Features.hop))
        #expect(es[0].located && es[1].status == MixAlign.notFoundState && es[2].located)
        let fps = Features.fps
        let fit = try #require(es[2].inFit)
        #expect(abs(fit.offset - Double(at) / fps) <= 0.05 && abs(fit.r - 1) <= 0.002, "B's fit \(fit)")
        #expect(abs(try MixAlign.parseTime(es[2].cut) - Double(at + 300) / fps) <= 0.5)
    }

    // The test set: four songs as 88-bar extended mixes, mixed at a fixed 126 BPM by resampling
    // (the songs are 123-124: every track plays at r != 1). Each transition starts the next track
    // at its beat 1 on the outgoing track's beat 257 and swaps the bass on the incoming beat 65:
    // until then the incoming track plays at half level, after it the outgoing one is gone.
    // Track 2 jumps back 64 beats from beat 209 to beat 145, in its solo middle, and the mix lists
    // a track between 2 and 3 that was never played.
    static let mixBPM = 126.0
    static let gBeat = 257
    static let swapBeat = 65

    /// y played at rate r (linear interpolation: faster and higher, like a turntable).
    static func resample(_ y: Stereo, _ r: Double) -> Stereo {
        let n = Int(Double(y.count - 1) / r)
        var out = Stereo(count: n)
        for i in 0..<n {
            let x = Double(i) * r
            let j = Int(x)
            let f = Float(x - Double(j))
            out.l[i] = y.l[j] + (y.l[j + 1] - y.l[j]) * f
            out.r[i] = y.r[j] + (y.r[j + 1] - y.r[j]) * f
        }
        return out
    }

    /// The rendered set: its inputs, the played tracks, where each starts and swaps in
    /// (recording seconds), their tempo ratios, and the mix's path.
    struct Rendered {
        var inputs: [MixAlign.Input]
        var played: [(song: Synth.Song, audio: Stereo, grid: Grid)]
        var starts: [Double]
        var rates: [Double]
        var swaps: [Double]
        var path: String
    }

    static func renderSet() throws -> Rendered {
        let dir = try tempDir()
        let sr = Synth.sr
        var inputs: [MixAlign.Input] = []
        var played: [(song: Synth.Song, audio: Stereo, grid: Grid)] = []
        for (i, (title, song)) in TestSongs.songs.enumerated() {
            let y = Synth.render(song)
            let path = dir + "/\(i + 1).wav"
            try writeWAV(y, to: path)
            let g = TestSongs.grid(song, frames: y.count)
            inputs.append(
                MixAlign.Input(
                    no: i + 1, id: String(i + 1), title: title, grid: g, frames: try Features.decodeFrames(path)))
            if i != 2 { played.append((song, y, g)) }
        }
        // track 2 plays beats 1-208, then 145 to the end
        func at(_ g: Grid, _ beat: Int) -> Int { Int((g.beats[beat - 1] * sr).rounded()) }
        let g2 = played[1].grid
        let a2 = played[1].audio
        played[1].audio = Stereo(
            l: Array(a2.l[0..<at(g2, 209)] + a2.l[at(g2, 145)...]),
            r: Array(a2.r[0..<at(g2, 209)] + a2.r[at(g2, 145)...]))
        // where each track starts (recording seconds) and its tempo ratio
        var starts: [Double] = [1]
        var rates: [Double] = []
        var swaps: [Double] = []
        for (k, p) in played.enumerated() {
            let r = Self.mixBPM / p.song.bpm
            rates.append(r)
            if k == 0 { continue }
            let a = played[k - 1]
            let loop = k - 1 == 1 ? 64 : 0  // beat 257 of track 2 plays 64 beats later
            let start = starts[k - 1] + a.grid.beats[Self.gBeat - 1 + loop] / rates[k - 1]
            starts.append(start)
            swaps.append(start + p.grid.beats[Self.swapBeat - 1] / r)
        }
        var mix = Stereo(count: 0)
        for (k, p) in played.enumerated() {
            let y = Self.resample(p.audio, rates[k])
            let o = Int(starts[k] * sr)
            if mix.count < o + y.count {
                mix.l += [Float](repeating: 0, count: o + y.count - mix.count)
                mix.r += [Float](repeating: 0, count: o + y.count - mix.r.count)
            }
            let swapIn = k > 0 ? Int(swaps[k - 1] * sr) : 0
            let swapOut = k < swaps.count ? Int(swaps[k] * sr) : Int.max
            for i in 0..<y.count where o + i < swapOut {
                let g: Float = o + i < swapIn ? 0.35 : 0.7
                mix.l[o + i] += y.l[i] * g
                mix.r[o + i] += y.r[i] * g
            }
        }
        let path = dir + "/mix.wav"
        try writeWAV(mix, to: path)
        return Rendered(inputs: inputs, played: played, starts: starts, rates: rates, swaps: swaps, path: path)
    }

    @Test func alignRenderedSet() async throws {
        let set = try Self.renderSet()
        let (played, starts, rates, swaps) = (set.played, set.starts, set.rates, set.swaps)
        let audio = try MixExport.probe(set.path)
        let recF = try Features.decodeFrames(set.path)
        let es = MixAlign.align(recF, set.inputs, sampleRate: audio.sampleRate, samples: audio.samples)
        for (i, e) in es.enumerated() { #expect(e.located == (i != 2), "track \(e.no): \(e.status) \(e.notes)") }
        #expect(es[2].status == MixAlign.notFoundState && !es[2].kept)

        let spb = 60 / Self.mixBPM
        let playedEntries = [es[0], es[1], es[3]]
        for (k, e) in playedEntries.enumerated() {
            // the global fit: where a track comes in under another is ambiguous by whole phrases
            // in these songs (their bars repeat exactly), so the trace's first piece can be a
            // phrase off
            if k != 1, let f = e.fit {
                #expect(
                    abs(f.offset - starts[k]) <= 0.1 && abs(f.r - rates[k]) <= 0.002,
                    "\(e.title): \(f), played from \(starts[k]) at \(rates[k])")
            }
            if k == 0 {
                #expect(e.cut == "0:00:00.000")
                continue
            }
            #expect(
                abs(try MixAlign.parseTime(e.cut) - swaps[k - 1]) <= spb,
                "\(e.title): cut \(e.cut), swap \(swaps[k - 1])")
        }
        // the loop: track 2 ends 64 of its beats later than it started
        let truthOut = starts[1] + 64 * 60 / played[1].song.bpm / rates[1]
        #expect(abs((playedEntries[1].outFit?.offset ?? 0) - truthOut) <= 0.1)
    }

    /// With the mix's plan (as DJ.Studio's reader gives it), each track is searched where the
    /// plan brings it in and cut exactly at its planned bass swap, through track 2's jump.
    @Test func alignRenderedSetWithPlan() async throws {
        var set = try Self.renderSet()
        for i in set.inputs.indices {
            guard let g = set.inputs[i].grid else { continue }
            // track 2 plays beats 1-208, then 145 on, and its exit (beat 257) comes 64 beats later
            let numbers = i == 1 ? Array(0..<208) + Array(144..<g.beats.count) : Array(g.beats.indices)
            let beats = numbers.map { g.beats[$0] }
            let exit = Self.gBeat - 1 + (i == 1 ? 64 : 0)
            set.inputs[i].plan = MixAlign.Plan(
                beats: beats, numbers: numbers, enter: 0, exit: i == set.inputs.count - 1 ? nil : exit, fadeOut: 64,
                swap: i == 0 ? nil : Double(Self.swapBeat - 1))
        }
        let audio = try MixExport.probe(set.path)
        let recF = try Features.decodeFrames(set.path)
        let es = MixAlign.align(recF, set.inputs, sampleRate: audio.sampleRate, samples: audio.samples)
        for (i, e) in es.enumerated() { #expect(e.located == (i != 2), "track \(e.no): \(e.status) \(e.notes)") }
        let playedEntries = [es[0], es[1], es[3]]
        #expect(playedEntries[0].cut == "0:00:00.000")
        for k in 1..<playedEntries.count {
            let e = playedEntries[k]
            #expect(
                abs(try MixAlign.parseTime(e.cut) - set.swaps[k - 1]) <= 0.02,
                "\(e.title): cut \(e.cut), planned swap \(set.swaps[k - 1])")
        }
    }

    @Test func alignmentFileKeepsEdits() throws {
        var e1 = MixAlign.Entry(no: 1, id: "a", title: "A")
        e1.status = MixAlign.ok
        e1.cut = "0:00:00.000"
        var e2 = MixAlign.Entry(no: 2, id: "b", title: "B")
        e2.status = MixAlign.ok
        e2.cutSample = 441_000
        e2.cut = MixAlign.formatTime(10)
        var f = AlignmentFile(
            mix: "M", mixID: "m", mixVersion: "v", recording: "/r.wav", sampleRate: 44100, channels: 2,
            samples: 44100 * 60, tracks: [e1, e2])
        #expect(!f.tracks[1].edited(sampleRate: 44100))
        f.tracks[1].cut = "0:00:12.000"  // edited by hand
        #expect(f.tracks[1].edited(sampleRate: 44100))
        #expect(try f.segments().map(\.start) == [0, 529_200])
        let p = try tempDir() + "/alignment.json"
        try f.save(p)
        let back = try #require(try AlignmentFile.load(p))
        var fresh = back
        fresh.tracks[1].cut = MixAlign.formatTime(10)
        #expect(fresh.keepEdits(from: back) == 1 && fresh.tracks[1].cut == "0:00:12.000")
        f.tracks[1].cut = "0:00:00.000"  // not after track 1's
        #expect(throws: AutoDJError.self) { try f.segments() }
    }
}

@Suite struct ExportTests {
    /// A 64x64 red PNG.
    func png(_ path: String) throws {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<64 { for y in 0..<64 { rep.setColor(.red, atX: x, y: y) } }
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Cuts 30 s of audio into three files: each plays exactly its samples, they carry the tags
    /// and the cover, and the cue sheet indexes the cuts.
    @Test func export() async throws {
        let dir = try tempDir()
        let rec = dir + "/REC001.WAV"
        let art = dir + "/cover.png"
        try writeWAV(tone(330, 30), to: rec)
        try png(art)
        let a = try MixExport.probe(rec)
        #expect(a == MixExport.Audio(sampleRate: 44100, channels: 2, samples: 30 * 44100))
        let sr = a.sampleRate
        func entry(_ no: Int, _ id: String, _ title: String, _ status: String, at s: Double?) -> MixAlign.Entry {
            var e = MixAlign.Entry(no: no, id: id, title: title)
            e.status = status
            if let s {
                e.cutSample = Int64(s * Double(sr))
                e.cut = MixAlign.formatTime(Double(e.cutSample) / Double(sr))
            }
            return e
        }
        var e4 = entry(4, "13", "Three/Four", MixAlign.noAudio, at: nil)
        e4.cut = "0:00:21.250"
        let f = AlignmentFile(
            mix: "M", mixID: "m", mixVersion: "v", recording: rec, sampleRate: sr, channels: 2, samples: a.samples,
            tracks: [
                entry(1, "10", "One", MixAlign.ok, at: 0), entry(2, "11", "Gone", MixAlign.notFoundState, at: nil),
                entry(3, "12", "Two", MixAlign.ok, at: 10.5), e4,
            ])
        var t10 = Tags()
        (t10.title, t10.artist, t10.composer, t10.genre, t10.label, t10.comment) =
            ("One (Original Mix)", "Oxia", "Giorgio Moroder", "Techno", "Kompakt", "8A")
        var t12 = Tags()
        (t12.title, t12.artist) = ("Two", "Two  Artists")
        let tags = ["10": t10, "12": t12]
        let opt = MixExport.Options(
            recording: rec, outDir: dir + "/out", album: "Live at Dene Lodge", dj: "DJ Deavon", date: "2026-11-07",
            art: art)
        let ts = try MixExport.plan(f, tags: tags, outDir: opt.outDir)
        #expect(ts.count == 3 && ts[2].start == 21250 * Int64(sr) / 1000 && ts[1].end == ts[2].start)
        #expect(
            ts.map { ($0.file as NSString).lastPathComponent } == [
                "01 - Oxia - One (Original Mix).m4a", "02 - Two Artists - Two.m4a",
                "03 - Unknown Artist - Three_Four.m4a",
            ])
        try await MixExport.export(f, ts, opt)  // checks every file plays exactly its samples
        for (i, t) in ts.enumerated() {
            let md = try await AVURLAsset(url: URL(fileURLWithPath: t.file)).load(.metadata)
            func value(_ id: AVMetadataIdentifier) async throws -> String? {
                guard let item = AVMetadataItem.metadataItems(from: md, filteredByIdentifier: id).first else {
                    return nil
                }
                return try await item.load(.stringValue)
            }
            #expect(try await value(.iTunesMetadataAlbumArtist) == "DJ Deavon")
            #expect(try await value(.iTunesMetadataAlbum) == "Live at Dene Lodge")
            #expect(!AVMetadataItem.metadataItems(from: md, filteredByIdentifier: .iTunesMetadataCoverArt).isEmpty)
            let trkn = AVMetadataItem.metadataItems(from: md, filteredByIdentifier: .iTunesMetadataTrackNumber).first
            let data = try await trkn?.load(.dataValue)
            #expect(data.map { Int($0[3]) } == i + 1 && data.map { Int($0[5]) } == 3)
            if i == 0 {
                #expect(try await value(.iTunesMetadataComposer) == "Giorgio Moroder")
                #expect(try await value(.iTunesMetadataArtist) == "Oxia")
                #expect(try await value(.iTunesMetadataSongName) == "One (Original Mix)")
                #expect(try await value(.iTunesMetadataGrouping) == "Kompakt")
                #expect(try await value(.iTunesMetadataUserComment) == "8A")
            }
        }
        let paths = try MixExport.writeSheets(f, ts, opt)
        let cue = try String(contentsOfFile: paths[0], encoding: .utf8)
        for want in [
            "FILE \"REC001.WAV\" WAVE", "INDEX 01 00:10:37", "INDEX 01 00:21:18", "PERFORMER \"DJ Deavon\"",
            "SONGWRITER \"Giorgio Moroder\"",
        ] {
            #expect(cue.contains(want), "\(want)")
        }
        let tl = try String(contentsOfFile: paths[1], encoding: .utf8)
        #expect(tl.hasPrefix("0:00:00  Oxia – One (Original Mix)\n0:00:10  Two Artists – Two\n"))
    }

    @Test func cueTime() {
        #expect(MixExport.cueTime(Int64(6000.5 * 44100), 44100) == "100:00:37")
    }

    /// 1.5 s of silence, 10 s of tone, 2 s of silence: the first track starts 10 ms before the
    /// tone and the last ends where it stops; the cut between them stays.
    @Test func trimSilence() throws {
        let dir = try tempDir()
        let rec = dir + "/rec.wav"
        try writeWAV(tone(440, 10, sampleRate: 48000, before: 1.5, after: 2), to: rec, sampleRate: 48000)
        let a = try MixExport.probe(rec)
        let sr = Int64(a.sampleRate)
        var e1 = MixAlign.Entry(no: 1, id: "1", title: "")
        e1.status = MixAlign.ok
        e1.cut = "0:00:00.000"
        var e2 = MixAlign.Entry(no: 2, id: "2", title: "")
        e2.status = MixAlign.ok
        e2.cutSample = 6 * sr
        e2.cut = MixAlign.formatTime(6)
        let f = AlignmentFile(
            mix: "", mixID: "", mixVersion: "", recording: rec, sampleRate: a.sampleRate, channels: a.channels,
            samples: a.samples, tracks: [e1, e2])
        var ts = try MixExport.plan(f, tags: [:], outDir: dir)
        try MixExport.trimSilence(f, &ts, recording: rec)
        func near(_ got: Int64, _ want: Double) -> Bool { abs(Double(got) / Double(sr) - want) < 0.005 }
        #expect(near(ts[0].start, 1.49) && ts[0].end == 6 * sr && ts[1].start == 6 * sr && near(ts[1].end, 11.5))
    }
}
