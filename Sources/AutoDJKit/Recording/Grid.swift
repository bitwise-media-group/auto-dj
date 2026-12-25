// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

/// A track's beat grid and phrases, as the mix knows them: what the alignment needs to place
/// its probes on the beat and snap each cut to the incoming track's phrase start.
public struct Grid: Sendable, Equatable {
    /// The phrase length in beats.
    public static let phrase = 16

    /// Track seconds of beats 1...n (the first may be negative: a beat before the file starts).
    public var beats: [Double]
    /// The beats (1-based, ascending) where the track's phrases start.
    public var phrases: [Int]
    /// The track's own tempo (the median beat length's).
    public var bpm: Double
    /// Where the 16-beat phrase grid is anchored: the beat (mod 16) most phrases start on.
    public var anchor: Int

    public init(beats: [Double], phrases: [Int] = [], bpm: Double? = nil) {
        self.beats = beats
        let ps = phrases.filter { $0 >= 1 && $0 <= beats.count }.sorted()
        anchor = Self.modalStart(ps)
        // DJ.Studio starts its first "phrase" on the track's first beat, off the bar grid: only
        // phrase starts on the anchor's bar position count (like Rekordbox's on a downbeat)
        let bar = Self.mod(anchor, 4)
        self.phrases = ps.filter { Self.mod($0, 4) == bar }
        self.bpm = bpm ?? Self.medianBPM(beats)
    }

    static func mod(_ a: Int, _ n: Int) -> Int { ((a % n) + n) % n }

    /// The position in a 16-beat phrase (1...16) most of ps start on, the earliest seen on a
    /// tie; 1 without phrases.
    static func modalStart(_ ps: [Int]) -> Int {
        var n: [Int: Int] = [:]
        var order: [Int] = []
        for p in ps {
            let r = mod(p - 1, phrase) + 1
            if n[r] == nil { order.append(r) }
            n[r, default: 0] += 1
        }
        return order.max {
            n[$0]! < n[$1]! || (n[$0]! == n[$1]! && order.firstIndex(of: $0)! > order.firstIndex(of: $1)!)
        }
            ?? 1
    }

    static func medianBPM(_ beats: [Double]) -> Double {
        let d = zip(beats.dropFirst(), beats).map { $0 - $1 }.filter { $0 > 0 }.sorted()
        return d.isEmpty ? 0 : 60 / d[d.count / 2]
    }

    /// The beat (1-based) nearest track second sec, the earlier one on a tie.
    public func beatOf(_ sec: Double) -> Int {
        guard !beats.isEmpty else { return 1 }
        var lo = 0
        var hi = beats.count - 1
        while lo < hi {  // the first beat at or after sec
            let mid = (lo + hi) / 2
            if beats[mid] < sec { lo = mid + 1 } else { hi = mid }
        }
        if lo > 0 && abs(beats[lo - 1] - sec) <= abs(beats[lo] - sec) { lo -= 1 }
        return lo + 1
    }

    /// Whether beat b starts a phrase: one of the track's phrase starts (phrasing can shift
    /// mid-track), or on the 16-beat grid from the anchor.
    public func onPhrase(_ b: Int) -> Bool {
        Self.mod(b - anchor, Self.phrase) == 0 || phrases.contains(b)
    }

    /// The phrase start nearest beat b within [b+lo, b+hi] (the earlier on a tie), or 0.
    public func snapPhrase(_ b: Int, _ lo: Int, _ hi: Int) -> Int {
        var best = 0
        if max(1, b + lo) <= min(beats.count, b + hi) {
            for x in max(1, b + lo)...min(beats.count, b + hi)
            where onPhrase(x) && (best == 0 || abs(x - b) < abs(best - b)) {
                best = x
            }
        }
        return best
    }
}
