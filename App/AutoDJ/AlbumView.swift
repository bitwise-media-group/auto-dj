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
    var recording: String?
    /// The alignment under review; edits are saved to alignment.json.
    var file: AlignmentFile?
    private(set) var busy: String?
    private(set) var log: [String] = []
    private(set) var exported: [MixExport.ExportTrack] = []
    var art = UserDefaults.standard.string(forKey: "art") ?? "" {
        didSet { UserDefaults.standard.set(art, forKey: "art") }
    }
    var dj = UserDefaults.standard.string(forKey: "dj") ?? "" {
        didSet { UserDefaults.standard.set(dj, forKey: "dj") }
    }
    var album = ""
    var date = ""
    var trim = true

    init() {
        studioDir = UserDefaults.standard.string(forKey: "studioDir") ?? Config.defaultStudioDir
        workDir = UserDefaults.standard.string(forKey: "workDir") ?? Config.defaultWorkDir
    }

    var paths: Paths { Paths(studioDir: Config.expandUser(studioDir), workDir: Config.expandUser(workDir)) }
    var outDir: String? { session?.defaultOut(paths) }
    var alignPath: String? { outDir.map { ($0 as NSString).appendingPathComponent("alignment.json") } }

    /// The album artist, album and date the export uses when the fields are left empty.
    var defaultDJ: String { session?.mix.artist ?? "" }
    var defaultAlbum: String { session?.mix.title ?? "" }
    var defaultDate: String { recording.map(Album.recordingDate) ?? "" }
    var canExport: Bool {
        file != nil && busy == nil && !art.isEmpty && !(dj.isEmpty && defaultDJ.isEmpty)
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
        (session, file, recording, album, date, exported, log) = (nil, nil, nil, "", "", [], [])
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

    func align(realign: Bool) async {
        guard let s = session, let wav = recording, let path = alignPath else { return }
        let p = paths
        busy = "Aligning…"
        log = []
        file = await withLog { sink in
            try await Album.alignment(p, s, recording: wav, path: path, realign: realign) { sink.add($0) }
        }
        busy = nil
    }

    /// Saves the reviewed cuts.
    func save() {
        guard let f = file, let path = alignPath else { return }
        do { try f.save(path) } catch { self.error = "\(error)" }
    }

    func export() async {
        guard let f = file, let s = session, let wav = recording, let out = outDir else { return }
        save()
        var o = Album.ExportOptions(dj: dj, art: art)
        (o.album, o.date, o.noTrim) = (album, date, !trim)
        let opts = o
        busy = "Exporting…"
        if let (ts, sheets) = await withLog({ sink in
            try await Album.export(f, s, recording: wav, out: out, opts) { sink.add($0) }
        }) {
            exported = ts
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
    @Bindable var model: AlbumModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Mix", selection: $model.mixID) {
                    ForEach(model.mixes) { m in
                        Text("\(m.name)  ·  \(m.trackCount) tracks").tag(Optional(m.id))
                    }
                }
                .frame(maxWidth: 380)
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Reread DJ.Studio's mixes")
                Spacer()
                if let b = model.busy {
                    ProgressView().controlSize(.small)
                    Text(b).foregroundStyle(.secondary)
                }
            }
            SourcesForm(model: model)
            if model.file != nil {
                CutTimeline(model: model).frame(height: 46)
                CutTable(model: model)
            } else if let s = model.session {
                MixTracks(mix: s.mix)
            } else {
                ContentUnavailableView(
                    "No mix", systemImage: "music.note.list",
                    description: Text("Make a mix in DJ.Studio, then pick it here.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !model.log.isEmpty {
                ScrollView {
                    Text(model.log.joined(separator: "\n")).font(.caption.monospaced()).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 80)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: model.mixID) { Task { await model.loadMix() } }
    }
}

/// The recording, the cover and the album's tags; align and export.
struct SourcesForm: View {
    @Bindable var model: AlbumModel

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Button(action: chooseArt) {
                Group {
                    if let img = NSImage(contentsOfFile: model.art) {
                        Image(nsImage: img).resizable().scaledToFill()
                    } else {
                        Image(systemName: "photo").font(.title).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 96, height: 96)
                .background(.quaternary.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help("Choose the album's cover (jpg or png)")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Recording").foregroundStyle(.secondary)
                    HStack {
                        Button("Choose…", action: chooseRecording)
                        Text(model.recording.map { ($0 as NSString).lastPathComponent } ?? "none")
                            .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    .gridCellColumns(3)
                }
                GridRow {
                    Text("Album").foregroundStyle(.secondary)
                    TextField("Album", text: $model.album, prompt: Text(model.defaultAlbum)).labelsHidden()
                    Text("Date").foregroundStyle(.secondary)
                    TextField("Date", text: $model.date, prompt: Text(model.defaultDate)).labelsHidden()
                        .frame(width: 110)
                }
                GridRow {
                    Text("DJ").foregroundStyle(.secondary)
                    TextField("DJ", text: $model.dj, prompt: Text(model.defaultDJ)).labelsHidden()
                    Toggle("Trim silence", isOn: $model.trim).gridCellColumns(2)
                }
                GridRow {
                    Color.clear.frame(width: 1, height: 1)
                    HStack {
                        Button(model.file == nil ? "Align" : "Realign") {
                            Task { await model.align(realign: model.file != nil) }
                        }
                        .disabled(model.recording == nil || model.busy != nil || model.session == nil)
                        .help("Find each track in the recording; realigning keeps the cuts you edited")
                        Button("Export Album") { Task { await model.export() } }
                            .keyboardShortcut(.defaultAction)
                            .disabled(!model.canExport)
                            .help("One tagged .m4a per track, a cue sheet and a tracklist")
                        if let out = model.outDir {
                            Button("Show Folder") {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: out)])
                            }
                            .disabled(!FileManager.default.fileExists(atPath: out))
                        }
                    }
                    .gridCellColumns(3)
                }
            }
        }
    }

    private func chooseRecording() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url, url.path != model.recording {
            model.recording = url.path
            model.file = nil
        }
    }

    private func chooseArt() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg, .png]
        if panel.runModal() == .OK, let url = panel.url { model.art = url.path }
    }
}

/// The mix's tracks before aligning: which have their audio here.
struct MixTracks: View {
    let mix: DJStudio.Mix

    var body: some View {
        Table(mix.tracks.indices.map { IndexedEntry(id: $0) }) {
            TableColumn("#") { Text("\(mix.tracks[$0.id].no)").monospacedDigit() }.width(28)
            TableColumn("Artist") { Text(mix.tracks[$0.id].tags.artist).lineLimit(1) }.width(min: 100, ideal: 180)
            TableColumn("Title") { Text(mix.tracks[$0.id].title).lineLimit(1) }.width(min: 120, ideal: 240)
            TableColumn("Audio") { e in
                if let m = mix.tracks[e.id].missing {
                    Text(m).foregroundStyle(.orange).lineLimit(1).help(m)
                } else {
                    Text("here").foregroundStyle(.secondary)
                }
            }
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
                TableColumn("#") { Text("\(f.tracks[$0.id].no)").monospacedDigit() }.width(28)
                TableColumn("Title") { Text(f.tracks[$0.id].title).lineLimit(1) }.width(min: 120, ideal: 220)
                TableColumn("Status") { e in
                    let st = f.tracks[e.id].status
                    Text(st).foregroundStyle(st == MixAlign.ok ? .green : st == MixAlign.lowConf ? .orange : .secondary)
                }
                .width(100)
                TableColumn("Conf.") { Text(String(format: "%.2f", f.tracks[$0.id].confidence)).monospacedDigit() }
                    .width(44)
                TableColumn("Cut") { e in
                    TextField(
                        "—",
                        text: Binding(
                            get: { model.file?.tracks[e.id].cut ?? "" },
                            set: { model.file?.tracks[e.id].cut = $0 })
                    )
                    .monospacedDigit()
                    .onSubmit { model.save() }
                    .foregroundStyle(f.tracks[e.id].edited(sampleRate: f.sampleRate) ? .blue : .primary)
                }
                .width(110)
                TableColumn("Notes") { e in
                    Text(f.tracks[e.id].notes.joined(separator: "; ")).foregroundStyle(.secondary).lineLimit(2)
                        .help(f.tracks[e.id].notes.joined(separator: "\n"))
                }
            }
        }
    }
}

struct IndexedEntry: Identifiable {
    let id: Int
}
