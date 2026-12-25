// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Keep a small preview in memory. Export embeds the original file without conversion.
struct CoverArt {
    static let types: [UTType] = [.jpeg, .png]
    let url: URL
    let preview: NSImage

    init?(_ url: URL) {
        guard url.isFileURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let type = CGImageSourceGetType(source), Self.types.contains(where: { $0.identifier == type as String })
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { return nil }
        self.url = url
        preview = NSImage(cgImage: image, size: .zero)
    }
}

/// The whole outlined region acts as both a file picker and a Finder drop target.
private struct FileDropButton<Content: View>: View {
    let types: [UTType]
    let prompt: String
    let empty: Bool
    let accept: ([URL]) -> Bool
    @ViewBuilder let content: (Bool) -> Content
    @State private var targeted = false
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: choose) {
            content(targeted)
                .clipShape(shape)
                .overlay {
                    if targeted || hovering || empty {
                        shape.strokeBorder(
                            Color.accentColor.opacity(targeted || hovering ? 1 : 0.6),
                            style: StrokeStyle(lineWidth: targeted ? 3 : 1.5, dash: targeted ? [] : [6, 4]))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            accept(urls)
        } isTargeted: {
            targeted = $0
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = types
        panel.prompt = prompt
        if panel.runModal() == .OK { _ = accept(panel.urls) }
    }
}

struct CoverArtView: View {
    let model: AlbumModel

    var body: some View {
        FileDropButton(types: CoverArt.types, prompt: "Choose Cover", empty: model.cover == nil, accept: model.setCover)
        { targeted in
            ZStack {
                LinearGradient(
                    colors: [.indigo.opacity(0.15), .cyan.opacity(0.08)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                if let cover = model.cover {
                    Image(nsImage: cover.preview).resizable().scaledToFit()
                }
                if targeted {
                    Color.accentColor.opacity(0.18)
                    Label(
                        model.cover == nil ? "Drop to add cover" : "Drop to replace cover",
                        systemImage: "arrow.down.circle.fill"
                    )
                    .font(.headline)
                    .padding(12)
                    .background(.regularMaterial, in: Capsule())
                } else if model.cover == nil {
                    VStack(spacing: 6) {
                        VinylRecord().padding(.bottom, 8)
                        Text("Drop cover art here").font(.headline)
                        Text("JPEG or PNG").font(.callout).foregroundStyle(.secondary)
                        Text("Choose Image…").foregroundStyle(Color.accentColor).padding(.top, 4)
                    }
                } else {
                    VStack {
                        Spacer()
                        Label("Drop or click to replace", systemImage: "arrow.triangle.2.circlepath")
                            .font(.callout.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(.regularMaterial, in: Capsule())
                    }
                    .padding(.bottom, 12)
                }
            }
            .frame(width: 220, height: 220)
        }
        .accessibilityLabel(model.cover == nil ? "Choose cover art" : "Replace cover art")
        .accessibilityValue(model.cover?.url.lastPathComponent ?? "No image")
        .accessibilityHint("Drop one JPEG or PNG here, or click to choose a file.")
        .help(model.cover?.url.path ?? "Drop a JPEG or PNG here, or click to choose one")
    }
}

struct RecordingView: View {
    let model: AlbumModel

    var body: some View {
        FileDropButton(
            types: [.audio], prompt: "Choose Recording", empty: model.recording == nil, accept: model.setRecording
        ) { targeted in
            HStack(spacing: 12) {
                Image(systemName: targeted ? "arrow.down.circle.fill" : "waveform")
                    .font(.title).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    if targeted {
                        Text(model.recording == nil ? "Drop to add recording" : "Drop to replace recording")
                    } else if let path = model.recording {
                        Text((path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                    } else {
                        Text("Drop your recording here")
                    }
                    Text(
                        targeted || model.recording == nil
                            ? "WAV or another audio file" : "Drop another audio file to replace"
                    )
                    .font(.callout).foregroundStyle(.secondary)
                }
                .font(.headline)
                Spacer(minLength: 0)
                if !targeted {
                    Text(model.recording == nil ? "Choose…" : "Change…")
                        .foregroundStyle(Color.accentColor).fixedSize()
                }
            }
            .padding(.horizontal, 16).frame(height: 68)
            .background(Color.accentColor.opacity(targeted ? 0.18 : 0.055))
        }
        .accessibilityLabel(model.recording == nil ? "Choose recording" : "Replace recording")
        .accessibilityValue(model.recording.map { ($0 as NSString).lastPathComponent } ?? "No recording")
        .accessibilityHint("Drop an audio file here, or click to choose a recording.")
        .help(model.recording ?? "Drop the recording of this mix here, or click to choose a file")
    }
}

/// A record sleeve placeholder in the empty drop target.
private struct VinylRecord: View {
    var body: some View {
        ZStack {
            Circle().fill(
                AngularGradient(
                    colors: [.black, .indigo, .black, .black, .indigo, .black, .black],
                    center: .center))
            ForEach(0..<7) { i in
                Circle().stroke(.white.opacity(0.16), lineWidth: 0.6).padding(CGFloat(4 + 3 * i))
            }
            Circle().fill(.cyan.gradient).frame(width: 32, height: 32)
            Circle().fill(.black).frame(width: 7, height: 7)
        }
        .frame(width: 84, height: 84)
        .shadow(color: .indigo.opacity(0.28), radius: 7, y: 4)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "plus.circle.fill").font(.title)
                .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
        }
    }
}
