// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import AppKit
import AutoDJKit
import Observation
import SwiftUI

/// Making an album from a recording of a DJ.Studio mix: pick the mix, the recording and the
/// cover, align, review and edit the cuts, export (ADR 0017, ADR 0026).
@MainActor @Observable
final class AlbumModel {
    var studioDir: String {
        didSet { UserDefaults.standard.set(studioDir, forKey: "studioDir") }
    }
    var workDir: String {
        didSet { UserDefaults.standard.set(workDir, forKey: "workDir") }
    }
    var error: String?

    private(set) var mixes: [DJStudio.Summary] = []
    /// The chosen mix's key.
    var mixID: String?
    private(set) var session: Album.Session?
    private(set) var recording: String?
    /// The alignment under review; edits are saved to alignment.json.
    var file: AlignmentFile?
    private(set) var busy: String?
    private(set) var log: [String] = []
    private(set) var cover: CoverArt?
    var dj = UserDefaults.standard.string(forKey: "dj") ?? "" {
        didSet { UserDefaults.standard.set(dj, forKey: "dj") }
    }
    var album = ""
    var date = ""
    var trim = true

    init() {
        studioDir = UserDefaults.standard.string(forKey: "studioDir") ?? Config.defaultStudioDir
        workDir = UserDefaults.standard.string(forKey: "workDir") ?? Config.defaultWorkDir
        if let path = UserDefaults.standard.string(forKey: "art"), !path.isEmpty {
            cover = CoverArt(URL(fileURLWithPath: path))
        }
    }

    var paths: Paths { Paths(studioDir: Config.expandUser(studioDir), workDir: Config.expandUser(workDir)) }
    var outDir: String? { session?.defaultOut(paths) }
    var alignPath: String? { outDir.map { ($0 as NSString).appendingPathComponent("alignment.json") } }

    /// The album artist, album and date the export uses when the fields are left empty.
    var defaultDJ: String { session?.mix.artist ?? "" }
    var defaultAlbum: String { session?.mix.title ?? "" }
    var defaultDate: String { recording.map(Album.recordingDate) ?? "" }
    var exportHint: String? {
        if session == nil { return "Select a DJ.Studio mix to get started." }
        if recording == nil { return "Choose a recording of this mix." }
        guard let file else {
            if hasAlignment { return "Realign to replace the saved alignment and keep manual cuts." }
            return "Align the recording to review track cuts."
        }
        if !file.tracks.contains(where: \.kept) { return "Enter a cut time for at least one track." }
        do { _ = try file.segments() } catch { return error.localizedDescription }
        if cover == nil { return "Add cover art to export the album." }
        if dj.isEmpty && defaultDJ.isEmpty { return "Enter the album artist to export." }
        return nil
    }

    var hasAlignment: Bool {
        file != nil || alignPath.map { FileManager.default.fileExists(atPath: $0) } == true
    }

    func setCover(_ urls: [URL]) -> Bool {
        guard busy == nil else { return false }
        guard urls.count == 1, let url = urls.first, let image = CoverArt(url) else {
            error = "Choose or drop one readable JPEG or PNG file for the album cover."
            return false
        }
        cover = image
        UserDefaults.standard.set(url.path, forKey: "art")
        return true
    }

    func setRecording(_ urls: [URL]) -> Bool {
        guard busy == nil, session != nil else { return false }
        guard urls.count == 1, let url = urls.first, url.isFileURL, (try? MixExport.probe(url.path)) != nil else {
            error = "Choose or drop one readable audio file, such as a WAV recording of the mix."
            return false
        }
        if recording != url.path {
            recording = url.path
            file = nil
            log = []
        }
        return true
    }

    func note(_ s: String) { log.append(s) }

    /// Runs work off the main actor, reporting a failure in the alert.
    func run<T: Sendable>(_ work: @Sendable @escaping () async throws -> T) async -> T? {
        do {
            return try await Task.detached(priority: .userInitiated) { try await work() }.value
        } catch is CancellationError {
            return nil
        } catch {
            self.error = "\(error)"
            return nil
        }
    }

    /// Rereads DJ.Studio's mixes, keeping the chosen one (else choosing the newest).
    func refresh() async {
        let db = DJStudio.Database(paths)
        mixes = await run { try db.mixes() } ?? []
        let old = mixID
        if mixID == nil || !mixes.contains(where: { $0.id == mixID }) { mixID = mixes.first?.id }
        if mixID == old { await loadMix() }  // else the view's onChange loads it
    }

    /// Loads the chosen mix and, when it was aligned before, its alignment.json.
    func loadMix() async {
        (session, file, recording, album, date, log) = (nil, nil, nil, "", "", [])
        guard let id = mixID else { return }
        let p = paths
        busy = "Loading the mix…"
        session = await run { try Album.load(p, mix: id) }
        if let path = alignPath, let f = try? AlignmentFile.load(path),
            FileManager.default.fileExists(atPath: f.recording)
        {
            file = f
            recording = f.recording
        }
        busy = nil
    }

    func align() async {
        guard let s = session, let wav = recording, let path = alignPath else { return }
        // Choosing a different recording clears the review, but the old alignment is still on disk.
        let realign = hasAlignment
        let p = paths
        busy = "Aligning…"
        log = []
        if let result = await withLog({ sink in
            try await Album.alignment(p, s, recording: wav, path: path, realign: realign) { sink.add($0) }
        }) {
            file = result
        }
        busy = nil
    }

    /// Saves the reviewed cuts.
    func save() {
        guard let f = file, let path = alignPath else { return }
        do { try f.save(path) } catch { self.error = "\(error)" }
    }

    func export() async {
        guard let f = file, let s = session, let wav = recording, let out = outDir, let cover else { return }
        save()
        var o = Album.ExportOptions(dj: dj, art: cover.url.path)
        (o.album, o.date, o.noTrim) = (album, date, !trim)
        let opts = o
        busy = "Exporting…"
        if let (ts, sheets) = await withLog({ sink in
            try await Album.export(f, s, recording: wav, out: out, opts) { sink.add($0) }
        }) {
            note(
                "\(ts.count) tracks, cue sheet and tracklist: "
                    + sheets.map { ($0 as NSString).lastPathComponent }
                    .joined(separator: ", "))
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: ts.first?.file ?? out)])
        }
        busy = nil
    }

    /// Runs work in the background, copying its progress lines into the log as they come.
    private func withLog<T: Sendable>(_ work: @Sendable @escaping (LogSink) async throws -> T) async -> T? {
        let sink = LogSink()
        let poll = Task { [weak self] in
            while !Task.isCancelled {
                for l in sink.take() { self?.note(l) }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        let r = await run { try await work(sink) }
        poll.cancel()
        for l in sink.take() { note(l) }
        return r
    }
}

/// Collects progress lines from background work.
final class LogSink: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []

    func add(_ s: String) {
        lock.lock()
        lines.append(s)
        lock.unlock()
    }

    func take() -> [String] {
        lock.lock()
        defer {
            lines = []
            lock.unlock()
        }
        return lines
    }
}

struct AlbumView: View {
    let model: AlbumModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                AlbumDetails(model: model)
                Divider()
                VStack(alignment: .leading, spacing: 18) {
                    MixHeader(model: model)
                    if let mix = model.session?.mix {
                        RecordingView(model: model)
                        TrackReview(model: model, mix: mix)
                    } else if model.busy != nil {
                        Spacer()
                    } else {
                        ContentUnavailableView {
                            Label("No mix selected", systemImage: "music.note.list")
                        } description: {
                            Text(
                                "Save a mix in DJ.Studio, then refresh the list. Check the DJ.Studio folder in Settings if your mixes are missing."
                            )
                        } actions: {
                            SettingsLink { Text("Open Settings…") }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(nsColor: .textBackgroundColor))
            }
            .disabled(model.busy != nil)
            Divider()
            ExportBar(model: model)
        }
        .onChange(of: model.mixID) { Task { await model.loadMix() } }
    }
}

private struct AlbumDetails: View {
    @Bindable var model: AlbumModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CoverArtView(model: model)
                Text("Album details").font(.title2.bold()).padding(.top, 4)
                field(
                    "Album title", text: $model.album,
                    fallback: model.defaultAlbum.isEmpty ? "Mix title" : model.defaultAlbum)
                field("Album artist", text: $model.dj, fallback: model.defaultDJ.isEmpty ? "DJ name" : model.defaultDJ)
                field(
                    "Release date", text: $model.date,
                    fallback: model.defaultDate.isEmpty ? "YYYY-MM-DD" : model.defaultDate)
                Divider()
                Toggle(isOn: $model.trim) {
                    Text("Trim silence").frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch).controlSize(.small)
                .help("Remove silence at the start and end of the recording")
            }
            .frame(width: 220)
            .padding(20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 260)
        .background(Color.indigo.opacity(0.035))
    }

    private func field(_ title: String, text: Binding<String>, fallback: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout.weight(.medium)).foregroundStyle(.secondary)
            TextField(title, text: text, prompt: Text(fallback))
                .labelsHidden().accessibilityLabel(title).textFieldStyle(.roundedBorder).controlSize(.large)
        }
    }
}

private struct MixHeader: View {
    @Bindable var model: AlbumModel

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("DJ.Studio mix").font(.callout.weight(.medium)).foregroundStyle(.secondary)
                Menu {
                    Picker("Mix", selection: $model.mixID) {
                        ForEach(model.mixes) { mix in
                            Text("\(mix.name)  ·  \(mix.trackCount) tracks").tag(Optional(mix.id))
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack {
                        Text(model.session?.mix.name ?? "Select a mix").font(.title.bold()).lineLimit(1)
                        Image(systemName: "chevron.down.circle.fill").font(.title3).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                .disabled(model.mixes.isEmpty)
                .help("Choose a DJ.Studio mix")
            }
            Spacer(minLength: 0)
            Button("Refresh Mixes", systemImage: "arrow.clockwise") {
                Task { await model.refresh() }
            }
            .labelStyle(.iconOnly).help("Reload mixes from DJ.Studio")
            if model.session != nil {
                Button(model.hasAlignment ? "Realign" : "Align", systemImage: "waveform.path") {
                    Task { await model.align() }
                }
                .buttonStyle(.borderedProminent)
                .tint(model.file == nil ? Color.accentColor : .secondary)
                .controlSize(.large)
                .disabled(model.recording == nil)
                .help("Find each track in the recording. Realigning keeps cuts you edited.")
            }
        }
    }
}

private struct TrackReview: View {
    let model: AlbumModel
    let mix: DJStudio.Mix

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.file == nil ? "Tracks" : "Review cuts").font(.title2.bold())
                Spacer()
                if let file = model.file {
                    Text("\(file.tracks.filter(\.kept).count) of \(file.tracks.count) included  ·  \(file.duration)")
                        .monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Text("\(mix.tracks.count) tracks").foregroundStyle(.secondary)
                }
            }
            if model.file != nil {
                CutTimeline(model: model).frame(height: 38)
                Text("Edit a cut time to move it. Clear the time to leave a track out.")
                    .font(.callout).foregroundStyle(.secondary)
                CutTable(model: model)
            } else {
                MixTracks(mix: mix)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct ExportBar: View {
    let model: AlbumModel
    @State private var showingLog = false

    var body: some View {
        HStack(spacing: 12) {
            let hint = model.exportHint
            if let busy = model.busy {
                ProgressView().controlSize(.small)
                Text(busy).fontWeight(.medium)
                if let line = model.log.last { Text(line).foregroundStyle(.secondary).lineLimit(1) }
            } else if let hint {
                Label(hint, systemImage: "info.circle").foregroundStyle(.secondary).lineLimit(2).help(hint)
            } else {
                Label("AAC · 256 kb/s · Cue sheet and tracklist", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary, .green)
            }
            Spacer(minLength: 0)
            if !model.log.isEmpty {
                Button("Activity", systemImage: "list.bullet.rectangle") { showingLog.toggle() }
                    .popover(isPresented: $showingLog) {
                        ScrollView {
                            Text(model.log.joined(separator: "\n")).font(.callout.monospaced()).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                        }
                        .defaultScrollAnchor(.bottom, for: .sizeChanges)
                        .frame(width: 500, height: 260)
                    }
            }
            if let out = model.outDir, FileManager.default.fileExists(atPath: out) {
                Button("Show Folder", systemImage: "folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: out)])
                }
                .help(out)
            }
            Button("Export Album", systemImage: "square.and.arrow.up") { Task { await model.export() } }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(model.busy != nil || hint != nil)
                .help("Export one tagged .m4a per track, a cue sheet and a tracklist")
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }
}

/// The mix's tracks and the availability of each source file before alignment.
private struct MixTracks: View {
    let mix: DJStudio.Mix

    var body: some View {
        Table(mix.tracks.indices.map { IndexedEntry(id: $0) }) {
            TableColumn("#") { Text("\(mix.tracks[$0.id].no)").monospacedDigit().foregroundStyle(.secondary) }.width(25)
            TableColumn("Title") { row in
                Text(mix.tracks[row.id].title).lineLimit(1).help(mix.tracks[row.id].title)
            }.width(min: 120, ideal: 155)
            TableColumn("Artist") { row in
                Text(mix.tracks[row.id].tags.artist).foregroundStyle(.secondary).lineLimit(1)
                    .help(mix.tracks[row.id].tags.artist)
            }.width(min: 90, ideal: 105)
            TableColumn("Audio") { row in
                if let reason = mix.tracks[row.id].missing {
                    Label("Unavailable", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.primary, .orange).help(reason).accessibilityHint(reason)
                } else {
                    Label("Available", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary, .green)
                }
            }.width(115)
        }
    }
}

/// The recording as a strip: each kept track from its cut to the next, coloured by status.
struct CutTimeline: View {
    let model: AlbumModel

    var body: some View {
        Canvas { ctx, size in
            guard let f = model.file, let segs = try? f.segments() else { return }
            let total = Double(max(f.samples, 1))
            for (k, s) in segs.enumerated() {
                let x0 = CGFloat(Double(s.start) / total) * size.width
                let x1 = CGFloat(Double(s.end) / total) * size.width
                let r = CGRect(x: x0, y: 4, width: max(x1 - x0 - 1, 1), height: size.height - 8)
                let c: Color =
                    s.entry.status == MixAlign.ok ? .green : s.entry.status == MixAlign.lowConf ? .orange : .gray
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(c.opacity(k % 2 == 0 ? 0.35 : 0.5)))
                var clip = ctx
                clip.clip(to: Path(r.insetBy(dx: 3, dy: 0)))
                clip.draw(
                    Text("\(s.entry.no)").font(.caption2), at: CGPoint(x: r.minX + 4, y: r.midY), anchor: .leading)
            }
        }
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 4))
    }
}

/// The alignment for review: edit a cut to move it, clear it to leave the track out, give a
/// no-audio track a cut to put it in.
struct CutTable: View {
    @Bindable var model: AlbumModel

    var body: some View {
        if let f = model.file {
            Table(f.tracks.indices.map { IndexedEntry(id: $0) }) {
                TableColumn("#") { Text("\(f.tracks[$0.id].no)").monospacedDigit().foregroundStyle(.secondary) }.width(
                    25)
                TableColumn("Title") { row in
                    let track = f.tracks[row.id]
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title).lineLimit(1).help(track.title)
                        if !track.notes.isEmpty {
                            Text(track.notes.joined(separator: " · ")).font(.caption)
                                .foregroundStyle(.secondary).lineLimit(2).help(track.notes.joined(separator: "\n"))
                        }
                    }
                    .padding(.vertical, 3)
                }
                .width(min: 110, ideal: 130)
                TableColumn("Match") { row in
                    switch f.tracks[row.id].status {
                    case MixAlign.ok:
                        Label("Matched", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary, .green)
                    case MixAlign.lowConf:
                        Label("Review", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.primary, .orange).help("Low confidence")
                    case MixAlign.noAudio: Text("No audio").foregroundStyle(.secondary)
                    case MixAlign.notFoundState: Text("Not found").foregroundStyle(.secondary)
                    default: Text(f.tracks[row.id].status)
                    }
                }
                .width(83)
                TableColumn("Score") { Text(String(format: "%.2f", f.tracks[$0.id].confidence)).monospacedDigit() }
                    .width(42)
                TableColumn("Cut time") { e in
                    TextField(
                        "Cut for track \(f.tracks[e.id].no)",
                        text: Binding(
                            get: { model.file?.tracks[e.id].cut ?? "" },
                            set: { model.file?.tracks[e.id].cut = $0 }),
                        prompt: Text("Excluded")
                    )
                    .labelsHidden().accessibilityLabel("Cut for track \(f.tracks[e.id].no)")
                    .textFieldStyle(.roundedBorder).monospacedDigit()
                    .onSubmit { model.save() }
                    .foregroundStyle(f.tracks[e.id].edited(sampleRate: f.sampleRate) ? Color.accentColor : .primary)
                    .help("Enter a time like 0:03:25.000 or clear it to exclude this track")
                }
                .width(107)
            }
        }
    }
}

struct IndexedEntry: Identifiable {
    let id: Int
}
