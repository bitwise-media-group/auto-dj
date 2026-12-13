// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation

/// A track on a playlist from outside Rekordbox (ADR 0025).
public struct ExternalTrack: Sendable, Equatable, Codable {
    public var title: String
    /// The credited artists, main artist first (one entry may hold several names: "A & B").
    public var artists: [String]
    /// Milliseconds, nil when unknown.
    public var duration: Int?

    public init(title: String, artists: [String], duration: Int? = nil) {
        (self.title, self.artists, self.duration) = (title, artists, duration)
    }

    /// "Artist, Artist - Title", or the title alone.
    public var label: String { artists.isEmpty ? title : artists.joined(separator: ", ") + " - " + title }
}

/// A playlist read from Spotify, Apple Music or a pasted track list.
public struct ExternalPlaylist: Sendable, Equatable {
    public enum Service: String, Sendable {
        case spotify = "Spotify"
        case appleMusic = "Apple Music"
        case text = "Track list"
    }

    public var service: Service
    public var name: String
    public var tracks: [ExternalTrack]
    /// How many tracks the playlist has, when the page lists fewer of them.
    public var total: Int?

    public init(service: Service, name: String, tracks: [ExternalTrack], total: Int? = nil) {
        (self.service, self.name, self.tracks, self.total) = (service, name, tracks, total)
    }

    /// The page lists only part of the playlist.
    public var truncated: Bool { (total ?? 0) > tracks.count }
}

/// Reads a playlist from a Spotify or Apple Music share link, or from a pasted track list
/// (ADR 0025). Both services' public pages carry the playlist as JSON, so no account or API
/// key is needed; Beatport has no such page and is refused with a hint to paste instead.
public enum PlaylistImport {
    public enum Source: Sendable, Equatable {
        /// Fetched from Spotify's embed page for the playlist.
        case spotify(id: String)
        /// The playlist's public page on music.apple.com.
        case appleMusic(URL)
        /// A pasted or saved track list.
        case text(String)
    }

    /// Spotify's embed page lists at most this many tracks.
    public static let spotifyLimit = 100

    /// What input is: a Spotify or Apple Music playlist link, else a track list.
    public static func source(_ input: String) throws -> Source {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("spotify:") {
            let parts = s.split(separator: ":").map(String.init)
            guard parts.count == 3, parts[1] == "playlist", !parts[2].isEmpty else {
                throw AutoDJError("only Spotify playlists can be imported (\(s))")
            }
            return .spotify(id: parts[2])
        }
        guard !s.contains(where: \.isNewline), let url = URL(string: s), let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https", let host = url.host()?.lowercased()
        else { return .text(input) }
        let path = url.pathComponents.filter { $0 != "/" }
        if host == "open.spotify.com" || host == "play.spotify.com" {
            guard let i = path.firstIndex(of: "playlist"), i + 1 < path.count else {
                throw AutoDJError("only Spotify playlists can be imported (\(s))")
            }
            return .spotify(id: path[i + 1])
        }
        if host == "music.apple.com" {
            guard path.contains("playlist") else {
                throw AutoDJError("only Apple Music playlists can be imported (\(s))")
            }
            return .appleMusic(url)
        }
        if host.hasSuffix("beatport.com") {
            throw AutoDJError(
                "Beatport doesn't let other apps read its playlists: paste the tracks as a list instead "
                    + "(one \"Artist - Title\" per line)")
        }
        throw AutoDJError("can't import from \(host): use a Spotify or Apple Music playlist link, or a track list")
    }

    /// Reads the playlist input names: fetched for a link, parsed for a track list.
    public static func load(_ input: String, session: URLSession = .shared) async throws -> ExternalPlaylist {
        switch try source(input) {
        case .spotify(let id):
            return try spotify(
                html: try await get(URL(string: "https://open.spotify.com/embed/playlist/\(id)")!, session))
        case .appleMusic(let url):
            return try appleMusic(html: try await get(url, session))
        case .text(let s):
            let pl = text(s)
            if pl.tracks.isEmpty { throw AutoDJError("no tracks in the list: write one \"Artist - Title\" per line") }
            return pl
        }
    }

    static func get(_ url: URL, _ session: URLSession) async throws -> String {
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.setValue("AutoDJ/1.0 (Macintosh; macOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("text/html", forHTTPHeaderField: "Accept")
        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await session.data(for: req)
        } catch let e as URLError {
            throw AutoDJError("couldn't read \(url.host() ?? url.absoluteString): \(e.localizedDescription)")
        }
        if let h = resp as? HTTPURLResponse, h.statusCode != 200 {
            throw AutoDJError(
                h.statusCode == 404
                    ? "\(url.host() ?? "") has no such playlist (is it public?)"
                    : "\(url.host() ?? "") answered \(h.statusCode) for \(url.absoluteString)")
        }
        return String(decoding: data, as: UTF8.self)
    }

    // ---------------------------------------------------------------- pages

    /// The JSON in `<script ... id="<id>" ...>` on an HTML page.
    static func script(_ html: String, id: String) -> Data? {
        guard let tag = html.range(of: "id=\"\(id)\""),
            let open = html[tag.upperBound...].firstIndex(of: ">"),
            let close = html.range(of: "</script>", range: html.index(after: open)..<html.endIndex)
        else { return nil }
        return Data(html[html.index(after: open)..<close.lowerBound].utf8)
    }

    /// A playlist from Spotify's embed page (open.spotify.com/embed/playlist/<id>): Next.js's
    /// page data, which lists up to 100 tracks with their artists.
    public static func spotify(html: String) throws -> ExternalPlaylist {
        struct Page: Decodable {
            struct Props: Decodable { let pageProps: PageProps }
            struct PageProps: Decodable { let state: State? }
            struct State: Decodable { let data: Box }
            struct Box: Decodable { let entity: Entity }
            struct Entity: Decodable {
                let type: String?
                let name: String?
                let trackList: [Item]?
            }
            struct Item: Decodable {
                let title: String
                let subtitle: String?
                let duration: Int?
            }
            let props: Props
        }
        guard let json = script(html, id: "__NEXT_DATA__"),
            let page = try? JSONDecoder().decode(Page.self, from: json), let e = page.props.pageProps.state?.data.entity
        else {
            throw AutoDJError(
                "Spotify's page has no playlist in it: check the link and that the playlist is public "
                    + "(else the page has changed)")
        }
        guard e.type == nil || e.type == "playlist" else {
            throw AutoDJError("only Spotify playlists can be imported (this is a \(e.type ?? "?"))")
        }
        let tracks = (e.trackList ?? []).map { t in
            // artists are listed as "A,\u{a0}B"
            let artists = (t.subtitle ?? "").components(separatedBy: ",\u{a0}")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return ExternalTrack(title: t.title, artists: artists, duration: t.duration)
        }
        // the embed doesn't say how long the playlist is; a full page means there may be more
        return ExternalPlaylist(
            service: .spotify, name: e.name ?? "Spotify playlist", tracks: tracks,
            total: tracks.count >= spotifyLimit ? tracks.count + 1 : nil)
    }

    /// A playlist from its page on music.apple.com: the server data's header (name, track count)
    /// and track list (title, artists).
    public static func appleMusic(html: String) throws -> ExternalPlaylist {
        struct Page: Decodable {
            struct Intent: Decodable { let data: Body }
            struct Body: Decodable { let sections: [Section] }
            struct Section: Decodable {
                let itemKind: String?
                let items: [Item]

                enum CodingKeys: String, CodingKey { case itemKind, items }
                init(from d: Decoder) throws {
                    let c = try d.container(keyedBy: CodingKeys.self)
                    itemKind = try c.decodeIfPresent(String.self, forKey: .itemKind)
                    // other sections (artists, footers) have other item shapes: skip them
                    let wanted = itemKind == "trackLockup" || itemKind == "containerDetailHeaderLockup"
                    items = wanted ? try c.decodeIfPresent([Item].self, forKey: .items) ?? [] : []
                }
            }
            struct Item: Decodable {
                let title: String?
                let artistName: String?
                let subtitleLinks: [Link]?
                let duration: Int?
                let trackCount: Int?
            }
            struct Link: Decodable { let title: String }
            let data: [Intent]
        }
        guard let json = script(html, id: "serialized-server-data"),
            let page = try? JSONDecoder().decode(Page.self, from: json), let body = page.data.first?.data
        else {
            throw AutoDJError(
                "Apple Music's page has no playlist in it: check the link and that the playlist is public "
                    + "(else the page has changed)")
        }
        let header = body.sections.first { $0.itemKind == "containerDetailHeaderLockup" }?.items.first
        let tracks = body.sections.filter { $0.itemKind == "trackLockup" }.flatMap(\.items).compactMap {
            t -> ExternalTrack? in
            guard let title = t.title else { return nil }
            let links = (t.subtitleLinks ?? []).map(\.title).filter { !$0.isEmpty }
            return ExternalTrack(
                title: title, artists: links.isEmpty ? [t.artistName].compactMap { $0 } : links, duration: t.duration)
        }
        if tracks.isEmpty { throw AutoDJError("Apple Music's page lists no tracks (is the playlist public?)") }
        return ExternalPlaylist(
            service: .appleMusic, name: header?.title ?? "Apple Music playlist", tracks: tracks,
            total: header?.trackCount)
    }

    // ---------------------------------------------------------------- track lists

    /// A pasted or saved track list: one "Artist - Title" per line (a title alone is fine), an
    /// M3U playlist's #EXTINF lines, or a table with a header (CSV or tab-separated, as Exportify,
    /// TuneMyMusic or Music's Export Playlist write) whose columns include a title and an artist.
    public static func text(_ s: String) -> ExternalPlaylist {
        let lines = s.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if let first = lines.first, let table = table(first, lines.dropFirst()) {
            return ExternalPlaylist(service: .text, name: "Track list", tracks: table)
        }
        var out: [ExternalTrack] = []
        for line in lines {
            var l = line
            if l.hasPrefix("#EXTINF:") {
                guard let comma = l.firstIndex(of: ",") else { continue }
                l = String(l[l.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
            } else if l.hasPrefix("#") || l.hasPrefix("/") || l.contains("://") {
                continue  // M3U directives and file paths
            }
            // "1. Artist - Title", "1) ..."
            l = l.replacing(/^\d{1,3}[.)]\s+/, with: "")
            if let r = l.firstRange(of: /\s+[-–—]\s+/) {
                let artist = String(l[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
                let title = String(l[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !title.isEmpty {
                    out.append(ExternalTrack(title: title, artists: artist.isEmpty ? [] : [artist]))
                    continue
                }
            }
            out.append(ExternalTrack(title: l, artists: []))
        }
        return ExternalPlaylist(service: .text, name: "Track list", tracks: out)
    }

    /// The rows of a table whose header names a title and an artist column, else nil.
    static func table(_ header: String, _ rows: ArraySlice<String>) -> [ExternalTrack]? {
        let sep: Character = header.contains("\t") ? "\t" : ","
        let cols = cells(header, sep).map { $0.lowercased() }
        guard cols.count > 1,
            let ti = ["track name", "title", "name", "song", "track"].lazy.compactMap({ cols.firstIndex(of: $0) })
                .first,
            let ai = ["artist name(s)", "artist name", "artist", "artists"].lazy.compactMap({ cols.firstIndex(of: $0) })
                .first
        else { return nil }
        return rows.compactMap { line in
            let c = cells(line, sep)
            guard ti < c.count, !c[ti].isEmpty else { return nil }
            let artist = ai < c.count ? c[ai] : ""
            return ExternalTrack(title: c[ti], artists: artist.isEmpty ? [] : [artist])
        }
    }

    /// One line's cells, with CSV quoting ("a, b" and "" for a quote).
    static func cells(_ line: String, _ sep: Character) -> [String] {
        var out: [String] = []
        var cur = ""
        var quoted = false
        var it = Array(line)[...]
        while let ch = it.popFirst() {
            if quoted {
                if ch == "\"" {
                    if it.first == "\"" {
                        cur.append("\"")
                        it.removeFirst()
                    } else {
                        quoted = false
                    }
                } else {
                    cur.append(ch)
                }
            } else if ch == "\"" && cur.isEmpty {
                quoted = true
            } else if ch == sep {
                out.append(cur.trimmingCharacters(in: .whitespaces))
                cur = ""
            } else {
                cur.append(ch)
            }
        }
        out.append(cur.trimmingCharacters(in: .whitespaces))
        return out
    }
}
