// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

@preconcurrency import AVFoundation
import Foundation

@testable import AutoDJKit

/// A fresh temporary folder.
func tempDir() throws -> String { try makeTempDir("auto-dj-test-") }

/// Stereo float32 audio, one array per channel.
struct Stereo: Sendable, Equatable {
    var l: [Float]
    var r: [Float]

    init(l: [Float], r: [Float]) {
        self.l = l
        self.r = r
    }

    init(count: Int) {
        l = [Float](repeating: 0, count: count)
        r = l
    }

    var count: Int { l.count }
}

/// Writes stereo audio as 16-bit WAV.
func writeWAV(_ y: Stereo, to path: String, sampleRate: Double = 44100) throws {
    let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
    ]
    let f = try AVAudioFile(
        forWriting: URL(fileURLWithPath: path), settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    var i = 0
    while i < y.count {
        let k = min(1 << 16, y.count - i)
        let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(k))!
        b.frameLength = AVAudioFrameCount(k)
        y.l.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress! + i, count: k) }
        y.r.withUnsafeBufferPointer { b.floatChannelData![1].update(from: $0.baseAddress! + i, count: k) }
        try f.write(from: b)
        i += k
    }
    f.close()
}

/// A sine wave, optionally with silence before and after (seconds).
func tone(_ hz: Double, _ sec: Double, sampleRate: Double = 44100, before: Double = 0, after: Double = 0) -> Stereo {
    let n0 = Int(before * sampleRate)
    let n1 = Int(sec * sampleRate)
    let n2 = Int(after * sampleRate)
    var v = [Float](repeating: 0, count: n0 + n1 + n2)
    for i in 0..<n1 { v[n0 + i] = Float(sin(2 * .pi * hz * Double(i) / sampleRate) * 0.5) }
    return Stereo(l: v, r: v)
}
