#if os(tvOS) || KYRO_SPORTS_RANKING_HOST_TESTS
import CryptoKit
import Foundation

/// Sports Intelligence Engine 2.0 (tvOS) — Batch 1 Foundation.
///
/// Separates canonical entity/network resolution, sport-specific adapters, multi-evidence
/// corroboration, provider-scoped explicit confirmation patterns, and unified manual candidate
/// ranking from the legacy single-path matcher. Never transmits provider data off-device and
/// never promotes passive playback or uncorroborated fuzzy matches to automatic playback.

// MARK: - Canonical Entity & Network Registry

enum TVSportsEntityRegistry {
    struct CanonicalNetwork: Hashable, Sendable {
        let id: String
        let displayName: String
        let phrases: [[String]]
    }

    struct SportAdapter: Hashable, Sendable {
        let leagueID: String
        let sportFamily: String
        let supportsBroadcastCorroboration: Bool
        let supportsSummaryCorroboration: Bool
        let supportsDoubles: Bool
        let supportsInitialCorroboration: Bool
    }

    static func adapter(for league: KyroSportLeague) -> SportAdapter {
        switch league {
        case .nfl:
            return .init(leagueID: "nfl", sportFamily: "american_football",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: false, supportsInitialCorroboration: false)
        case .mlb:
            return .init(leagueID: "mlb", sportFamily: "baseball",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: false, supportsInitialCorroboration: false)
        case .nba:
            return .init(leagueID: "nba", sportFamily: "basketball",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: false, supportsInitialCorroboration: false)
        case .nhl:
            return .init(leagueID: "nhl", sportFamily: "ice_hockey",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: false, supportsInitialCorroboration: false)
        case .collegeFootball:
            return .init(leagueID: "ncaaf", sportFamily: "american_football",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: false, supportsInitialCorroboration: false)
        case .soccer:
            return .init(leagueID: "soccer", sportFamily: "soccer",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: false, supportsInitialCorroboration: false)
        case .atp:
            return .init(leagueID: "atp", sportFamily: "tennis",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: true, supportsInitialCorroboration: true)
        case .wta:
            return .init(leagueID: "wta", sportFamily: "tennis",
                         supportsBroadcastCorroboration: true, supportsSummaryCorroboration: true,
                         supportsDoubles: true, supportsInitialCorroboration: true)
        }
    }

    /// Canonical national, regional, streaming, and international sports networks.
    static let networks: [CanonicalNetwork] = {
        let raw: [(String, String, [String])] = [
            ("espn", "ESPN", ["espn", "espn hd", "espn fhd", "espn 4k", "espn uhd"]),
            ("espn2", "ESPN2", ["espn2", "espn 2"]),
            ("espnu", "ESPNU", ["espnu", "espn u"]),
            ("espnews", "ESPNews", ["espnews", "espn news"]),
            ("espn_plus", "ESPN+", ["espn+", "espn plus", "espnplus"]),
            ("espn_deportes", "ESPN Deportes", ["espn deportes"]),
            ("abc", "ABC", ["abc"]),
            ("cbs", "CBS", ["cbs"]),
            ("cbssn", "CBS Sports Network", ["cbssn", "cbs sports network", "cbs sports net", "cbs sports"]),
            ("nbc", "NBC", ["nbc", "nbc4k", "nbcuhd", "nbcfhd", "nbchd"]),
            ("nbcsn", "NBC Sports", ["nbc sports", "nbcsn"]),
            ("peacock", "Peacock", ["peacock"]),
            ("fox", "FOX", ["fox"]),
            ("fs1", "FS1", ["fs1", "fox sports 1"]),
            ("fs2", "FS2", ["fs2", "fox sports 2"]),
            ("fox_deportes", "FOX Deportes", ["fox deportes"]),
            ("tnt", "TNT", ["tnt"]),
            ("tbs", "TBS", ["tbs"]),
            ("trutv", "truTV", ["trutv", "tru tv"]),
            ("nfl_network", "NFL Network", ["nfl network", "nfl net", "nfln"]),
            ("nfl_redzone", "NFL RedZone", ["nfl redzone", "redzone"]),
            ("nba_tv", "NBA TV", ["nba tv", "nbatv"]),
            ("nhl_network", "NHL Network", ["nhl network", "nhl net", "nhln"]),
            ("mlb_network", "MLB Network", ["mlb network", "mlb net", "mlbn"]),
            ("sec_network", "SEC Network", ["sec network", "secn"]),
            ("acc_network", "ACC Network", ["acc network", "accn"]),
            ("btn", "Big Ten Network", ["big ten network", "btn"]),
            ("tennis_channel", "Tennis Channel", ["tennis channel", "tc plus", "tennis channel plus"]),
            ("yes", "YES Network", ["yes network", "yes"]),
            ("nesn", "NESN", ["nesn"]),
            ("sny", "SNY", ["sny"]),
            ("msg", "MSG", ["msg", "msg network"]),
            ("masn", "MASN", ["masn"]),
            ("marquee", "Marquee Sports", ["marquee sports", "marquee"]),
            ("fanduel_sports", "FanDuel Sports Network", ["fanduel sports", "bally sports"]),
            ("spectrum_sportsnet", "Spectrum SportsNet", ["spectrum sportsnet", "sportsnet la"]),
            ("prime_video", "Prime Video", ["prime video", "amazon prime", "tnf prime"]),
            ("apple_tv", "Apple TV+", ["apple tv", "mls season pass"]),
            ("paramount_plus", "Paramount+", ["paramount+", "paramount plus"]),
            ("universo", "Universo", ["universo", "universo4k", "universohd"]),
            ("telemundo", "Telemundo", ["telemundo"]),
            ("tudn", "TUDN", ["tudn", "univision"]),
            ("sky_sports", "Sky Sports", ["sky sports", "sky sport", "sky sports f1", "sky f1"]),
            ("tnt_sports_uk", "TNT Sports", ["tnt sports", "bt sport"]),
            ("dazn", "DAZN", ["dazn"]),
            ("bein_sports", "beIN Sports", ["bein sports", "bein sport", "bein"]),
            ("eurosport", "Eurosport", ["eurosport"]),
            ("canal_plus", "Canal+", ["canal+", "canal plus"]),
            ("movistar", "Movistar", ["movistar", "m+ laliga", "laliga tv"]),
            ("tsn", "TSN", ["tsn"]),
            ("sportsnet", "Sportsnet", ["sportsnet", "sn1", "sn360"]),
            ("supersport", "SuperSport", ["supersport"]),
            ("viaplay", "Viaplay", ["viaplay"]),
            ("usa_network", "USA Network", ["usa network", "usa net"]),
            ("ppv", "PPV", ["ppv", "ufc ppv", "boxing ppv"])
        ]
        return raw.map { id, name, aliases in
            var phrases: [[String]] = []
            for alias in aliases {
                let tokens = KyroSportsStreamMatcher.phraseTokens(alias)
                if !tokens.isEmpty, !phrases.contains(tokens) { phrases.append(tokens) }
            }
            return CanonicalNetwork(id: id, displayName: name, phrases: phrases)
        }
    }()

    /// Resolves canonical network IDs named in an ESPN/provider broadcast string (e.g. "ESPN / TNT").
    static func networkIDs(inBroadcast broadcast: String?) -> Set<String> {
        guard let broadcast, !broadcast.isEmpty else { return [] }
        var matched = Set<String>()
        for part in broadcast.split(whereSeparator: { "/,&+".contains($0) }) {
            let tokens = KyroSportsStreamMatcher.phraseTokens(String(part))
            guard !tokens.isEmpty else { continue }
            for network in networks {
                if network.phrases.contains(where: { KyroSportsStreamMatcher.contains($0, in: tokens) }) {
                    matched.insert(network.id)
                }
            }
        }
        return matched
    }

    /// Resolves canonical network IDs present in a channel's name or category.
    static func networkIDs(inChannel channel: LiveTVChannel) -> Set<String> {
        let tokens = KyroSportsStreamMatcher.phraseTokens(channel.name + " " + channel.category)
        guard !tokens.isEmpty else { return [] }
        var matched = Set<String>()
        for network in networks {
            if network.phrases.contains(where: { KyroSportsStreamMatcher.contains($0, in: tokens) }) {
                matched.insert(network.id)
            }
        }
        return matched
    }

    /// True when the channel matches at least one canonical network listed for the event.
    static func channelMatchesBroadcaster(_ channel: LiveTVChannel, broadcast: String?) -> Bool {
        let expected = networkIDs(inBroadcast: broadcast)
        guard !expected.isEmpty else { return false }
        return !expected.isDisjoint(with: networkIDs(inChannel: channel))
    }

    /// Affiliate/sub-network family mapping for cross-slate broadcaster intelligence (manual ranking only).
    static func affiliateFamily(for networkID: String) -> String {
        switch networkID {
        case "espn", "espn2", "espnu", "espnews", "espn_plus", "espn_deportes": return "espn_family"
        case "fox", "fs1", "fs2", "fox_deportes": return "fox_family"
        case "cbs", "cbssn", "paramount_plus": return "cbs_family"
        case "nbc", "nbcsn", "peacock", "usa_network", "telemundo", "universo": return "nbc_family"
        case "tnt", "tbs", "trutv": return "wbd_family"
        default: return networkID
        }
    }

    /// Extracts ONLY explicitly evidenced feed tags (quality, language, home/away) from channel
    /// metadata and measured summary. Never guesses or fabricates labels.
    static func evidencedFeedTags(channel: LiveTVChannel, measuredHeight: Int? = nil,
                                  measuredFPS: Double? = nil) -> [String] {
        var tags: [String] = []
        let tokens = Set(KyroSportsStreamMatcher.phraseTokens(channel.name + " " + channel.category))
        if let h = measuredHeight, h >= 2160 { tags.append("4K") }
        else if let h = measuredHeight, h >= 1080 { tags.append("1080p") }
        else if let h = measuredHeight, h >= 720 { tags.append("720p") }
        else if tokens.contains("4k") || tokens.contains("uhd") { tags.append("4K") }
        else if tokens.contains("fhd") || tokens.contains("1080p") { tags.append("1080p") }
        if let fps = measuredFPS, fps >= 55 { tags.append("60fps") }
        if tokens.contains("home") { tags.append("Home Feed") }
        else if tokens.contains("away") { tags.append("Away Feed") }
        if let lang = tokens.lazy.compactMap({ KyroSportsStreamMatcher.languageTags[$0] }).first {
            tags.append(lang.uppercased())
        }
        return tags
    }
}

/// Freshness- and completeness-checked live slate context for cross-slate broadcaster exclusivity.
struct TVSportsSlateContext: Sendable {
    let liveGames: [KyroSportsGame]
    let fetchedAt: Date
    let isComplete: Bool
    let maxAge: TimeInterval

    init(liveGames: [KyroSportsGame], fetchedAt: Date = .now, isComplete: Bool = true, maxAge: TimeInterval = 5 * 60) {
        self.liveGames = liveGames
        self.fetchedAt = fetchedAt
        self.isComplete = isComplete
        self.maxAge = maxAge
    }

    func isUsable(at now: Date) -> Bool {
        isComplete && !liveGames.isEmpty && abs(now.timeIntervalSince(fetchedAt)) <= maxAge
    }
}

/// Local, bounded, privacy-preserving structural miss telemetry recorded ONLY on explicit user
/// confirmations of unverified leads. Stores gate reason codes and boolean evidence presence only:
/// zero raw titles, URLs, credentials, event/player names, or account data; never leaves device.
struct TVSanitizedMissTelemetryEntry: Codable, Equatable, Sendable {
    let league: String
    let abstainReason: String
    let hadEPG: Bool
    let hadDatedKickoff: Bool
    let hadBroadcasterMatch: Bool
    let hadFuzzyMatch: Bool
    let dayBucket: String
}

final class TVSanitizedMissTelemetryStore {
    private static let dataKey = "kyro.tv.sanitizedMissTelemetry.v1"
    private static let maxEntries = 64
    private static let retentionDays = 30
    private let defaults: UserDefaults
    private var entries: [TVSanitizedMissTelemetryEntry]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        entries = defaults.data(forKey: Self.dataKey)
            .flatMap { try? JSONDecoder().decode([TVSanitizedMissTelemetryEntry].self, from: $0) } ?? []
    }

    func recordExplicitConfirmation(
        league: KyroSportLeague,
        evidence: TVSportsCandidateEvidence,
        now: Date = .now
    ) {
        guard !evidence.isVerified else { return }
        let reason: String
        if evidence.isFuzzyLead { reason = "fuzzyLead" }
        else if evidence.hasExpiredGuide { reason = "expiredGuide" }
        else if evidence.matchesListedBroadcaster && !evidence.hasFreshGuide && !evidence.hasDatedKickoff { reason = "broadcasterOnly" }
        else if evidence.hasFreshGuide { reason = "summaryOrWeakGuide" }
        else if !evidence.hasDatedKickoff { reason = "undatedSlot" }
        else { reason = "otherUnverified" }
        let entry = TVSanitizedMissTelemetryEntry(
            league: league.rawValue,
            abstainReason: reason,
            hadEPG: evidence.hasFreshGuide || evidence.hasExpiredGuide,
            hadDatedKickoff: evidence.hasDatedKickoff,
            hadBroadcasterMatch: evidence.matchesListedBroadcaster,
            hadFuzzyMatch: evidence.isFuzzyLead,
            dayBucket: Self.dayBucket(for: now)
        )
        prune(now: now)
        entries.append(entry)
        if entries.count > Self.maxEntries { entries = Array(entries.suffix(Self.maxEntries)) }
        persist()
    }

    func allEntries(now: Date = .now) -> [TVSanitizedMissTelemetryEntry] {
        prune(now: now)
        return entries
    }

    func summaryByReason(now: Date = .now) -> [String: Int] {
        var counts: [String: Int] = [:]
        for item in allEntries(now: now) { counts[item.abstainReason, default: 0] += 1 }
        return counts
    }

    func clearAll() {
        entries.removeAll()
        defaults.removeObject(forKey: Self.dataKey)
    }

    private func prune(now: Date) {
        let cutoff = Self.dayBucket(for: now.addingTimeInterval(-Double(Self.retentionDays) * 86_400))
        entries = entries.filter { $0.dayBucket >= cutoff }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Self.dataKey) }
    }

    private static func dayBucket(for date: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }
}

// MARK: - Provider-Specific Learned Confirmation Patterns (Explicit Only)

/// Privacy-preserving, salted, provider-scoped channel-pattern memory learned ONLY from explicit
/// user confirmations ("Confirm Match"). Never populated by passive playback or stream metrics,
/// never stores raw channel names/URLs/credentials, and used solely to boost manual candidate
/// ranking (never automatic playback).
final class TVProviderPatternStore {
    private static let dataKey = "kyro.tv.providerConfirmationPatterns.v1"
    private static let saltKey = "kyro.tv.providerConfirmationPatterns.salt.v1"
    private static let maxEntries = 128
    private let defaults: UserDefaults
    private let salt: String
    private var counts: [String: Int]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        salt = defaults.string(forKey: Self.saltKey) ?? UUID().uuidString
        defaults.set(salt, forKey: Self.saltKey)
        counts = defaults.data(forKey: Self.dataKey)
            .flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]
    }

    func recordConfirmation(channel: LiveTVChannel, providerID: UUID, league: KyroSportLeague) {
        for key in patternDigests(for: channel, providerID: providerID, league: league) {
            counts[key] = min(10, (counts[key] ?? 0) + 1)
        }
        if counts.count > Self.maxEntries {
            let kept = counts.sorted { $0.value > $1.value }.prefix(Self.maxEntries)
            counts = Dictionary(uniqueKeysWithValues: Array(kept))
        }
        persist()
    }

    func revokeConfirmation(channel: LiveTVChannel, providerID: UUID, league: KyroSportLeague) {
        for key in patternDigests(for: channel, providerID: providerID, league: league) {
            let next = (counts[key] ?? 0) - 1
            if next <= 0 { counts.removeValue(forKey: key) } else { counts[key] = next }
        }
        persist()
    }

    /// Bounded manual-ranking boost (0...15) from prior explicit confirmations on this provider.
    func manualRankingBoost(for channel: LiveTVChannel, providerID: UUID, league: KyroSportLeague) -> Int {
        let total = patternDigests(for: channel, providerID: providerID, league: league)
            .reduce(0) { $0 + (counts[$1] ?? 0) }
        return min(15, total * 5)
    }

    static func normalizedPrefix(of channelName: String) -> String? {
        let rawPrefix = channelName.components(separatedBy: ":").first ?? channelName
        let tokens = KyroSportsStreamMatcher.phraseTokens(rawPrefix)
            .filter { $0.contains(where: \.isLetter) }
            .prefix(2)
        guard !tokens.isEmpty else { return nil }
        return tokens.joined(separator: " ")
    }

    private func patternDigests(for channel: LiveTVChannel, providerID: UUID, league: KyroSportLeague) -> [String] {
        var keys: [String] = []
        let category = KyroSportsStreamMatcher.phraseTokens(channel.category).prefix(3).joined(separator: " ")
        if !category.isEmpty {
            keys.append(digest("cat|\(providerID.uuidString)|\(league.rawValue)|\(category)"))
        }
        if let prefix = Self.normalizedPrefix(of: channel.name) {
            keys.append(digest("pfx|\(providerID.uuidString)|\(league.rawValue)|\(prefix)"))
        }
        return keys
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(counts) {
            defaults.set(data, forKey: Self.dataKey)
        }
    }

    private func digest(_ payload: String) -> String {
        Data(SHA256.hash(data: Data((salt + ":" + payload).utf8))).base64EncodedString()
    }
}

// MARK: - Multi-Evidence Fusion, Availability States & Unified Candidate Ranking

enum TVSportsAvailabilityState: Equatable, Sendable {
    case verified
    case uncertain
    case noCandidate
    case unavailable(reason: String)
}

struct TVSportsCandidateEvidence: Equatable, Sendable {
    let channelID: String
    let isVerified: Bool
    let isMultiEvidenceCorroborated: Bool
    let isFuzzyLead: Bool
    let matchesListedBroadcaster: Bool
    let hasDatedKickoff: Bool
    let hasFreshGuide: Bool
    let hasExpiredGuide: Bool
    let matchesLeagueOrCategory: Bool
    let providerPatternBoost: Int
    let rankScore: Int
    let label: String
}

struct TVSportsIntelligenceOutput: Equatable, Sendable {
    let availability: TVSportsAvailabilityState
    let verifiedFeeds: [KyroSportsStreamMatch]
    /// Ranked manual candidates (always populated when non-empty, even when verified feeds exist).
    let rankedManualCandidates: [KyroSportsStreamMatch]
    let evidenceByChannelID: [String: TVSportsCandidateEvidence]
}

enum TVSportsIntelligenceEngine {
    /// Checks whether an otherwise-abstained deterministic candidate has independent multi-evidence
    /// corroboration strong enough for automatic playback without raising false autoplay:
    /// 1. Fresh, tight-timing guide whose summary names both strong participants AND channel matches
    ///    the event's listed canonical broadcast network (zero conflicts).
    /// 2. Live singles tennis slot with unique surnames, matching tournament, exact zoned kickoff,
    ///    both sides matching `initial + surname`, AND channel matches the event's listed broadcaster.
    static func hasMultiEvidenceCorroboration(
        _ match: KyroSportsStreamMatch,
        game: KyroSportsGame,
        originalStartTime: Date? = nil,
        doubleheaderNumber: Int? = nil,
        now: Date
    ) -> Bool {
        let adapter = TVSportsEntityRegistry.adapter(for: game.league)
        guard adapter.supportsBroadcastCorroboration,
              !game.isStartTimeTBD, let start = game.startTime,
              TVSportsEntityRegistry.channelMatchesBroadcaster(match.channel, broadcast: game.broadcast)
        else { return false }
        // Doubleheader guard: never cross-wire Game 1 and Game 2.
        if let expectedGame = doubleheaderNumber,
           let channelGame = TVSmartStreamSelection.doubleheaderGameNumber(in: match.channel.name + " " + (match.program?.title ?? "")),
           expectedGame != channelGame {
            return false
        }

        let context = KyroSportsStreamMatcher.MatchContext(game: game)
        switch match.source {
        case .guide:
            guard adapter.supportsSummaryCorroboration, !match.isStale,
                  let program = match.program, program.isAiring(at: now),
                  let timing = KyroSportsStreamMatcher.timing(of: program, game: game, now: now),
                  timing.isTight else { return false }
            let headline = KyroSportsStreamMatcher.analyze(program.title, context: context)
            guard !headline.isRejected else { return false }
            let channelEvidence = KyroSportsStreamMatcher.channelContextEvidence(match.channel, context: context)
            guard !channelEvidence.isRejected else { return false }
            guard let summary = program.summary else { return false }
            let summaryEvidence = KyroSportsStreamMatcher.analyze(String(summary.prefix(280)), context: context)
            return summaryEvidence.bothSides && summaryEvidence.strongSides == 2
                && summaryEvidence.matchup && !summaryEvidence.isRejected

        case .channelName:
            guard game.status.isLive,
                  (-15 * 60...6 * 3_600).contains(now.timeIntervalSince(start)) else { return false }
            let name = KyroSportsStreamMatcher.analyze(match.channel.name, context: context)
            let category = KyroSportsStreamMatcher.analyze(match.channel.category, context: context)
            guard !name.isRejected, !category.isRejected else { return false }
            guard KyroSportsEventNameDate.check(match.channel.name, event: start) != .conflicts else { return false }
            // Path C: Undated strong matchup channel on the canonical listed broadcaster during
            // the live window (non-tennis team sports; tennis still requires tournament + kickoff).
            if game.league != .atp && game.league != .wta {
                return name.bothSides && name.strongSides == 2 && name.matchup
                    && (name.mentionsLeague || category.mentionsLeague)
            }
            // Path E (Rain-delay / Reschedule > ±15m up to 4h, corroborated by canonical broadcaster
            // + tournament + both full players, checking revised or original scheduled start).
            let referenceStarts = [start, originalStartTime].compactMap { $0 }
            let rainDelayAgrees = referenceStarts.contains { ref in
                guard let delta = TVSmartStreamSelection.zonedKickoffDelta(match.channel.name, from: ref) else { return false }
                return delta <= 4 * 3_600
            }
            // Path B: Live singles tennis both-initials or rain-delayed slot corroborated by canonical broadcaster.
            guard adapter.supportsInitialCorroboration, game.isSingles else { return false }
            let words = Set(KyroSportsStreamMatcher.phraseTokens(match.channel.name + " " + match.channel.category))
            guard !words.contains("doubles"),
                  !words.contains(game.league == .atp ? "wta" : "atp") else { return false }
            let kickoff = TVSmartStreamSelection.tennisKickoff(match.channel.name, at: start)
            let prefixSource: String
            if kickoff.agrees {
                prefixSource = kickoff.prefix
            } else if rainDelayAgrees, let at = match.channel.name.lastIndex(of: "@") {
                prefixSource = String(match.channel.name[..<at]).uppercased()
            } else {
                return false
            }
            var pieces = prefixSource.components(separatedBy: ":")
            guard pieces.count >= 2, let pair = pieces.popLast(),
                  let tournament = game.tournament else { return false }
            let header = pieces.joined(separator: " ")
            let tournamentWords = KyroSportsStreamMatcher.phraseTokens(tournament)
                .filter { !["atp", "wta", "tennis"].contains($0) }.map { $0 == "generation" ? "gen" : $0 }
            let headerWords = KyroSportsStreamMatcher.phraseTokens(header)
                .filter { !["atp", "wta", "tennis"].contains($0) }.map { $0 == "generation" ? "gen" : $0 }
            if tournamentWords.count >= 2 {
                guard KyroSportsStreamMatcher.contains(tournamentWords, in: headerWords) else { return false }
            } else if tournamentWords.count == 1 {
                let tour = game.league == .atp ? "atp" : "wta"
                guard KyroSportsStreamMatcher.phraseTokens(tournament).contains(tour),
                      KyroSportsStreamMatcher.phraseTokens(header).contains(tour),
                      KyroSportsStreamMatcher.contains(tournamentWords, in: headerWords) else { return false }
            } else { return false }
            let sides = pair
                .replacingOccurrences(of: #"\s+(?:VS\.?|V\.?|VERSUS|[-–—])\s+"#, with: "|",
                                      options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: CharacterSet(charactersIn: " @\t"))
                .split(separator: "|", omittingEmptySubsequences: false)
            guard sides.count == 2 else { return false }
            let left = KyroSportsStreamMatcher.phraseTokens(String(sides[0]))
            let right = KyroSportsStreamMatcher.phraseTokens(String(sides[1]))
            let home = KyroSportsStreamMatcher.phraseTokens(game.home.team.fullName)
            let away = KyroSportsStreamMatcher.phraseTokens(game.away.team.fullName)
            guard home.count >= 2, away.count >= 2, let homeSurname = home.last, let awaySurname = away.last,
                  homeSurname != awaySurname,
                  let homeInit = home.first?.first, let awayInit = away.first?.first else { return false }
            func matchesInitialOrFull(_ tokens: [String], player: [String], surname: String, initial: Character) -> Bool {
                tokens == player || tokens == [surname] + player.dropLast()
                    || tokens == [String(initial), surname] || tokens == [surname, String(initial)]
            }
            let fwd = matchesInitialOrFull(left, player: home, surname: homeSurname, initial: homeInit)
                && matchesInitialOrFull(right, player: away, surname: awaySurname, initial: awayInit)
            let rev = matchesInitialOrFull(left, player: away, surname: awaySurname, initial: awayInit)
                && matchesInitialOrFull(right, player: home, surname: homeSurname, initial: homeInit)
            return fwd != rev

        case .manual, .broadcaster:
            return false
        }
    }

    /// Path D: Calibrated single-side typo corroboration (strictly requires 4 independent signals:
    /// exact strong anchor on one side + 1-edit strong anchor >= 5 chars on the other side at a
    /// distinct token offset + canonical listed broadcaster + matching zoned kickoff within ±15 min
    /// + live window + zero conflicts). Never promotes ranking alone or two-side typos.
    static func hasCorroboratedSingleSideTypo(
        _ channel: LiveTVChannel,
        game: KyroSportsGame,
        now: Date
    ) -> Bool {
        guard game.status.isLive, !game.isStartTimeTBD, let start = game.startTime,
              (-15 * 60...6 * 3_600).contains(now.timeIntervalSince(start)),
              TVSportsEntityRegistry.channelMatchesBroadcaster(channel, broadcast: game.broadcast)
        else { return false }
        let hasKickoff = TVSmartStreamSelection.namesKickoff(channel.name, at: start)
            || TVSmartStreamSelection.tennisKickoff(channel.name, at: start).agrees
        guard hasKickoff else { return false }
        let context = KyroSportsStreamMatcher.MatchContext(game: game)
        let nameEv = KyroSportsStreamMatcher.analyze(channel.name, context: context)
        let catEv = KyroSportsStreamMatcher.analyze(channel.category, context: context)
        guard !nameEv.nonEvent, !nameEv.leagueConflict, !catEv.isRejected else { return false }
        let tokens = KyroSportsStreamMatcher.phraseTokens(channel.name)
        func hits(_ side: KyroSportsStreamMatcher.Participant) -> [(offset: Int, exact: Bool)] {
            tokens.enumerated().compactMap { offset, token in
                if side.strongAnchors.contains(token) && token.count >= 5 { return (offset, true) }
                return side.strongAnchors.contains(where: { $0.count >= 5 && KyroSportsStreamMatcher.oneEdit($0, token) })
                    ? (offset, false) : nil
            }
        }
        let homeHits = hits(context.home)
        let awayHits = hits(context.away)
        // Strictly require exactly one side exact and the other side 1-edit (never both edited).
        return homeHits.contains { lhs in
            awayHits.contains { rhs in lhs.offset != rhs.offset && (lhs.exact != rhs.exact) }
        }
    }

    /// Networks that carry ONLY `game` among all currently live events in a fresh, complete slate.
    static func exclusiveLiveBroadcasterIDs(for game: KyroSportsGame, in slate: TVSportsSlateContext?, now: Date) -> Set<String> {
        guard let slate, slate.isUsable(at: now) else { return [] }
        let own = TVSportsEntityRegistry.networkIDs(inBroadcast: game.broadcast)
        guard !own.isEmpty else { return [] }
        var otherNetworks = Set<String>()
        for other in slate.liveGames where other.id != game.id && other.status.isLive {
            otherNetworks.formUnion(TVSportsEntityRegistry.networkIDs(inBroadcast: other.broadcast))
        }
        return own.subtracting(otherNetworks)
    }

    static func exclusiveLiveBroadcasterIDs(for game: KyroSportsGame, in liveSlate: [KyroSportsGame]) -> Set<String> {
        guard !liveSlate.isEmpty else { return [] }
        return exclusiveLiveBroadcasterIDs(for: game, in: TVSportsSlateContext(liveGames: liveSlate, fetchedAt: .now, isComplete: true), now: .now)
    }

    /// Fuses deterministic matches, multi-evidence corroboration, broadcaster leads, and bounded
    /// advisory fuzzy leads into verified feeds + ranked manual candidates (always populated even
    /// when verified feeds exist) + explicit availability state.
    static func evaluate(
        discovery: KyroSportsStreamMatchResult,
        strictVerified: [KyroSportsStreamMatch],
        game: KyroSportsGame,
        index: KyroSportsChannelIndex?,
        providerID: UUID?,
        patternStore: TVProviderPatternStore? = nil,
        liveSlate: [KyroSportsGame] = [],
        slateContext: TVSportsSlateContext? = nil,
        originalStartTime: Date? = nil,
        doubleheaderNumber: Int? = nil,
        now: Date,
        manualLimit: Int = 8
    ) -> TVSportsIntelligenceOutput {
        guard game.status.isLive else {
            return .init(availability: .unavailable(reason: "Matching streams are offered once the event is live."),
                         verifiedFeeds: [], rankedManualCandidates: [], evidenceByChannelID: [:])
        }
        guard !discovery.indexWasCancelled else {
            return .init(availability: .unavailable(reason: "Live TV catalog is currently unavailable."),
                         verifiedFeeds: [], rankedManualCandidates: [], evidenceByChannelID: [:])
        }

        let context = KyroSportsStreamMatcher.MatchContext(game: game)
        var verified = strictVerified
        var verifiedIDs = Set(verified.map(\.channel.id))
        var corroboratedIDs = Set<String>()

        // 1. Multi-evidence corroboration on deterministic candidates that abstained from the single gate.
        let deterministicPool = discovery.matches + discovery.overflowMatches
        for candidate in deterministicPool where !verifiedIDs.contains(candidate.channel.id) {
            if hasMultiEvidenceCorroboration(candidate, game: game, originalStartTime: originalStartTime,
                                             doubleheaderNumber: doubleheaderNumber, now: now) {
                let reasons = ["Corroborated by event broadcaster and schedule"] + candidate.reasons
                let promoted = KyroSportsStreamMatch(
                    id: candidate.id, channel: candidate.channel, program: candidate.program,
                    confidence: .high, score: max(candidate.score, 82), reasons: reasons,
                    isStale: candidate.isStale, source: candidate.source,
                    isAutoPlayEligible: true, isLocallyConfirmed: candidate.isLocallyConfirmed,
                    broadcast: candidate.broadcast)
                verified.append(promoted)
                verifiedIDs.insert(candidate.channel.id)
                corroboratedIDs.insert(candidate.channel.id)
            }
        }

        // 2. Always collect advisory fuzzy leads for ranked manual candidates (even when verified feeds exist).
        //    Path D promotes ONLY single-side typos corroborated by canonical broadcaster + zoned kickoff.
        let existingIDs = Set((deterministicPool + discovery.possibleBroadcasters + verified).map(\.channel.id))
        let rawFuzzyLeads: [KyroSportsStreamMatch]
        if !discovery.likelyManualLeads.isEmpty {
            rawFuzzyLeads = discovery.likelyManualLeads
        } else if let index {
            rawFuzzyLeads = KyroSportsStreamMatcher.advisoryFuzzyLeads(
                for: game, index: index, excluding: existingIDs, stale: discovery.guideWasStale, limit: 5)
        } else {
            rawFuzzyLeads = []
        }
        var fuzzyLeads: [KyroSportsStreamMatch] = []
        for candidate in rawFuzzyLeads + discovery.possibleBroadcasters {
            if !verifiedIDs.contains(candidate.channel.id),
               hasCorroboratedSingleSideTypo(candidate.channel, game: game, now: now) {
                let promoted = KyroSportsStreamMatch(
                    id: candidate.channel.id, channel: candidate.channel, program: nil,
                    confidence: .high, score: 80,
                    reasons: ["Corroborated by broadcaster, zoned kickoff, and exact opponent"],
                    isStale: candidate.isStale, source: .channelName,
                    isAutoPlayEligible: true, isLocallyConfirmed: false, broadcast: candidate.broadcast)
                verified.append(promoted)
                verifiedIDs.insert(candidate.channel.id)
                corroboratedIDs.insert(candidate.channel.id)
            } else if candidate.id.hasPrefix("fuzzy|") {
                fuzzyLeads.append(candidate)
            }
        }
        let effectiveSlate = slateContext ?? (liveSlate.isEmpty ? nil : TVSportsSlateContext(liveGames: liveSlate, fetchedAt: now, isComplete: true))
        let exclusiveNetworks = exclusiveLiveBroadcasterIDs(for: game, in: effectiveSlate, now: now)

        // 3. Build unified ranked manual candidates (excluding channels already in verified).
        var seenManualURLs = Set(verified.map(\.channel.streamURL))
        var seenManualIDs = verifiedIDs
        var rawManual: [KyroSportsStreamMatch] = []
        for candidate in deterministicPool + fuzzyLeads + discovery.possibleBroadcasters {
            guard !seenManualIDs.contains(candidate.channel.id),
                  seenManualURLs.insert(candidate.channel.streamURL).inserted else { continue }
            seenManualIDs.insert(candidate.channel.id)
            rawManual.append(candidate)
        }

        var evidenceMap: [String: TVSportsCandidateEvidence] = [:]
        for item in verified {
            let matchesNet = TVSportsEntityRegistry.channelMatchesBroadcaster(item.channel, broadcast: game.broadcast)
            let isCorroborated = corroboratedIDs.contains(item.channel.id)
            evidenceMap[item.channel.id] = TVSportsCandidateEvidence(
                channelID: item.channel.id, isVerified: true, isMultiEvidenceCorroborated: isCorroborated,
                isFuzzyLead: false, matchesListedBroadcaster: matchesNet,
                hasDatedKickoff: game.startTime.map { TVSmartStreamSelection.namesKickoff(item.channel.name, at: $0) } ?? false,
                hasFreshGuide: item.source == .guide && !item.isStale,
                hasExpiredGuide: item.source == .guide && item.isStale,
                matchesLeagueOrCategory: true, providerPatternBoost: 0,
                rankScore: item.score,
                label: item.isLocallyConfirmed ? "Confirmed by you"
                    : (isCorroborated ? "Verified · multi-evidence" : "Verified feed"))
        }

        let scoredManual: [(match: KyroSportsStreamMatch, evidence: TVSportsCandidateEvidence)] = rawManual.map { candidate in
            let isFuzzy = candidate.id.hasPrefix("fuzzy|")
            let isBroadcasterOnly = candidate.source == .broadcaster
            let matchesNet = isBroadcasterOnly
                || TVSportsEntityRegistry.channelMatchesBroadcaster(candidate.channel, broadcast: game.broadcast)
            let datedKickoff: Bool
            if let start = game.startTime, !game.isStartTimeTBD {
                datedKickoff = TVSmartStreamSelection.namesKickoff(candidate.channel.name, at: start)
                    || TVSmartStreamSelection.tennisKickoff(candidate.channel.name, at: start).agrees
            } else {
                datedKickoff = false
            }
            let hasFreshGuide = candidate.source == .guide && !candidate.isStale
            let hasExpiredGuide = candidate.source == .guide && candidate.isStale
            let chanEv = KyroSportsStreamMatcher.channelContextEvidence(candidate.channel, context: context)
            let matchesLeague = chanEv.mentionsLeague || (candidate.program != nil)
            let patternBoost = providerID.flatMap {
                patternStore?.manualRankingBoost(for: candidate.channel, providerID: $0, league: game.league)
            } ?? 0

            var score = 0
            if !isBroadcasterOnly && !isFuzzy { score += 40 }
            else if isFuzzy { score += candidate.score }
            if matchesNet { score += 22 }
            if datedKickoff { score += 15 }
            if hasFreshGuide { score += 12 } else if hasExpiredGuide { score += 4 }
            if matchesLeague { score += 8 }
            let isExclusiveBroadcaster = isBroadcasterOnly
                && !exclusiveNetworks.isDisjoint(with: TVSportsEntityRegistry.networkIDs(inChannel: candidate.channel))
            if isBroadcasterOnly {
                let nameTokens = Set(KyroSportsStreamMatcher.phraseTokens(candidate.channel.name))
                if !nameTokens.isDisjoint(with: ["backup", "studio", "alt", "alternate"]) { score -= 6 }
                if isExclusiveBroadcaster { score += 6 }
            }
            score += patternBoost

            let label: String
            if isFuzzy {
                label = "Likely match · manual only"
            } else if isExclusiveBroadcaster {
                label = "Only live event on broadcaster · manual only"
            } else if isBroadcasterOnly {
                label = "Listed broadcaster · manual only"
            } else if hasExpiredGuide {
                label = "Uncertain · guide out of date"
            } else {
                label = "Uncertain lead · manual only"
            }
            let ev = TVSportsCandidateEvidence(
                channelID: candidate.channel.id, isVerified: false, isMultiEvidenceCorroborated: false,
                isFuzzyLead: isFuzzy, matchesListedBroadcaster: matchesNet, hasDatedKickoff: datedKickoff,
                hasFreshGuide: hasFreshGuide, hasExpiredGuide: hasExpiredGuide,
                matchesLeagueOrCategory: matchesLeague, providerPatternBoost: patternBoost,
                rankScore: score, label: label)
            return (candidate, ev)
        }
        .sorted { lhs, rhs in
            if lhs.evidence.rankScore != rhs.evidence.rankScore { return lhs.evidence.rankScore > rhs.evidence.rankScore }
            if lhs.match.score != rhs.match.score { return lhs.match.score > rhs.match.score }
            return lhs.match.channel.id < rhs.match.channel.id
        }

        let rankedManualPool = Array(scoredManual.prefix(max(manualLimit, 16)))
        for item in rankedManualPool { evidenceMap[item.match.channel.id] = item.evidence }
        let trigramRanked = TVSportsLocalTrigramRanker.rankManualCandidates(
            rankedManualPool.map(\.match), evidence: evidenceMap, game: game)
        let rankedManual = Array(trigramRanked.prefix(manualLimit))

        let availability: TVSportsAvailabilityState
        if !verified.isEmpty {
            availability = .verified
        } else if !rankedManual.isEmpty {
            availability = .uncertain
        } else {
            availability = .noCandidate
        }

        return TVSportsIntelligenceOutput(
            availability: availability,
            verifiedFeeds: verified,
            rankedManualCandidates: rankedManual,
            evidenceByChannelID: evidenceMap
        )
    }
}

// MARK: - Proactive Bounded Event-Channel Association Cache (Batch 2)

/// Bounded per-revision cache of proactively resolved event-to-channel associations.
/// Keyed by `(eventID, revisionKey, eventSignature, confirmationRevision)` with a 5-minute TTL
/// and a hard 48-event cap so catalog, guide, schedule, or confirmation changes invalidate stale
/// entries immediately without unbounded memory growth.
struct TVSportsProactiveAssociationCache {
    enum Origin: String, Sendable {
        case proactive
        case onDemand
    }

    struct Key: Hashable {
        let eventID: String
        let revisionKey: String
        let signature: String
        let confirmationRevision: Int
    }

    private struct Entry {
        let result: KyroSportsStreamMatchResult
        let storedAt: Date
        let origin: Origin
    }

    static let maxEntries = 48
    static let ttl: TimeInterval = 5 * 60
    private var entries: [Key: Entry] = [:]
    private(set) var proactiveStores = 0
    private(set) var onDemandStores = 0
    private(set) var proactiveHits = 0
    private(set) var onDemandHits = 0
    private(set) var misses = 0

    var hits: Int { proactiveHits + onDemandHits }
    var count: Int { entries.count }

    mutating func lookup(_ key: Key, now: Date) -> KyroSportsStreamMatchResult? {
        guard let entry = entries[key] else {
            misses += 1
            return nil
        }
        guard now.timeIntervalSince(entry.storedAt) < Self.ttl else {
            entries.removeValue(forKey: key)
            misses += 1
            return nil
        }
        switch entry.origin {
        case .proactive: proactiveHits += 1
        case .onDemand: onDemandHits += 1
        }
        return entry.result
    }

    mutating func store(_ result: KyroSportsStreamMatchResult, for key: Key,
                        origin: Origin = .proactive, now: Date) {
        entries = entries.filter { now.timeIntervalSince($0.value.storedAt) < Self.ttl }
        entries[key] = Entry(result: result, storedAt: now, origin: origin)
        switch origin {
        case .proactive: proactiveStores += 1
        case .onDemand: onDemandStores += 1
        }
        if entries.count > Self.maxEntries {
            let newest = entries.sorted { $0.value.storedAt > $1.value.storedAt }.prefix(Self.maxEntries)
            entries = Dictionary(uniqueKeysWithValues: Array(newest))
        }
    }

    mutating func invalidate(keepingRevisionKey revisionKey: String) {
        entries = entries.filter { $0.key.revisionKey == revisionKey }
    }

    mutating func removeAll() {
        entries.removeAll()
    }
}

// MARK: - NCAAB, Combat & Motorsports Adapters (Batch 2)

enum TVSportsExtendedDiscipline: String, Sendable, CaseIterable {
    case ncaab
    case combat
    case motorsports
}

struct TVSportsExtendedEvent: Sendable {
    let discipline: TVSportsExtendedDiscipline
    let title: String
    /// Head-to-head sides (NCAAB teams or Combat fighters). Empty for single-event motorsports races.
    let participants: [[String]]
    /// Series/event keywords required for motorsports or numbered combat cards (e.g. "formula 1", "ufc 312").
    let seriesTokens: [String]
    /// Distinctive event/circuit phrase for motorsports (e.g. "abu dhabi grand prix", "daytona 500").
    let eventPhrase: [String]
    let startTime: Date
    let broadcast: String?
    let isMainCard: Bool
}

enum TVSportsExtendedAdapter {
    enum Verdict: Equatable {
        case verified
        case uncertain
        case rejected(String)
    }

    private static let replayTokens: Set<String> = [
        "replay", "replays", "rebroadcast", "encore", "highlights", "highlight", "recap", "preview",
        "pregame", "postgame", "countdown", "rewind", "condensed", "repeticion", "diferido",
        "rediffusion", "wiederholung", "replica", "reprise", "resumen"
    ]

    static func assess(
        channel: LiveTVChannel,
        program: EPGProgram?,
        guideIsStale: Bool,
        event: TVSportsExtendedEvent,
        now: Date
    ) -> Verdict {
        let combinedText = [channel.name, channel.category, program?.title, program?.summary]
            .compactMap { $0 }.joined(separator: " ")
        let allTokens = KyroSportsStreamMatcher.phraseTokens(combinedText)
        let tokenSet = Set(allTokens)
        if !tokenSet.isDisjoint(with: replayTokens) { return .rejected("replay") }

        let matchesBroadcaster = TVSportsEntityRegistry.channelMatchesBroadcaster(channel, broadcast: event.broadcast)
        let hasFreshGuide = program != nil && !guideIsStale
            && (program!.end > event.startTime.addingTimeInterval(-15 * 60))
            && (program!.start < event.startTime.addingTimeInterval(90 * 60))
            && abs(program!.start.timeIntervalSince(event.startTime)) <= 30 * 60
        let hasDatedKickoff = TVSmartStreamSelection.namesKickoff(channel.name, at: event.startTime)
            || TVSmartStreamSelection.tennisKickoff(channel.name, at: event.startTime).agrees

        switch event.discipline {
        case .ncaab:
            let conflictTokens: Set<String> = ["nfl", "ncaaf", "cfb", "football", "hockey", "baseball", "soccer", "tennis"]
            if !tokenSet.isDisjoint(with: conflictTokens) { return .rejected("otherSport") }
            guard event.participants.count == 2 else { return .rejected("malformedEvent") }
            let primaryText = program?.title ?? channel.name
            let primaryTokens = KyroSportsStreamMatcher.phraseTokens(primaryText)
            let homeHit = KyroSportsStreamMatcher.contains(event.participants[0], in: primaryTokens)
            let awayHit = KyroSportsStreamMatcher.contains(event.participants[1], in: primaryTokens)
            let leagueTokens: Set<String> = ["ncaab", "cbb", "basketball", "ncaa", "march"]
            let hasLeague = !tokenSet.isDisjoint(with: leagueTokens)
            if homeHit && awayHit {
                if hasFreshGuide || (hasDatedKickoff && hasLeague) { return .verified }
                return .uncertain
            }
            if let summary = program?.summary, hasFreshGuide, matchesBroadcaster, hasLeague {
                let sumTokens = KyroSportsStreamMatcher.phraseTokens(summary)
                if KyroSportsStreamMatcher.contains(event.participants[0], in: sumTokens)
                    && KyroSportsStreamMatcher.contains(event.participants[1], in: sumTokens) {
                    return .verified
                }
            }
            return .rejected("missingParticipants")

        case .combat:
            let nonMainTokens: Set<String> = ["weigh", "embedded", "press", "conference"]
            if !tokenSet.isDisjoint(with: nonMainTokens) { return .rejected("nonMainEvent") }
            if event.isMainCard && tokenSet.contains("prelims") { return .rejected("prelimsNotMainCard") }
            if !event.isMainCard && KyroSportsStreamMatcher.contains(["main", "card"], in: allTokens) {
                return .rejected("mainCardNotPrelims")
            }
            let conflictSports: Set<String> = ["football", "basketball", "hockey", "baseball", "soccer", "tennis", "golf"]
            if !tokenSet.isDisjoint(with: conflictSports) { return .rejected("otherSport") }
            guard event.participants.count == 2 else { return .rejected("malformedEvent") }
            let primaryText = program?.title ?? channel.name
            let primaryTokens = KyroSportsStreamMatcher.phraseTokens(primaryText)
            let f1 = KyroSportsStreamMatcher.contains(event.participants[0], in: primaryTokens)
            let f2 = KyroSportsStreamMatcher.contains(event.participants[1], in: primaryTokens)
            let hasSeries = event.seriesTokens.isEmpty || KyroSportsStreamMatcher.contains(event.seriesTokens, in: allTokens)
            if f1 && f2 && hasSeries {
                if hasFreshGuide || hasDatedKickoff || (matchesBroadcaster && program != nil && !guideIsStale) {
                    return .verified
                }
                return .uncertain
            }
            return .rejected("missingFighters")

        case .motorsports:
            let nonRaceTokens: Set<String> = ["practice", "fp1", "fp2", "fp3", "qualifying", "quali", "shootout", "grid"]
            if !tokenSet.isDisjoint(with: nonRaceTokens) { return .rejected("nonRaceSession") }
            let conflictSports: Set<String> = ["football", "basketball", "hockey", "baseball", "soccer", "tennis", "boxing", "ufc"]
            if !tokenSet.isDisjoint(with: conflictSports) { return .rejected("otherSport") }
            guard !event.seriesTokens.isEmpty, !event.eventPhrase.isEmpty else { return .rejected("malformedEvent") }
            let hasSeries = KyroSportsStreamMatcher.contains(event.seriesTokens, in: allTokens)
            let hasEvent = KyroSportsStreamMatcher.contains(event.eventPhrase, in: allTokens)
            guard hasSeries && hasEvent else { return .rejected("missingRaceIdentity") }
            if hasFreshGuide || hasDatedKickoff || (matchesBroadcaster && program != nil && !guideIsStale) {
                return .verified
            }
            return .uncertain
        }
    }
}

// MARK: - Local Trigram + Linear Feature Ranker (Batch 3 Evaluation — Manual Ranking Only)

/// Lightweight, pure-Swift on-device character-trigram similarity ranker for manual candidate
/// ordering. Zero external dependencies, zero off-device data transmission, and strictly never
/// promotes a manual candidate to automatic playback.
enum TVSportsLocalTrigramRanker {
    static func trigrams(of text: String) -> Set<String> {
        let clean = KyroSportsStreamMatcher.phraseTokens(text).joined(separator: " ")
        let chars = Array(" " + clean + " ")
        guard chars.count >= 3 else { return [] }
        var set = Set<String>()
        set.reserveCapacity(chars.count)
        for i in 0...(chars.count - 3) {
            set.insert(String(chars[i...(i + 2)]))
        }
        return set
    }

    static func diceSimilarity(_ lhs: Set<String>, _ rhs: Set<String>) -> Double {
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0 }
        let overlap = lhs.intersection(rhs).count
        return (2.0 * Double(overlap)) / Double(lhs.count + rhs.count)
    }

    /// Re-ranks manual candidates using deterministic evidence features + character-trigram Dice
    /// similarity against the event's participant names (and tournament if present).
    static func rankManualCandidates(
        _ candidates: [KyroSportsStreamMatch],
        evidence: [String: TVSportsCandidateEvidence],
        game: KyroSportsGame
    ) -> [KyroSportsStreamMatch] {
        let queryText = [game.home.team.fullName, game.away.team.fullName, game.tournament]
            .compactMap { $0 }.joined(separator: " ")
        let queryGrams = trigrams(of: queryText)
        let scored: [(match: KyroSportsStreamMatch, score: Double)] = candidates.map { match in
            let base = Double(evidence[match.channel.id]?.rankScore ?? match.score)
            let candText = [match.channel.name, match.program?.title, match.program?.summary]
                .compactMap { $0 }.joined(separator: " ")
            let sim = diceSimilarity(queryGrams, trigrams(of: candText))
            return (match, base + sim * 35.0)
        }
        return scored.sorted { lhs, rhs in
            if abs(lhs.score - rhs.score) > 0.001 { return lhs.score > rhs.score }
            return lhs.match.channel.id < rhs.match.channel.id
        }.map(\.match)
    }
}
#endif
