#if os(tvOS) || KYRO_STANDALONE_TESTS
import Foundation

/// Text-only catalog enrichment. Neither a station name nor a playback address is sent.
actor KyroRadioAlbumCatalog {
    static let shared = KyroRadioAlbumCatalog()
    static let musicBrainzKey = "kyro.tv.radio.musicBrainzMetadata"
    static let iTunesKey = "kyro.tv.radio.iTunesMetadata"
    static let xmPlaylistKey = "kyro.tv.radio.xmPlaylistMetadata"

    enum Provider: String, CaseIterable, Sendable {
        case musicBrainz, iTunes

        var interval: TimeInterval { self == .musicBrainz ? 2 : 4 }
    }

    struct Reply: Sendable {
        let data: Data
        let status: Int
        let retryAfter: String?
    }

    typealias Fetch = @Sendable (URLRequest) async throws -> Reply
    private let fetch: Fetch
    private let now: @Sendable () -> Date
    private var allowed: [Provider: Date] = [:]
    private var running = Set<Provider>()
    private var cache: [String: (album: String?, expiry: Date)] = [:]

    init(now: @escaping @Sendable () -> Date = { Date() }, fetch: @escaping Fetch = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return Reply(data: data, status: response.statusCode, retryAfter: response.value(forHTTPHeaderField: "Retry-After"))
    }) {
        self.now = now
        self.fetch = fetch
    }

    /// The listing is left alone if catalogs disagree within a provider, or the artist is unknown.
    func album(for track: KyroRadioTrack, providers: [Provider]) async -> String? {
        guard let artist = track.artist, !artist.isEmpty, track.album == nil else { return nil }
        for provider in providers {
            guard !Task.isCancelled else { return nil }
            if let found = await lookup(track, artist: artist, provider: provider) { return found }
        }
        return nil
    }

    private func lookup(_ track: KyroRadioTrack, artist: String, provider: Provider) async -> String? {
        // Preserve edition markers here: a live recording and the original may have different albums.
        let key = [provider.rawValue, artist.lowercased(), track.title.lowercased()].joined(separator: "\u{1F}")
        let date = now()
        if let entry = cache[key], entry.expiry > date { return entry.album }
        guard !running.contains(provider), (allowed[provider] ?? .distantPast) <= date,
              let url = Self.url(provider, artist: artist, title: track.title) else { return nil }
        running.insert(provider)
        defer { running.remove(provider) }
        allowed[provider] = date.addingTimeInterval(provider.interval)
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if provider == .musicBrainz {
            request.setValue("KyroX-tvOS/1.0.0 (https://github.com/jmargocubs/Kyro)", forHTTPHeaderField: "User-Agent")
        }
        guard let reply = try? await fetch(request), !Task.isCancelled else { return nil }
        if reply.status == 429 || reply.status == 503 {
            allowed[provider] = now().addingTimeInterval(Self.cooldown(reply.retryAfter, now: now()))
            return nil
        }
        guard reply.status == 200, let albums = Self.albums(reply.data, provider: provider, track: track) else { return nil }
        let names = Set(albums.map(Self.editionKey))
        let album = names.count == 1 ? albums.first : nil
        cache[key] = (album, now().addingTimeInterval(album == nil ? 3_600 : 7 * 86_400))
        if cache.count > 300, let oldest = cache.min(by: { $0.value.expiry < $1.value.expiry })?.key { cache[oldest] = nil }
        return album
    }

    static func cooldown(_ header: String?, now: Date) -> TimeInterval {
        guard let header else { return 60 }
        if let seconds = Double(header), seconds.isFinite { return max(60, seconds) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return max(60, formatter.date(from: header)?.timeIntervalSince(now) ?? 60)
    }

    private static func url(_ provider: Provider, artist: String, title: String) -> URL? {
        if provider == .iTunes {
            return KyroRadioArtworkLookup.searchURL(term: String((artist + " " + title).prefix(150)),
                                                     country: Locale.current.region?.identifier ?? "US")
        }
        func quoted(_ value: String) -> String {
            String(value.prefix(120)).replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        }
        var parts = URLComponents(string: "https://musicbrainz.org/ws/2/recording")
        parts?.queryItems = [.init(name: "query", value: "recording:\"\(quoted(title))\" AND artist:\"\(quoted(artist))\""),
                             .init(name: "fmt", value: "json"), .init(name: "limit", value: "10")]
        return parts?.url
    }

    private struct Brainz: Decodable {
        struct Recording: Decodable {
            struct Credit: Decodable { let name: String; let joinphrase: String? }
            struct Release: Decodable {
                struct Group: Decodable {
                    let title: String
                    let primaryType: String?
                    let secondaryTypes: [String]?
                    enum CodingKeys: String, CodingKey {
                        case title, primaryType = "primary-type", secondaryTypes = "secondary-types"
                    }
                }
                let status: String?
                let group: Group?
                enum CodingKeys: String, CodingKey { case status, group = "release-group" }
            }
            let title: String
            let credits: [Credit]
            let releases: [Release]?
            enum CodingKeys: String, CodingKey { case title, credits = "artist-credit", releases }
        }
        let recordings: [Recording]
    }

    private static func editionKey(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        return folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
    }

    private static func albums(_ data: Data, provider: Provider, track: KyroRadioTrack) -> [String]? {
        func matches(_ artist: String, _ title: String) -> Bool {
            guard let wanted = track.artist else { return false }
            return editionKey(artist) == editionKey(wanted) && editionKey(title) == editionKey(track.title)
        }
        switch provider {
        case .musicBrainz:
            guard let response = try? JSONDecoder().decode(Brainz.self, from: data) else { return nil }
            return response.recordings.filter { recording in
                matches(recording.credits.map { $0.name + ($0.joinphrase ?? "") }.joined(), recording.title)
            }.flatMap { $0.releases ?? [] }.compactMap { release in
                guard release.status?.lowercased() == "official", let group = release.group,
                      group.primaryType == "Album", group.secondaryTypes?.isEmpty == true, !group.title.isEmpty else { return nil }
                return group.title
            }
        case .iTunes:
            guard let response = try? JSONDecoder().decode(KyroITunesSearchResponse.self, from: data) else { return nil }
            return response.results.compactMap { song in
                guard let artist = song.artistName, let title = song.trackName, matches(artist, title),
                      let name = song.collectionName, !name.isEmpty, !name.hasSuffix(" - Single") else { return nil }
                return name
            }
        }
    }
}
#endif
