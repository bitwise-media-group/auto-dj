// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation
import Testing

@testable import AutoDJKit

@Suite struct GridTests {
    /// 120 BPM from -0.5 s (a beat before the file starts, as DJ.Studio's grids begin).
    static let beats = (0..<200).map { Double($0) * 0.5 - 0.5 }

    @Test func beatOfAndTempo() {
        let g = Grid(beats: Self.beats)
        #expect(abs(g.bpm - 120) < 1e-9)
        #expect(g.beatOf(-10) == 1 && g.beatOf(0) == 2 && g.beatOf(0.74) == 3 && g.beatOf(1e6) == 200)
        #expect(g.beatOf(0.25) == 2)  // halfway: the earlier beat
    }

    /// DJ.Studio's first phrase starts on the track's first beat, off the bar grid the others
    /// follow (here 2, then 35, 67, ... with a 36-beat phrase at 99): beat 34 must not count.
    @Test func phrasesIgnoreTheOffGridStart() {
        let g = Grid(beats: Self.beats, phrases: [2, 35, 67, 99, 135, 167])
        #expect(g.anchor == 3 && g.phrases == [35, 67, 99, 135, 167])
        #expect(g.onPhrase(35) && g.onPhrase(51) && g.onPhrase(135) && g.onPhrase(19))
        #expect(!g.onPhrase(34) && !g.onPhrase(2) && !g.onPhrase(36))
        #expect(g.snapPhrase(33, -16, 16) == 35 && g.snapPhrase(136, -16, 16) == 135)
        #expect(Grid(beats: Self.beats).onPhrase(17) && Grid(beats: Self.beats).snapPhrase(5, -3, 3) == 0)
    }
}

@Suite struct DJStudioTests {
    /// A miniature DJ.Studio database: two mixes ("Full Circle" with two saved versions, and
    /// "Full Circle Remix"), a deleted one, a sharded library with a local track, a streaming one
    /// and one whose file has gone, and structures per mix item and per library track.
    static func database() throws -> (String, String) {
        let root = try tempDir()
        let audio = root + "/track.aiff"
        try Data([0]).write(to: URL(fileURLWithPath: audio))
        func put(_ path: String, _ obj: Any) throws {
            let p = (root as NSString).appendingPathComponent(path)
            try FileManager.default.createDirectory(
                atPath: (p as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: obj).write(to: URL(fileURLWithPath: p))
        }
        let mixA = "08713615-f388-4f8c-8597-0a18b1e04cdd"
        let v1 = "7fd76eb4-d617-44bb-8d1d-09c48af0f1ba"
        let v2 = "8391a2c3-0dce-4202-9b0d-9a7c7dc8bc80"
        try put(
            "projects-meta-table/\(mixA)",
            [
                "key": mixA, "name": "Full Circle", "artist": "DJ Deavon", "genre": "Techno", "isDeleted": false,
                "lastModified": "2026-12-24T22:27:21.583Z", "trackCount": 3, "duration": 600.5,
                "exportTitle": "Full Circle (Live)",
                "versions": [["key": v1, "lastModified": 1], ["key": v2, "lastModified": 2]],
            ] as [String: Any])
        try put("projects-table/\(v1)", ["name": "Full Circle", "metaKey": mixA, "mixList": [] as [Any]])
        try put(
            "projects-table/\(v2)",
            [
                "name": "Full Circle", "metaKey": mixA, "lastModified": "2026-12-24T22:27:21.583Z",
                "mixList": [
                    ["key": "\(v2)/item-1", "libraryKey": "rekordbox_1"],
                    ["key": "\(v2)/item-2", "libraryKey": "beatport-sdk_2"],
                    ["key": "\(v2)/item-3", "libraryKey": "file_3"],
                ],
                // transitions, keyed by the outgoing item: 1 -> 2 swaps the bass halfway through
                // 32 beats, 2 -> 3 only crossfades
                "autoEffects": [
                    [
                        "mixTrackKey": "\(v2)/item-1", "duration": 32,
                        "effects": [
                            ["effectName": "AE_CrossFade", "effectParams": ["range": 0.5]],
                            ["effectName": "AE_Bass_Swap", "effectParams": ["effectCenter": 0.5]],
                        ],
                    ],
                    [
                        "mixTrackKey": "\(v2)/item-2", "duration": 16,
                        "effects": [["effectName": "AE_CrossFade", "effectParams": ["range": 0.5]]],
                    ],
                ],
            ] as [String: Any])
        // how the mix plays each item: its beats in mix order (item 1 jumps from 39 to 60) and
        // its mix-in and mix-out cues (type 0; type 5 is another cue)
        func mixMap(_ ixs: [Int]) -> [[String: Any]] {
            ixs.map { ["time": Double($0) * 0.5 - 0.49, "trackBeatIx": $0] }
        }
        try put(
            "mix-data-table/\(v2)/item-1",
            [
                "mixMap": mixMap(Array(0..<40) + Array(60..<100)),
                "cueData": [
                    "systemCuePoints": [["beat": 17, "type": 0], ["beat": 50, "type": 0], ["beat": 8, "type": 5]]
                ],
            ] as [String: Any])
        try put(
            "mix-data-table/\(v2)/item-2",
            [
                "mixMap": mixMap(Array(0..<64)),
                "cueData": ["systemCuePoints": [["beat": 41, "type": 0], ["beat": 9, "type": 0]]],
            ] as [String: Any])
        try put(
            "mix-data-table/\(v2)/item-3",
            ["mixMap": mixMap(Array(0..<20)), "cueData": ["systemCuePoints": [["beat": 1, "type": 0]]]] as [String: Any]
        )
        try put(
            "audio-library-table/51/rekordbox_1",
            [
                "name": audio, "kind": "rekordbox", "isrc": "US83Z2680470",
                "tag": [
                    "title": "The Future (Extended Mix)", "artist": "Berin,  AVISHEK",
                    "genre": "Melodic House & Techno",
                    "label": "NoType Records", "comment": "", "releaseYear": 2026,
                ] as [String: Any],
                "externalRec": ["fileLocationPath": audio],
            ] as [String: Any])
        try put(
            "audio-library-table/0a/beatport-sdk_2",
            [
                "name": "Free Your Mind  (Extended Mix)", "kind": "beatport-sdk",
                "tag": ["artist": "Someone"],
                "externalRec": ["fileLocationPath": "https://www.beatport.com/track/free-your-mind/31228423"],
            ] as [String: Any])
        try put(
            "audio-library-table/7f/file_3",
            [
                "name": "Gone", "kind": "file", "tag": ["title": "Gone", "year": "2019-05-01"],
                "externalRec": ["fileLocationPath": "/nowhere/gone.mp3"],
            ] as [String: Any])
        // the mix item's own grid (a beat before the file starts, and the off-grid first phrase)
        let beats = (-1..<100).map { ["nr": $0, "time": Double($0) * 0.5 + 0.01] }
        try put(
            "track-structures-table/6f/\(v2)/item-1",
            [
                "beatData": beats,
                "phraseData": [["startBeatNr": 0], ["startBeatNr": 33], ["startBeatNr": 65]],
            ] as [String: Any])
        // the library track's grid, used when the mix item has none
        try put(
            "track-structures-table/90/file_3",
            ["beatData": [["nr": 0, "time": 0.0], ["nr": 1, "time": 0.4]], "phraseData": [] as [Any]] as [String: Any])
        try put(
            "track-structures-table/50/file_3/fixed", ["beatData": [] as [Any]] as [String: Any])  // a sub-record
        let mixB = "7d78b25b-b36f-4b37-aaa7-67fd96a30e9a"
        try put(
            "projects-meta-table/\(mixB)",
            [
                "key": mixB, "name": "Full Circle Remix", "lastModified": "2026-12-20T10:00:00Z",
                "versions": [["key": "11111111-2222-3333-4444-555555555555", "lastModified": 1]],
            ] as [String: Any])
        try put(
            "projects-table/11111111-2222-3333-4444-555555555555",
            ["name": "Full Circle Remix", "mixList": [] as [Any]] as [String: Any])
        try put(
            "projects-meta-table/99999999-2222-3333-4444-555555555555",
            [
                "key": "99999999-2222-3333-4444-555555555555", "name": "Old", "isDeleted": true,
                "versions": [["key": v1, "lastModified": 1]],
            ] as [String: Any])
        return (root, audio)
    }

    @Test func listsMixesNewestFirst() throws {
        let (root, _) = try Self.database()
        let ms = try DJStudio.Database(root).mixes()
        #expect(ms.map(\.name) == ["Full Circle", "Full Circle Remix"])
        #expect(ms[0].version == "8391a2c3-0dce-4202-9b0d-9a7c7dc8bc80" && ms[0].trackCount == 3)
        #expect(throws: AutoDJError.self) { try DJStudio.Database(root + "/nothing").mixes() }
    }

    @Test func readsTheCurrentVersion() throws {
        let (root, audio) = try Self.database()
        let db = DJStudio.Database(root)
        let m = try db.mix("full circle")
        #expect(m.id == "08713615-f388-4f8c-8597-0a18b1e04cdd" && m.version == "8391a2c3-0dce-4202-9b0d-9a7c7dc8bc80")
        #expect(m.title == "Full Circle (Live)" && m.artist == "DJ Deavon" && m.tracks.count == 3)
        let t = m.tracks[0]
        #expect(t.no == 1 && t.id == "rekordbox_1")
        #expect(t.path == audio)
        #expect(t.missing == nil)
        #expect(t.tags.title == "The Future (Extended Mix)" && t.tags.artist == "Berin, AVISHEK")
        #expect(t.tags.label == "NoType Records" && t.tags.year == 2026 && t.tags.isrc == "US83Z2680470")
        let g = try #require(t.grid)
        #expect(g.beats.count == 101 && abs(g.beats[0] + 0.49) < 1e-9 && abs(g.bpm - 120) < 1e-6)
        // startBeatNr indexes the beats from 0 (not their nr): 33 is the 34th beat, nr 32
        #expect(g.phrases == [34, 66] && g.onPhrase(34) && !g.onPhrase(35) && abs(g.beats[33] - 16.01) < 1e-9)
        let s = m.tracks[1]
        #expect(s.path == nil && s.missing == "streaming (beatport-sdk)" && s.title == "Free Your Mind (Extended Mix)")
        #expect(s.grid == nil)
        let gone = m.tracks[2]
        #expect(gone.path == nil && gone.missing == "file not found: /nowhere/gone.mp3" && gone.tags.year == 2019)
        #expect(gone.grid?.beats == [0, 0.4])
    }

    /// Each track's plan: the first comes in on its first beat, the others on their mix-in cue;
    /// the transition out starts on the mix-out cue; the bass swap is the transition in's.
    @Test func readsThePlan() throws {
        let (root, _) = try Self.database()
        let m = try DJStudio.Database(root).mix("Full Circle")
        let p1 = try #require(m.tracks[0].plan)
        #expect(p1.enter == 0 && p1.exit == 50 && p1.fadeOut == 32 && p1.swap == nil)
        #expect(p1.beats.count == 80 && p1.numbers[40] == 60)
        #expect(p1.played.count == 2 && abs(p1.played[1].lowerBound - (30 - 0.49)) < 1e-9)  // after the jump
        let p2 = try #require(m.tracks[1].plan)
        #expect(p2.enter == 9 && p2.exit == 41 && p2.fadeOut == 16 && p2.swap == 25)
        let p3 = try #require(m.tracks[2].plan)
        #expect(p3.enter == 1 && p3.exit == nil && p3.swap == 9)  // a crossfade only: its middle
    }

    @Test func resolvesKeysAndLinks() throws {
        let (root, _) = try Self.database()
        let db = DJStudio.Database(root)
        #expect(try db.mix("08713615-F388-4F8C-8597-0A18B1E04CDD").tracks.count == 3)
        #expect(try db.mix("https://dj.studio/mix/08713615-f388-4f8c-8597-0a18b1e04cdd?x=1").name == "Full Circle")
        // an older version by its own key
        let old = try db.mix("7fd76eb4-d617-44bb-8d1d-09c48af0f1ba")
        #expect(
            old.version == "7fd76eb4-d617-44bb-8d1d-09c48af0f1ba" && old.tracks.isEmpty && old.name == "Full Circle")
        #expect(try db.mix("remix").name == "Full Circle Remix")  // a unique part of a name
        #expect(throws: AutoDJError.self) { try db.mix("Circle") }  // two mixes
        #expect(throws: AutoDJError.self) { try db.mix("Old") }  // deleted
    }
}

@Suite struct PlanTests {
    /// Beats 0-3 then 8-11 (a jump), half a second apart.
    static let plan = MixAlign.Plan(
        beats: [0, 0.5, 1, 1.5, 4, 4.5, 5, 5.5], numbers: [0, 1, 2, 3, 8, 9, 10, 11], enter: 1, exit: 5, fadeOut: 2,
        swap: 2)

    @Test func timesThroughAJump() {
        let p = Self.plan
        #expect(p.time(4.5) == 4.25 && p.time(3.5) == 1.75)  // across the jump: that beat's own length
        #expect(p.enterTime == 0.5 && p.exitTime == 4.5 && p.swapTime == 1)
        #expect(p.time(-1) == -0.5 && p.time(8) == 6)  // extrapolated
    }

    @Test func playedStretches() {
        #expect(Self.plan.played == [0.5...2, 4...6])
        var last = Self.plan
        last.exit = nil
        #expect(last.played == [0.5...2, 4...6])
        last.enter = 5
        #expect(last.played == [4.5...6])
    }
}
