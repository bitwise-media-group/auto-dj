// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

extension MixAlign {
    /// How the mix plans to play one track (docs/decisions/0026-albums-from-dj-studio-mixes.md):
    /// which of its beats play, in what order, where it comes in, where the next track comes in
    /// over it, and where its bass takes over. Beats are indexes into `beats`, the track's beats
    /// in the order the mix plays them, so a planned jump is two neighbours whose `numbers`
    /// aren't consecutive.
    ///
    /// None of it depends on the mix's tempo, so it holds for a live recording of the mix as
    /// well as for an export: when the transition out starts, the outgoing track is at beat
    /// `exit` and the incoming one at its `enter`.
    public struct Plan: Sendable, Equatable {
        /// Track seconds of each beat, in the order the mix plays them.
        public var beats: [Double]
        /// Each beat's number in the track (a gap is a jump).
        public var numbers: [Int]
        /// The beat it comes in on, as the transition into it starts (0 for the first track).
        public var enter: Int
        /// The beat the transition out to the next track starts on (nil for the last track).
        public var exit: Int?
        /// The transition out's length, in beats.
        public var fadeOut: Int
        /// The beat (fractional) where it takes over from the previous track, and its file starts:
        /// the transition into it's bass swap, or the middle of one without (on a phrase, or a bar
        /// when short). Nil for the first track, or when the mix doesn't say (the cut is then found
        /// by ear).
        public var swap: Double?

        public init(
            beats: [Double], numbers: [Int]? = nil, enter: Int, exit: Int?, fadeOut: Int, swap: Double?
        ) {
            self.beats = beats
            self.numbers = numbers ?? Array(beats.indices)
            (self.enter, self.exit, self.fadeOut, self.swap) = (enter, exit, fadeOut, swap)
        }

        /// The track second at (fractional) beat k, extrapolated past the ends.
        public func time(_ k: Double) -> Double {
            let n = beats.count
            if n == 0 { return 0 }
            if n == 1 { return beats[0] }
            let i = min(max(Int(k.rounded(.down)), 0), n - 2)
            let f = k - Double(i)
            // within a beat, or across a jump: that beat's own length
            let len = numbers[i + 1] == numbers[i] + 1 ? beats[i + 1] - beats[i] : beatLength(i)
            return beats[i] + f * len
        }

        /// Beat i's length: to the next beat, or the previous beat's across a jump.
        func beatLength(_ i: Int) -> Double {
            if i + 1 < beats.count && numbers[i + 1] == numbers[i] + 1 { return beats[i + 1] - beats[i] }
            if i > 0 { return beats[i] - beats[i - 1] }
            return 0.5
        }

        /// Track seconds where it comes in.
        public var enterTime: Double { time(Double(enter)) }
        /// Track seconds where the next track comes in over it.
        public var exitTime: Double? { exit.map { time(Double($0)) } }
        /// Track seconds where its bass takes over (its file starts there).
        public var swapTime: Double? { swap.map { time($0) } }

        /// The stretches of the track that play (track seconds, in mix order): from `enter`
        /// to the end of the transition out, split at the jumps.
        public var played: [ClosedRange<Double>] {
            guard !beats.isEmpty else { return [] }
            let last = min(beats.count - 1, exit.map { $0 + fadeOut } ?? beats.count - 1)
            let first = min(max(enter, 0), last)
            var out: [ClosedRange<Double>] = []
            var from = first
            for k in first...last where k == last || numbers[k + 1] != numbers[k] + 1 {
                out.append(beats[from]...(beats[k] + beatLength(k)))
                from = k + 1
            }
            return out
        }
    }
}
