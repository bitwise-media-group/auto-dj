// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import ArgumentParser
import AutoDJKit
import Foundation

struct AlbumCmd: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "album", abstract: "split a recording of a DJ.Studio mix into a tagged album",
        discussion: """
            Finds each of the mix's tracks in the recording by its sound, where the mix's plan brings it in \
            (the mix gives the order, the files and the transitions, the audio the timing), cuts at each \
            transition's planned bass swap and writes, into --out: alignment.json, one .m4a per track (the \
            track's tags, the mix as album, the DJ as album artist, --art as cover), a cue sheet and a \
            tracklist.

            To fix a cut, edit alignment.json (move a cut, or clear it to leave a track out) and run the \
            command again: it reuses the file. The recording can be DJ.Studio's own export of the mix or a \
            live recording of it.
            """)
    @OptionGroup var g: Globals
    @Argument(help: "the DJ.Studio mix: its name, key or link (auto-dj mixes lists them)") var mix: String
    @Argument(help: "the recording (WAV, AIFF, …)") var recording: String
    @Option(help: "the album's cover, jpg or png (required to export)") var art = ""
    @Option(help: "album artist (default: the mix's artist)") var dj = ""
    @Option(help: "album name (default: the mix's title)") var album = ""
    @Option(help: "release date, YYYY-MM-DD (default: the recording's date)") var date = ""
    @Option(help: "output folder (default <work>/albums/<mix>)") var out: String?
    @Flag(help: "align again instead of reusing alignment.json (hand-edited cuts are kept)") var realign = false
    @Flag(help: "only align and report (no audio files)") var noExport = false
    @Flag(help: "keep the silence before the first track and after the last one") var noTrim = false

    func run() async throws {
        if !noExport && art.isEmpty {
            throw ValidationError("--art is required to export (the album's cover, jpg or png), or pass --no-export")
        }
        let p = g.paths
        let wav = URL(fileURLWithPath: Config.expandUser(recording)).standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: wav) else { throw ValidationError("no such recording: \(wav)") }
        let s = try Album.load(p, mix: mix)
        let outDir = out.map(Config.expandUser) ?? s.defaultOut(p)
        let alignPath = (outDir as NSString).appendingPathComponent("alignment.json")
        let f = try await Album.alignment(p, s, recording: wav, path: alignPath, realign: realign) { print($0) }
        print(Album.report(f), terminator: "")
        print("\nalignment: \(alignPath)")
        if noExport { return }
        var o = Album.ExportOptions(dj: dj, art: Config.expandUser(art))
        (o.album, o.date, o.noTrim) = (album, date, noTrim)
        let (ts, sheets) = try await Album.export(f, s, recording: wav, out: outDir, o) { print($0) }
        print("\(ts.count) tracks in \(outDir)")
        if !sheets.isEmpty { print("cue sheet and tracklist: \(sheets.joined(separator: ", "))") }
        print("To move a cut, edit alignment.json and run this again.")
    }
}

struct MixesCmd: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "mixes", abstract: "list the DJ.Studio mixes, most recently changed first")
    @OptionGroup var g: Globals
    @Argument(help: "only mixes whose name contains this") var query: String?

    func run() async throws {
        var ms = try DJStudio.Database(g.paths).mixes()
        if let q = query, !q.isEmpty { ms = ms.filter { $0.name.localizedCaseInsensitiveContains(q) } }
        if ms.isEmpty {
            print("no mixes")
            return
        }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        let w = min(ms.map(\.name.count).max() ?? 0, 40)
        for m in ms {
            let when = m.lastModified.map(f.string(from:)) ?? ""
            let dur = MixAlign.formatTime(m.duration).split(separator: ".")[0]
            let kind = m.isMashup ? "  mashup" : ""
            print(
                "\(Text.padRight(Text.truncate(m.name, 40), w))  \(Text.padLeft(String(m.trackCount), 3)) tracks  "
                    + "\(dur)  \(when)  \(m.id)\(kind)")
        }
    }
}
