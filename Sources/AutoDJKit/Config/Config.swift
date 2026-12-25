// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

/// Where auto-dj finds DJ.Studio's library and keeps its own caches.
public enum Config {
    static var home: String {
        FileManager.default.homeDirectoryForCurrentUser.path
    }

    /// The feature cache and default output folder (AUTO_DJ_WORK overrides it).
    public static var defaultWorkDir: String {
        if let w = ProcessInfo.processInfo.environment["AUTO_DJ_WORK"], !w.isEmpty { return w }
        return (home as NSString).appendingPathComponent(".cache/auto-dj")
    }

    /// DJ.Studio's root folder (it holds Database/): DJ_STUDIO_DIR, else the "root-folder" DJ.Studio
    /// saved in its config.json, else ~/Music/DJ.Studio.
    public static var defaultStudioDir: String {
        if let d = ProcessInfo.processInfo.environment["DJ_STUDIO_DIR"], !d.isEmpty { return d }
        let cfg = (home as NSString).appendingPathComponent("Library/Application Support/DJ.Studio/config.json")
        if let data = FileManager.default.contents(atPath: cfg),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let root = obj["root-folder"] as? String, !root.isEmpty
        {
            return root
        }
        return (home as NSString).appendingPathComponent("Music/DJ.Studio")
    }

    /// Expands a leading ~ like the shell.
    public static func expandUser(_ p: String) -> String {
        if p == "~" || p.hasPrefix("~/") { return home + p.dropFirst() }
        return p
    }
}

/// The folders one run works with.
public struct Paths: Sendable {
    /// DJ.Studio's root folder.
    public var studioDir: String
    public var workDir: String

    public init(studioDir: String = Config.defaultStudioDir, workDir: String = Config.defaultWorkDir) {
        self.studioDir = studioDir
        self.workDir = workDir
    }

    func join(_ a: String, _ b: String) -> String { (a as NSString).appendingPathComponent(b) }

    /// DJ.Studio's database folder (one JSON file per record).
    public var studioDB: String { join(studioDir, "Database") }
    /// The per-track (and per-recording) audio feature cache.
    public var featureDir: String { join(workDir, "features") }
    /// Where albums go unless --out says otherwise.
    public var albumsDir: String { join(workDir, "albums") }
}

/// A plain error message (printed as is).
public struct AutoDJError: Error, CustomStringConvertible, LocalizedError {
    public let description: String
    public init(_ s: String) { description = s }
    public var errorDescription: String? { description }
}

/// A fresh folder under $TMPDIR (else the user's temporary directory).
public func makeTempDir(_ prefix: String) throws -> String {
    let env = ProcessInfo.processInfo.environment["TMPDIR"] ?? ""
    let base = env.isEmpty ? NSTemporaryDirectory() : env
    let path = (base as NSString).appendingPathComponent(prefix + UUID().uuidString.prefix(8))
    try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    return path
}
