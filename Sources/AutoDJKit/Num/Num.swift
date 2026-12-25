// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

/// The numpy behaviours the features and the alignment were tuned with: linear-interpolation
/// percentiles and the symmetric Hann window.
public enum Num {
    /// np.percentile(a, q) with the default linear method.
    public static func percentile(_ a: [Double], _ q: Double) -> Double {
        let n = a.count
        if n == 0 { return .nan }
        let s = a.sorted()
        let v = Double(n - 1) * (q / 100)
        if v >= Double(n - 1) { return s[n - 1] }
        if v < 0 { return s[0] }
        let lo = v.rounded(.down)
        let i = Int(lo)
        return lerp(s[i], s[i + 1], v - lo)
    }

    /// numpy's _lerp: interpolate from the nearer end so t=1 gives b exactly.
    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        let d = b - a
        if t >= 0.5 { return b - d * (1 - t) }
        return a + d * t
    }

    /// np.hanning(m): the symmetric Hann window.
    public static func hann(_ m: Int) -> [Double] {
        if m < 1 { return [] }
        if m == 1 { return [1] }
        return (0..<m).map { k in
            let n = Double(1 - m + 2 * k)
            return 0.5 + 0.5 * cos(Double.pi * n / Double(m - 1))
        }
    }
}
