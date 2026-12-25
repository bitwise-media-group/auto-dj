// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

@testable import AutoDJKit

/// Four of the old demo set's original songs, for the alignment tests.
enum TestSongs {
    static let am9: [Double] = [57, 60, 64, 67, 71]
    static let am7: [Double] = [57, 60, 64, 67]
    static let fmaj9: [Double] = [53, 57, 60, 64, 67]
    static let fmaj7: [Double] = [53, 57, 60, 64]
    static let cmaj7: [Double] = [55, 60, 64, 67, 71]
    static let em7: [Double] = [55, 59, 62, 64, 67]
    static let dm9: [Double] = [53, 57, 60, 62, 64]
    static let g6: [Double] = [55, 59, 62, 64, 67]
    static let gmaj: [Double] = [55, 59, 62, 67]
    static let cmaj7b: [Double] = [55, 60, 64, 71]
    static func ch(_ root: Double, _ notes: [Double]) -> Synth.Chord { Synth.Chord(root: root, notes: notes) }
    static let progDeep = [ch(33, am9), ch(29, fmaj9), ch(36, cmaj7), ch(28, em7)]  // i9 VI9 III7 v7
    static let progWalk = [ch(33, am7), ch(38, dm9), ch(31, g6), ch(36, cmaj7b)]  // i7 iv9 VII6 III7
    static let progLift = [ch(33, am9), ch(31, g6), ch(29, fmaj7), ch(31, gmaj)]  // i9 VII6 VI7 VII
    static let progHold = [ch(33, am7), ch(33, am9), ch(38, dm9), ch(28, em7)]  // i7 i9 iv9 v7
    static func hit(_ step: Double, _ interval: Double, _ len: Double, _ gain: Double) -> Synth.Hit {
        Synth.Hit(step: step, interval: interval, len: len, gain: gain)
    }

    static func note(_ step: Double, _ midi: Double, _ len: Double) -> Synth.Note {
        Synth.Note(step: step, midi: midi, len: len)
    }

    /// The first track's hand-written lead (A minor).
    static let lowSun = [
        note(0, 76, 2), note(3, 79, 1), note(4, 81, 3), note(8, 79, 2), note(11, 76, 1), note(12, 74, 4),
        note(16, 72, 2), note(19, 74, 1), note(20, 76, 3), note(24, 72, 2), note(27, 69, 1), note(28, 72, 4),
        note(32, 76, 2), note(35, 79, 1), note(36, 83, 3), note(40, 81, 2), note(43, 79, 1), note(44, 76, 4),
        note(48, 74, 2), note(51, 76, 1), note(52, 79, 3), note(56, 76, 4), note(60, 74, 2), note(62, 71, 2),
    ]

    /// A lead note as an index into the bar's chord voicing (sorted low to high; past the top
    /// it wraps an octave up), played an octave above the chord.
    typealias Tone = (step: Double, idx: Double, len: Double)

    static let motifCall: [Tone] = [(0, 4, 3), (3, 3, 1), (6, 2, 2), (10, 4, 2), (14, 3, 2)]
    static let motifLong: [Tone] = [(0, 4, 6), (8, 3, 4), (12, 2, 4)]
    static let motifPluck: [Tone] = [(0, 2, 1), (3, 4, 1), (6, 3, 1), (8, 2, 1), (11, 4, 1), (14, 3, 2)]

    /// Spells a per-bar motif over a progression.
    static func toneLead(_ prog: [Synth.Chord], _ motif: [Tone]) -> [Synth.Note] {
        prog.enumerated().flatMap { bar, c in
            let ns = c.notes.sorted()
            return motif.map { m in
                let i = Int(m.idx)
                return note(Double(bar * 16) + m.step, ns[i % ns.count] + 12 * Double(i / ns.count) + 12, m.len)
            }
        }
    }

    static let bassOffbeat = [
        hit(2, 0, 1.6, 0.55), hit(6, 0, 1.6, 0.55), hit(10, 0, 1.6, 0.55), hit(14, 12, 1.6, 0.55), hit(7, 7, 0.8, 0.35),
    ]
    static let bassRolling = [
        hit(2, 0, 0.9, 0.5), hit(3, 12, 0.9, 0.4), hit(6, 0, 0.9, 0.5), hit(7, 12, 0.9, 0.4),
        hit(10, 0, 0.9, 0.5), hit(11, 12, 0.9, 0.4), hit(14, 0, 0.9, 0.5), hit(15, 7, 0.9, 0.4),
    ]
    static let bassSync = [
        hit(3, 0, 2, 0.55), hit(6, 0, 1.5, 0.5), hit(10, 0, 2, 0.55), hit(13, 7, 1, 0.4), hit(14, 12, 1.5, 0.45),
    ]
    static let bassLong = [hit(2, 0, 3, 0.55), hit(6, 0, 3, 0.55), hit(10, 7, 3, 0.5), hit(14, 0, 1.6, 0.55)]

    static let stabsDeep: [Double] = [0, 3, 6, 10, 13]
    static let stabsOrgan: [Double] = [2, 6, 10, 14]
    static let stabsDotted: [Double] = [0, 6, 12]

    /// The shift from A minor to the key's tonic, kept within -6..+5 semitones.
    static func transpose(_ tonic: Int) -> Double { Double((tonic - 9 + 18) % 12 - 6) }

    static func song(
        _ bpm: Double, _ tonic: Int, _ seed: UInt64, _ prog: [Synth.Chord], _ lead: [Synth.Note], _ bass: [Synth.Hit],
        _ stabs: [Double], cut: Double = 0, _ layout: Synth.Layout
    ) -> Synth.Song {
        Synth.Song(
            bpm: bpm, transpose: transpose(tonic), seed: seed, prog: prog, lead: lead, bass: bass, stabs: stabs,
            stabCut: cut, layout: layout)
    }

    static let layout = Synth.Layout(intro: 8, groove: 16, main: 24, breakdown: 8, drop: 24, outro: 8)

    /// (title, song), all on `layout`: 88 bars.
    static let songs: [(String, Synth.Song)] = [
        ("Low Sun", song(124, 9, 1, progDeep, lowSun, bassOffbeat, stabsDeep, layout)),
        (
            "Glasshouse",
            song(124, 9, 2, progWalk, toneLead(progWalk, motifCall), bassRolling, stabsOrgan, cut: 2200, layout)
        ),
        ("Copper Wire", song(124, 4, 4, progHold, toneLead(progHold, motifLong), bassLong, stabsDotted, layout)),
        (
            "Night Bus",
            song(123, 4, 3, progLift, toneLead(progLift, motifPluck), bassSync, stabsDeep, cut: 1500, layout)
        ),
    ]

    /// The grid the synthesiser plays: a beat every 60/bpm s from 0, a phrase every 16 bars.
    static func grid(_ s: Synth.Song, frames: Int) -> Grid {
        let nb = Int(Double(frames) / Synth.sr * s.bpm / 60)
        return Grid(
            beats: (0..<nb).map { Double($0) * 60 / s.bpm }, phrases: Array(stride(from: 1, through: nb, by: 64)),
            bpm: s.bpm)
    }
}
