// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT

import Foundation
import Testing

@testable import AutoDJKit

@Suite struct PlaylistImportTests {
    func page(_ name: String) throws -> String {
        try String(contentsOfFile: fixture("import/\(name)"), encoding: .utf8)
    }

    @Test func sources() throws {
        #expect(
            try PlaylistImport.source("https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M?si=abc")
                == .spotify(id: "37i9dQZF1DXcBWIGoYBM5M"))
        #expect(
            try PlaylistImport.source("https://open.spotify.com/intl-de/playlist/37i9dQZF1DXcBWIGoYBM5M")
                == .spotify(id: "37i9dQZF1DXcBWIGoYBM5M"))
        #expect(try PlaylistImport.source(" spotify:playlist:abc\n") == .spotify(id: "abc"))
        let apple = "https://music.apple.com/gb/playlist/dance-xl/pl.6bf4415b83ce4f3789614ac4c3675740"
        #expect(try PlaylistImport.source(apple) == .appleMusic(URL(string: apple)!))
        #expect(try PlaylistImport.source("Avicii - Levels") == .text("Avicii - Levels"))
        #expect(throws: AutoDJError.self) { try PlaylistImport.source("https://open.spotify.com/album/4LH4d3cO") }
        #expect(throws: AutoDJError.self) { try PlaylistImport.source("https://music.apple.com/gb/album/x/1") }
        #expect(throws: AutoDJError.self) {
            try PlaylistImport.source("https://www.beatport.com/chart/house-heat/123")
        }
        #expect(throws: AutoDJError.self) { try PlaylistImport.source("https://example.com/list") }
    }

    @Test func spotifyEmbedPage() throws {
        let pl = try PlaylistImport.spotify(html: try page("spotify-playlist.html"))
        #expect(pl.service == .spotify)
        #expect(pl.name == "Today’s Top Hits")
        #expect(pl.tracks.count == 3)
        #expect(!pl.truncated)
        #expect(pl.tracks[0].title == "VOGUE (feat. Tame Impala & FKA Twigs)")
        #expect(pl.tracks[0].artists == ["Don Toliver", "Tame Impala", "FKA twigs"])
        #expect(pl.tracks[1].artists.last == "King Gizzard & The Lizard Wizard")
        #expect(pl.tracks[0].duration == 187906)
        #expect(throws: AutoDJError.self) { try PlaylistImport.spotify(html: "<html></html>") }
    }

    @Test func spotifyFullPageMayBeTruncated() throws {
        let item = #"{"title":"T","subtitle":"A"}"#
        let list = Array(repeating: item, count: PlaylistImport.spotifyLimit).joined(separator: ",")
        let html =
            #"<script id="__NEXT_DATA__" type="application/json">{"props":{"pageProps":{"state":{"data":"#
            + #"{"entity":{"type":"playlist","name":"Big","trackList":["# + list + "]}}}}}}</script>"
        let pl = try PlaylistImport.spotify(html: html)
        #expect(pl.tracks.count == 100)
        #expect(pl.truncated)
    }

    @Test func appleMusicPage() throws {
        let html = try page("apple-music-playlist.html")
        let pl = try PlaylistImport.appleMusic(html: html)
        #expect(pl.service == .appleMusic)
        #expect(pl.name == "Today’s Hits")
        #expect(pl.tracks.count == 3)
        #expect(pl.total == 50)
        #expect(pl.truncated)  // the fixture keeps 3 of the playlist's 50 tracks
        #expect(pl.tracks[0].title == "VOGUE (feat. Tame Impala & FKA twigs)")
        #expect(pl.tracks[0].artists == ["Don Toliver"])
        #expect(pl.tracks[1].artists == ["ADÉLA"])
        let whole = try PlaylistImport.appleMusic(
            html: html.replacingOccurrences(of: "\"trackCount\": 50", with: "\"trackCount\": 3"))
        #expect(!whole.truncated)
        #expect(throws: AutoDJError.self) { try PlaylistImport.appleMusic(html: "<html></html>") }
    }

    @Test func pastedLines() {
        let pl = PlaylistImport.text(
            """
            Avicii - Levels (Original Mix)
            2. Fisher – Losing It

            # a comment
            /Music/x.mp3
            #EXTINF:231,Loleatta Holloway - Love Sensation
            Strobe
            """)
        #expect(
            pl.tracks == [
                ExternalTrack(title: "Levels (Original Mix)", artists: ["Avicii"]),
                ExternalTrack(title: "Losing It", artists: ["Fisher"]),
                ExternalTrack(title: "Love Sensation", artists: ["Loleatta Holloway"]),
                ExternalTrack(title: "Strobe", artists: []),
            ])
    }

    @Test func tables() {
        let csv = PlaylistImport.text(
            #"""
            "Track URI","Track Name","Artist Name(s)","Album Name"
            "spotify:track:1","Levels - Radio Edit","Avicii","Levels"
            "spotify:track:2","Say ""Hello""","Deep Dish, Stevie Nicks",""
            """#)
        #expect(
            csv.tracks == [
                ExternalTrack(title: "Levels - Radio Edit", artists: ["Avicii"]),
                ExternalTrack(title: "Say \"Hello\"", artists: ["Deep Dish, Stevie Nicks"]),
            ])
        let tsv = PlaylistImport.text("Name\tArtist\tAlbum\nLosing It\tFISHER\tLosing It\n")
        #expect(tsv.tracks == [ExternalTrack(title: "Losing It", artists: ["FISHER"])])
    }
}

@Suite struct TrackMatchTests {
    func lib(_ id: String, _ title: String, _ artist: String, _ a: LibraryTrack.Analysis = .analysed) -> LibraryTrack {
        LibraryTrack(id: id, title: title, artist: artist, analysis: a)
    }

    func one(_ title: String, _ artists: [String], _ library: [LibraryTrack]) -> ImportMatch {
        TrackMatch.match(
            ExternalPlaylist(service: .text, name: "", tracks: [ExternalTrack(title: title, artists: artists)]),
            library: library)[0]
    }

    @Test func songs() {
        let s = TrackMatch.song(title: "Titanium (feat. Sia) [Tiësto Remix]", artists: ["David Guetta"])
        #expect(s.base == "titanium")
        #expect(s.artists == ["david guetta", "sia"])
        #expect(s.version == ["tiesto"])
        let r = TrackMatch.song(title: "Levels - Radio Edit", artists: ["Avicii"])
        #expect(r.base == "levels" && r.version.isEmpty)
        // a dash that isn't a mix name stays in the title
        #expect(TrackMatch.song(title: "Hold On - Let Go", artists: []).base == "hold on let go")
        #expect(TrackMatch.song(title: "Don’t You Worry Child", artists: []).base == "dont you worry child")
        #expect(TrackMatch.song(title: "Body & Soul feat. X", artists: []).base == "body and soul")
        #expect(TrackMatch.song(title: "The Sound (2012 Remaster)", artists: []).version.isEmpty)
        // a bracket without a mix word is part of the title, left out on both sides
        let easy = TrackMatch.song(title: "So Easy (To Fall In Love) (Ronan Remix)", artists: [])
        #expect(easy.base == "so easy" && easy.version == ["ronan"])
        #expect(TrackMatch.names("Calvin Harris x Dua Lipa & The Weeknd") == ["calvin harris", "dua lipa", "weeknd"])
    }

    @Test func findsTheSameMix() {
        let library = [
            lib("1", "Levels (Original Mix)", "Avicii"),
            lib("2", "Levels (Skrillex Remix)", "Avicii"),
            lib("3", "Levels (Extended Mix)", "Avicii", .missing),
            lib("4", "Levels", "Someone Else"),
        ]
        let m = one("Levels - Radio Edit", ["Avicii"], library)
        #expect(m.status == .found)
        #expect(m.tracks == ["1", "3"])  // analysed first
        let r = one("Levels (Skrillex Remix)", ["Avicii", "Skrillex"], library)
        #expect(r.status == .found && r.tracks == ["2"])
    }

    @Test func extendedMixesFirst() {
        let library = [lib("1", "Losing It (Original Mix)", "FISHER"), lib("2", "Losing It (Extended Mix)", "Fisher")]
        #expect(one("Losing It", ["FISHER"], library).tracks == ["2", "1"])
    }

    @Test func titleBracketsAndTypos() {
        let library = [
            lib("1", "So Easy (To Fall In Love) (Original Mix)", "Olivia Dean"),
            lib("2", "Hear Me (Orignal Mix)", "Kolter"),
        ]
        #expect(one("So Easy (To Fall In Love)", ["Olivia Dean"], library).tracks == ["1"])
        #expect(one("So Easy", ["Olivia Dean"], library).tracks == ["1"])
        #expect(one("Hear Me - Extended Mix", ["Kolter"], library).status == .found)
    }

    @Test func otherVersionsAreReportedNotPicked() {
        let library = [lib("1", "Losing It (Original Mix)", "FISHER")]
        let m = one("Losing It - Dom Dolla Remix", ["FISHER", "Dom Dolla"], library)
        #expect(m.status == .otherVersion && m.tracks == ["1"])
        let o = one("Losing It", ["FISHER"], [lib("2", "Losing It (Dom Dolla Remix)", "FISHER")])
        #expect(o.status == .otherVersion)
        let pl = ExternalPlaylist(service: .text, name: "", tracks: [m.source])
        #expect(TrackMatch.picks(TrackMatch.match(pl, library: library)).isEmpty)
    }

    @Test func artistsAndAccents() {
        let library = [lib("1", "Adagio for Strings (Original Mix)", "Tiësto"), lib("2", "Halcyon", "Above & Beyond")]
        #expect(one("Adagio For Strings", ["Tiesto"], library).tracks == ["1"])
        #expect(one("Halcyon", ["Above & Beyond"], library).status == .found)
        // the song is there, but by another artist
        #expect(one("Adagio for Strings", ["Samuel Barber"], library).status == .missing)
        // featured artists count, on either side
        #expect(one("Strings (feat. Tiësto)", ["Somebody"], [lib("3", "Strings", "Tiesto")]).status == .found)
        // a title alone matches any artist
        #expect(one("Halcyon", [], library).status == .found)
    }

    @Test func picksInOrderOnce() {
        let library = [lib("1", "A", "X"), lib("2", "B", "X")]
        let pl = ExternalPlaylist(
            service: .text, name: "",
            tracks: [
                ExternalTrack(title: "B", artists: ["X"]), ExternalTrack(title: "Missing", artists: ["X"]),
                ExternalTrack(title: "A", artists: ["X"]), ExternalTrack(title: "B (Extended Mix)", artists: ["X"]),
            ])
        let ms = TrackMatch.match(pl, library: library)
        #expect(ms.map(\.status) == [.found, .missing, .found, .found])
        #expect(TrackMatch.picks(ms) == ["2", "1"])
    }

    @Test func beatportSearches() {
        let t = ExternalTrack(title: "Titanium (feat. Sia) [Tiësto Remix]", artists: ["David Guetta", "Sia"])
        #expect(
            TrackMatch.beatportSearch(t).absoluteString
                == "https://www.beatport.com/search/tracks?q=David%20Guetta%20Titanium%20Ti%C3%ABsto%20Remix")
        let r = ExternalTrack(title: "Levels - Radio Edit", artists: ["Avicii"])
        #expect(
            TrackMatch.beatportSearch(r).absoluteString == "https://www.beatport.com/search/tracks?q=Avicii%20Levels")
        let k = ExternalTrack(title: "This One Is For All The Ravers", artists: ["KI/KI"])
        #expect(
            TrackMatch.beatportSearch(k).absoluteString.hasPrefix(
                "https://www.beatport.com/search/tracks?q=KI%2FKI%20This"))
    }
}
