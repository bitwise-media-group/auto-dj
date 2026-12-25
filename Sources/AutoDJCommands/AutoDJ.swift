// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import ArgumentParser
import AutoDJKit
import Foundation

/// The `auto-dj` command line. The SwiftPM `auto-dj` executable and the copy embedded in AutoDJ.app
/// (`Contents/MacOS/auto-dj`) both run it from `Sources/AutoDJCLI/AutoDJCLI.swift`.
public struct AutoDJ: AsyncParsableCommand {
    public init() {}

    public static let configuration = CommandConfiguration(
        commandName: "auto-dj",
        abstract: "Turn a recording of a DJ.Studio mix into an album: one tagged track per song",
        discussion: """
                auto-dj mixes                                   # the DJ.Studio mixes
                auto-dj "Full Circle" mix.wav --art cover.jpg   # the album

            The album goes to ~/.cache/auto-dj/albums/<mix> unless --out says otherwise. To move a cut, \
            edit alignment.json there and run the command again.
            """,
        subcommands: [AlbumCmd.self, MixesCmd.self],
        defaultSubcommand: AlbumCmd.self
    )
}

/// The flags every command takes.
struct Globals: ParsableArguments {
    @Option(name: .customLong("studio-dir"), help: "DJ.Studio's folder (holds Database/)")
    var studioDir = Config.defaultStudioDir

    @Option(name: .customLong("work-dir"), help: "feature cache and default output folder")
    var workDir = Config.defaultWorkDir

    var paths: Paths {
        Paths(studioDir: Config.expandUser(studioDir), workDir: Config.expandUser(workDir))
    }
}

func printErr(_ s: String) {
    FileHandle.standardError.write(Data((s + "\n").utf8))
}
