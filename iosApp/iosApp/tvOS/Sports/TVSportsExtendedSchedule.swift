#if os(tvOS) || KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

/// Verified tvOS-only schedule integration for extended sports disciplines (NCAAB, UFC, Formula 1,
/// NASCAR Cup Series) backed by verified ESPN public scoreboard routes (HTTP 200 confirmed).
/// Keeps `KyroSportLeague` and iOS targets untouched.
enum TVSportsExtendedScheduleRoute: String, CaseIterable, Sendable {
    case ncaab = "/apis/site/v2/sports/basketball/mens-college-basketball/scoreboard"
    case ufc = "/apis/site/v2/sports/mma/ufc/scoreboard"
    case f1 = "/apis/site/v2/sports/racing/f1/scoreboard"
    case nascarCup = "/apis/site/v2/sports/racing/nascar-premier/scoreboard"

    var discipline: TVSportsExtendedDiscipline {
        switch self {
        case .ncaab: return .ncaab
        case .ufc: return .combat
        case .f1, .nascarCup: return .motorsports
        }
    }

    var defaultSeriesTokens: [String] {
        switch self {
        case .ncaab: return []
        case .ufc: return ["ufc"]
        case .f1: return ["formula", "1"]
        case .nascarCup: return ["nascar"]
        }
    }

    var url: URL {
        URL(string: "https://site.api.espn.com\(rawValue)")!
    }
}

struct TVSportsExtendedScheduleResponse: Decodable, Sendable {
    struct Event: Decodable, Sendable {
        let id: String
        let name: String
        let shortName: String?
        let date: String
        let competitions: [Competition]?
    }

    struct Competition: Decodable, Sendable {
        let competitors: [Competitor]?
        let broadcasts: [Broadcast]?
        let status: Status?
    }

    struct Competitor: Decodable, Sendable {
        let team: Entity?
        let athlete: Entity?
    }

    struct Entity: Decodable, Sendable {
        let displayName: String?
        let shortDisplayName: String?
        let name: String?
    }

    struct Broadcast: Decodable, Sendable {
        let names: [String]?
    }

    struct Status: Decodable, Sendable {
        struct StatusType: Decodable, Sendable {
            let state: String?
        }
        let type: StatusType?
    }

    let events: [Event]?
}

enum TVSportsExtendedScheduleMapper {
    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseDate(_ value: String) -> Date? {
        isoBasic.date(from: value) ?? isoWithFractional.date(from: value)
    }

    /// Maps an ESPN extended scoreboard JSON payload into `TVSportsExtendedEvent` items ready
    /// for `TVSportsExtendedAdapter.assess(...)`.
    static func events(from data: Data, route: TVSportsExtendedScheduleRoute) throws -> [TVSportsExtendedEvent] {
        let decoded = try JSONDecoder().decode(TVSportsExtendedScheduleResponse.self, from: data)
        return (decoded.events ?? []).compactMap { map($0, route: route) }
    }

    static func map(_ event: TVSportsExtendedScheduleResponse.Event,
                    route: TVSportsExtendedScheduleRoute) -> TVSportsExtendedEvent? {
        guard let startTime = parseDate(event.date) else { return nil }
        let competition = event.competitions?.last
        let broadcast = competition?.broadcasts?.flatMap { $0.names ?? [] }
            .filter { !$0.isEmpty }.joined(separator: " / ")
        let normalizedBroadcast = (broadcast?.isEmpty == false) ? broadcast : nil

        switch route {
        case .ncaab:
            let names = (competition?.competitors ?? []).compactMap {
                $0.team?.shortDisplayName ?? $0.team?.displayName ?? $0.team?.name
            }
            guard names.count == 2 else { return nil }
            let sides = names.map { KyroSportsStreamMatcher.phraseTokens($0) }.filter { !$0.isEmpty }
            guard sides.count == 2 else { return nil }
            return TVSportsExtendedEvent(
                discipline: .ncaab, title: event.name, participants: sides,
                seriesTokens: [], eventPhrase: [], startTime: startTime,
                broadcast: normalizedBroadcast, isMainCard: true)

        case .ufc:
            var series = route.defaultSeriesTokens
            if let numMatch = event.name.uppercased().firstMatch(of: #/\bUFC\s+(\d{2,3})\b/#) {
                series = ["ufc", String(numMatch.output.1)]
            }
            var fighters = (competition?.competitors ?? []).compactMap {
                $0.athlete?.displayName ?? $0.athlete?.shortDisplayName ?? $0.team?.displayName
            }.compactMap { KyroSportsStreamMatcher.phraseTokens($0).last }.map { [$0] }
            if fighters.count != 2, let pairPart = event.name.components(separatedBy: ":").last {
                let split = pairPart
                    .replacingOccurrences(of: #"\s+(?:VS\.?|V\.?|VERSUS)\s+"#, with: "|",
                                          options: [.regularExpression, .caseInsensitive])
                    .split(separator: "|")
                if split.count == 2 {
                    fighters = split.compactMap { KyroSportsStreamMatcher.phraseTokens(String($0)).last }.map { [$0] }
                }
            }
            guard fighters.count == 2 else { return nil }
            return TVSportsExtendedEvent(
                discipline: .combat, title: event.name, participants: fighters,
                seriesTokens: series, eventPhrase: [], startTime: startTime,
                broadcast: normalizedBroadcast, isMainCard: true)

        case .f1, .nascarCup:
            let tokens = KyroSportsStreamMatcher.phraseTokens(event.name)
            let phrase: [String]
            if route == .f1, let gpIdx = tokens.firstIndex(of: "grand"), gpIdx > 0, gpIdx + 1 < tokens.count,
               tokens[gpIdx + 1] == "prix" {
                let prefixStart = max(0, gpIdx - 2)
                let rawPrefix = Array(tokens[prefixStart..<gpIdx]).filter { !["airways", "etihad", "rolex", "heineken", "aramco", "pirelli", "qatar", "crypto", "lenovo", "aws"].contains($0) }
                phrase = (rawPrefix.isEmpty ? [tokens[gpIdx - 1]] : rawPrefix) + ["grand", "prix"]
            } else {
                phrase = tokens.filter { !["nascar", "cup", "series", "at", "formula", "1", "f1"].contains($0) }
            }
            guard !phrase.isEmpty else { return nil }
            return TVSportsExtendedEvent(
                discipline: .motorsports, title: event.name, participants: [],
                seriesTokens: route.defaultSeriesTokens, eventPhrase: phrase,
                startTime: startTime, broadcast: normalizedBroadcast, isMainCard: true)
        }
    }
}

/// Bounded read-only tvOS client for fetching verified extended ESPN scoreboards.
final class TVSportsExtendedScheduleClient: @unchecked Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchEvents(for route: TVSportsExtendedScheduleRoute) async throws -> [TVSportsExtendedEvent] {
        var request = URLRequest(url: route.url)
        request.timeoutInterval = 8
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              data.count <= 2 * 1024 * 1024 else { return [] }
        return try TVSportsExtendedScheduleMapper.events(from: data, route: route)
    }
}
#endif
