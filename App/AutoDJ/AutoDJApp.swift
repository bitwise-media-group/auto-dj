// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import AppKit
import AutoDJKit
import SwiftUI

@main
struct AutoDJApp: App {
    @State private var model = AlbumModel()

    var body: some Scene {
        Window("auto-dj", id: "album") {
            AlbumView(model: model)
                .frame(minWidth: 820, minHeight: 600)
                .task { await model.refresh() }
                .alert(
                    "Something went wrong",
                    isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
                ) {
                    Button("OK") { model.error = nil }
                } message: {
                    Text(model.error ?? "")
                }
        }
        .defaultSize(width: 1040, height: 720)
        Settings {
            SettingsView(model: model)
        }
    }
}

struct SettingsView: View {
    @Bindable var model: AlbumModel
    @State private var studioDir = ""

    var body: some View {
        Form {
            folder("DJ.Studio folder", path: $studioDir, detail: "Choose the folder that contains Database.")
                .onSubmit { applyStudioFolder() }
            folder("Work folder", path: $model.workDir, detail: "Stores exported albums and cached audio analysis.")
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 230)
        .disabled(model.busy != nil)
        .onAppear { studioDir = model.studioDir }
        .onDisappear { applyStudioFolder() }
    }

    private func applyStudioFolder() {
        guard studioDir != model.studioDir else { return }
        model.studioDir = studioDir
        Task { await model.refresh() }
    }

    private func folder(_ title: String, path: Binding<String>, detail: String) -> some View {
        Section {
            HStack {
                TextField(title, text: path).help(path.wrappedValue)
                Button("Choose…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.directoryURL = URL(fileURLWithPath: Config.expandUser(path.wrappedValue))
                    if panel.runModal() == .OK, let url = panel.url {
                        path.wrappedValue = url.path
                        applyStudioFolder()
                    }
                }
                .accessibilityLabel("Choose \(title)")
            }
        } footer: {
            Text(detail)
        }
    }
}
