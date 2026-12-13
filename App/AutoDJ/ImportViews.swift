// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import AppKit
import AutoDJKit
import SwiftUI

/// Picks from a Spotify or Apple Music playlist, or a pasted track list (ADR 0025): the library's
/// tracks on it become picks to build a set around; the ones it's missing link to Beatport.
struct ImportSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Bindable var sets: SetsState

    enum Mode: String, CaseIterable {
        case link = "Playlist Link"
        case list = "Track List"
    }

    @State private var mode = Mode.link
    @State private var link = ""
    @State private var list = ""
    @State private var loading = false
    @State private var error: String?
    @State private var playlist: ExternalPlaylist?
    @State private var matches: [ImportMatch] = []
    /// The library track each playlist row adds as a pick, by row.
    @State private var chosen: [Int: String] = [:]

    var input: String { (mode == .link ? link : list).trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The tracks to add, in playlist order, each once and not already picked.
    var newPicks: [String] {
        var seen = Set(sets.picks)
        return chosen.sorted { $0.key < $1.key }.map(\.value).filter { seen.insert($0).inserted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Import a Playlist as Picks").font(.title3.bold())
            Picker("Source", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 260)
            HStack(alignment: .top) {
                if mode == .link {
                    TextField("Spotify or Apple Music playlist link", text: $link)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(fetch)
                } else {
                    TextEditor(text: $list)
                        .font(.body.monospaced())
                        .frame(height: 90)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.quaternary))
                }
                Button("Match", action: fetch)
                    .disabled(input.isEmpty || loading || app.library.tracks.isEmpty)
            }
            Text(
                mode == .link
                    ? "The playlist must be public. Spotify shows at most its first 100 tracks; for more, export it as "
                        + "CSV (e.g. with Exportify) and paste that as a track list."
                    : "One \"Artist - Title\" per line, an M3U, or a CSV / tab-separated export with title and "
                        + "artist columns. Beatport playlists can be pasted this way."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            if loading { ProgressView().controlSize(.small) }
            if let error { Text(error).font(.callout).foregroundStyle(.red) }
            if let playlist {
                summary(playlist)
                List(matches) { row($0) }
                    .frame(minHeight: 280)
            }
            HStack {
                if matches.contains(where: { $0.status != .found }) {
                    Button("Copy Missing") { copyMissing() }
                        .help("Copy the tracks the library doesn't have, one \"Artist - Title\" per line")
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add \(newPicks.count) Pick\(newPicks.count == 1 ? "" : "s")") {
                    sets.picks += newPicks
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(newPicks.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 760)
    }

    func summary(_ pl: ExternalPlaylist) -> some View {
        func n(_ s: ImportMatch.Status) -> Int { matches.filter { $0.status == s }.count }
        return VStack(alignment: .leading, spacing: 2) {
            Text(pl.service == .text ? "Track list" : "\(pl.name) (\(pl.service.rawValue))").font(.headline)
            Text(
                "\(matches.count) tracks: \(n(.found)) in your library, \(n(.otherVersion)) in another mix, "
                    + "\(n(.missing)) missing. Beatport links search for the track: check the mix before buying."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            if pl.truncated {
                Label(
                    "The page lists \(pl.tracks.count) of the playlist's tracks; paste an export to match the rest.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.callout)
                .foregroundStyle(Deck.mid)
            }
        }
    }

    func row(_ m: ImportMatch) -> some View {
        let t = m.tracks.first.flatMap { app.library.index[$0] }.map { app.library.tracks[$0] }
        return HStack(spacing: 10) {
            Group {
                switch m.status {
                case .found: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .otherVersion: Image(systemName: "circle.lefthalf.filled").foregroundStyle(Deck.mid)
                case .missing: Image(systemName: "xmark.circle").foregroundStyle(.secondary)
                }
            }
            .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(m.source.title).lineLimit(1)
                Text(m.source.artists.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            if let t {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(m.status == .found ? t.title : "You have: \(t.title)").lineLimit(1)
                    if t.analysis != .analysed {
                        Text(t.analysis == .noAudio ? "no audio file" : "needs analysis")
                            .font(.caption)
                            .foregroundStyle(Deck.mid)
                    }
                }
                Toggle("Pick", isOn: picked(m)).labelsHidden().toggleStyle(.checkbox)
                    .help(m.status == .found ? "Add it as a pick" : "Pick the mix you have instead")
            }
            if m.status != .found {
                Link(destination: m.beatport) { Label("Beatport", systemImage: "magnifyingglass") }
                    .help("Search Beatport for \(m.source.label)")
            }
        }
    }

    func picked(_ m: ImportMatch) -> Binding<Bool> {
        Binding(
            get: { chosen[m.id] != nil },
            set: { chosen[m.id] = $0 ? m.tracks.first : nil })
    }

    func fetch() {
        let input = self.input
        let library = app.library.tracks
        guard !input.isEmpty, !loading else { return }
        (loading, error) = (true, nil)
        Task {
            do {
                let pl = try await PlaylistImport.load(input)
                let ms = TrackMatch.match(pl, library: library)
                (playlist, matches) = (pl, ms)
                chosen = Dictionary(
                    ms.compactMap { m in m.status == .found ? m.tracks.first.map { (m.id, $0) } : nil },
                    uniquingKeysWith: { a, _ in a })
            } catch {
                self.error = error.localizedDescription
            }
            loading = false
        }
    }

    func copyMissing() {
        let s = matches.filter { $0.status != .found }.map(\.source.label).joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }
}
