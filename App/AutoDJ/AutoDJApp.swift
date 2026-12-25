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
        Settings {
            SettingsView(model: model)
        }
    }
}

struct SettingsView: View {
    @Bindable var model: AlbumModel

    var body: some View {
        Form {
            TextField("DJ.Studio folder", text: $model.studioDir).help("Holds DJ.Studio's Database folder")
            TextField("Work folder", text: $model.workDir).help("The feature cache and the albums")
        }
        .padding()
        .frame(width: 520)
        .onChange(of: model.studioDir) { Task { await model.refresh() } }
    }
}
