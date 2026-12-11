import Foundation

// Sports Hub broadcast ranking, ported from Kyro X iOS. tvOS supplies its own passive history
// and calls ranking only after independently verifying event identity.
//
// The matcher decides whether a channel carries the event. This file only orders the channels it
// accepted, in this order of precedence:
// 1. a stream this viewer picked for this event and watched;
// 2. event evidence (matches strong enough to try automatically before possible matches);
// 3. streams that are not failing right now before streams that keep failing;
// 4. the viewer's broadcast-quality preference over the kind of broadcast (dedicated game feed,
//    national network, regional sports network, local affiliate, other) and its quality;
// 5. the matcher's own score.
// A channel name only advertises quality. A resolution the player measured replaces it.

// MARK: - Preference

enum KyroSportsBroadcastPreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case bestAvailable
    case prefer1080p
    case mostReliable
    case lowestBandwidth

    static let defaultsKey = "kyro.sports.broadcastQuality.v1"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bestAvailable: "Best Available"
        case .prefer1080p: "1080p Preferred"
        case .mostReliable: "Most Reliable"
        case .lowestBandwidth: "Lowest Bandwidth"
        }
    }

    var summary: String {
        switch self {
        case .bestAvailable: "Dedicated game feeds first, 4K before 1080p."
        case .prefer1080p: "Dedicated game feeds first, 1080p before 4K."
        case .mostReliable: "Streams that recently played well come first."
        case .lowestBandwidth: "Lower resolutions first."
        }
    }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: defaultsKey).flatMap(Self.init(rawValue:)) ?? .bestAvailable
    }

    func save(to defaults: UserDefaults = .standard) {
        if self == .bestAvailable { defaults.removeObject(forKey: Self.defaultsKey) }
        else { defaults.set(rawValue, forKey: Self.defaultsKey) }
    }
}

// MARK: - Quality

enum KyroSportsVideoResolution: Int, Comparable, Codable, Sendable {
    case unknown = 0, sd, hd, fhd, uhd

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    init(height: Int) {
        switch height {
        case 1_800...: self = .uhd
        case 1_000...: self = .fhd
        case 700...: self = .hd
        case 1...: self = .sd
        default: self = .unknown
        }
    }

    var label: String? {
        switch self {
        case .unknown: nil
        case .sd: "SD"
        case .hd: "720p"
        case .fhd: "1080p"
        case .uhd: "4K"
        }
    }
}

/// HDR is separate from resolution: an HDR label never makes a stream 4K.
enum KyroSportsDynamicRange: String, Codable, Sendable {
    case hdr, hdr10, hlg, dolbyVision

    var label: String {
        switch self {
        case .hdr: "HDR"
        case .hdr10: "HDR10"
        case .hlg: "HLG"
        case .dolbyVision: "Dolby Vision"
        }
    }
}

/// What a channel's name claims. Never a measurement.
struct KyroSportsAdvertisedQuality: Equatable, Sendable {
    var resolution: KyroSportsVideoResolution = .unknown
    var interlaced = false
    var dynamicRange: KyroSportsDynamicRange?
    var frameRate: Int?

    static func parse(_ name: String) -> Self {
        var quality = Self()
        let tokens = KyroSportsStreamMatcher.phraseTokens(name)
        func has(_ token: String) -> Bool { tokens.contains(token) }
        // Providers also glue the label to the network: "NBC4K", "ESPNFHD", "FOXUHD".
        func glued(_ suffix: String) -> Bool { tokens.contains { $0.count > suffix.count && $0.hasSuffix(suffix) } }
        if has("4k") || has("uhd") || has("2160p") || has("2160") || glued("4k") || glued("uhd") {
            quality.resolution = .uhd
        } else if has("1080i") || glued("1080i") {
            quality.resolution = .fhd
            quality.interlaced = true
        } else if has("fhd") || has("1080p") || has("1080") || glued("fhd") || glued("1080p") {
            quality.resolution = .fhd
        } else if has("720p") || has("720") || has("hd") || glued("720p") || glued("hd") {
            quality.resolution = .hd
        } else if has("sd") || has("480p") || has("576p") || has("480i") || has("576i") {
            quality.resolution = .sd
        }
        let folded = KyroSportsStreamMatcher.normalized(name)
        if folded.contains("dolby vision") || has("dovi") || has("dv") {
            quality.dynamicRange = .dolbyVision
        } else if has("hdr10") || folded.contains("hdr10+") {
            quality.dynamicRange = .hdr10
        } else if has("hlg") {
            quality.dynamicRange = .hlg
        } else if has("hdr") || glued("hdr") {
            quality.dynamicRange = .hdr
        }
        for token in tokens {
            for suffix in ["fps", "p"] where token.hasSuffix(suffix) {
                if let rate = Int(token.dropLast(suffix.count)), [50, 60].contains(rate) { quality.frameRate = rate }
            }
        }
        return quality
    }
}

/// What the player measured once a stream played.
struct KyroSportsVideoFacts: Codable, Equatable, Sendable {
    var height: Int
    var frameRate: Double?
    var dynamicRange: KyroSportsDynamicRange?
}

// MARK: - Passive playback history

/// One channel's recent playback, recorded only from playback the viewer started. Nothing here
/// probes a stream. Old failures stop counting, so a temporary outage never sticks.
struct KyroSportsStreamHealth: Codable, Equatable, Sendable {
    static let historyLimit = 6
    /// Failures this recent, with no success since, demote a stream.
    static let failureMemory: TimeInterval = 6 * 60 * 60
    /// A "not found" answer marks an event channel as off the air for this long.
    static let unavailableMemory: TimeInterval = 90 * 60
    /// A measured resolution is trusted this long.
    static let measurementMemory: TimeInterval = 14 * 24 * 60 * 60

    var successes: [Date] = []
    var failures: [Date] = []
    var unavailable: [Date] = []
    var startupMilliseconds: [Int] = []
    var video: KyroSportsVideoFacts?
    var measuredAt: Date?
    var updated = Date.distantPast
    /// Times the stream stalled (rebuffered) after it had been playing. Optional so history saved
    /// before stalls were recorded still decodes; a missing key would otherwise drop all history.
    var stalls: [Date]?
    /// Two stalls this recent mark a stream that plays but does not hold up.
    static let stallMemory: TimeInterval = 2 * 60 * 60

    mutating func recordSuccess(at date: Date, startup: TimeInterval?, video facts: KyroSportsVideoFacts?) {
        successes = Array((successes + [date]).suffix(Self.historyLimit))
        if let startup, startup >= 0 {
            startupMilliseconds = Array((startupMilliseconds + [Int(startup * 1000)]).suffix(Self.historyLimit))
        }
        if let facts, facts.height > 0 {
            video = facts
            measuredAt = date
        }
        updated = date
    }

    mutating func recordFailure(at date: Date, unavailableAtSource: Bool) {
        failures = Array((failures + [date]).suffix(Self.historyLimit))
        if unavailableAtSource { unavailable = Array((unavailable + [date]).suffix(Self.historyLimit)) }
        updated = date
    }

    mutating func recordStall(at date: Date) {
        stalls = Array(((stalls ?? []) + [date]).suffix(Self.historyLimit))
        updated = date
    }

    /// Two or more stalls in the last two hours.
    func isStalling(at now: Date) -> Bool {
        (stalls ?? []).filter { now.timeIntervalSince($0) < Self.stallMemory }.count >= 2
    }

    /// Plays, but does not hold up: two stalls within two hours, or two failures within six hours
    /// even with successes between. Two successful starts since the last problem clear it, and
    /// the problems age out on their own. Unknown history is never unstable.
    func isUnstable(at now: Date) -> Bool {
        let recentStalls = (stalls ?? []).filter { now.timeIntervalSince($0) < Self.stallMemory }
        let recentFailures = failures.filter { now.timeIntervalSince($0) < Self.failureMemory }
        guard recentStalls.count >= 2 || recentFailures.count >= 2,
              let lastProblem = (recentStalls + recentFailures).max() else { return false }
        return successes.filter { $0 > lastProblem }.count < 2
    }

    /// Two failures within six hours with no success since, or a recent "not found".
    func isFailing(at now: Date) -> Bool {
        let lastSuccess = successes.max() ?? .distantPast
        let recent = failures.filter { $0 > lastSuccess && now.timeIntervalSince($0) < Self.failureMemory }
        let refused = unavailable.contains { $0 > lastSuccess && now.timeIntervalSince($0) < Self.unavailableMemory }
        return recent.count >= 2 || refused
    }

    /// 0 failing, 1 unknown, 2 played within two days, 3 played and has not failed or stalled
    /// repeatedly since.
    func reliability(at now: Date) -> Int {
        if isFailing(at: now) { return 0 }
        let window: TimeInterval = 48 * 60 * 60
        guard let last = successes.max(), now.timeIntervalSince(last) < window else { return 1 }
        return failures.contains { $0 > last } || isStalling(at: now) ? 2 : 3
    }

    var medianStartupMilliseconds: Int? {
        guard !startupMilliseconds.isEmpty else { return nil }
        return startupMilliseconds.sorted()[startupMilliseconds.count / 2]
    }

    func measured(at now: Date) -> KyroSportsVideoFacts? {
        guard let video, let measuredAt, now.timeIntervalSince(measuredAt) < Self.measurementMemory else { return nil }
        return video
    }
}

/// A read-only copy of the history for one matcher run.
struct KyroSportsStreamHealthSnapshot: Equatable, Sendable {
    var channels: [String: KyroSportsStreamHealth] = [:]
    /// Event key (`KyroGameID.description`) to the channel the viewer picked and watched.
    var picks: [String: String] = [:]
    static let empty = Self()
}

#if !os(tvOS)
/// Keeps the history on this device only. Bounded, never backed up, never sent anywhere.
@MainActor
final class KyroSportsStreamHealthStore {
    static let shared = KyroSportsStreamHealthStore()
    static let defaultsKey = "kyro.sports.streamHealth.v1"
    static let channelLimit = 400
    static let pickLimit = 50
    static let pickMemory: TimeInterval = 24 * 60 * 60

    private struct Stored: Codable {
        var channels: [String: KyroSportsStreamHealth] = [:]
        var picks: [String: Pick] = [:]
    }

    private struct Pick: Codable {
        var channelID: String
        var date: Date
    }

    private let defaults: UserDefaults
    private let now: () -> Date
    private var stored: Stored

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        stored = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode(Stored.self, from: $0) } ?? Stored()
    }

    func snapshot() -> KyroSportsStreamHealthSnapshot {
        let date = now()
        let picks = stored.picks.filter { date.timeIntervalSince($0.value.date) < Self.pickMemory }
        return .init(channels: stored.channels, picks: picks.mapValues(\.channelID))
    }

    func recordSuccess(channelID: String, startup: TimeInterval?, video: KyroSportsVideoFacts?,
                       chosenFor gameKey: String? = nil) {
        let date = now()
        stored.channels[channelID, default: .init()].recordSuccess(at: date, startup: startup, video: video)
        if let gameKey { stored.picks[gameKey] = Pick(channelID: channelID, date: date) }
        save()
    }

    func recordFailure(channelID: String, unavailableAtSource: Bool) {
        stored.channels[channelID, default: .init()].recordFailure(at: now(), unavailableAtSource: unavailableAtSource)
        if let key = stored.picks.first(where: { $0.value.channelID == channelID })?.key { stored.picks[key] = nil }
        save()
    }

    /// The stream stalled after it had been playing.
    func recordStall(channelID: String) {
        stored.channels[channelID, default: .init()].recordStall(at: now())
        save()
    }

    /// Adds a measurement taken after playback settled (the first frames may not carry it yet).
    func recordVideo(channelID: String, video: KyroSportsVideoFacts) {
        guard video.height > 0, stored.channels[channelID] != nil else { return }
        stored.channels[channelID]?.video = video
        stored.channels[channelID]?.measuredAt = now()
        save()
    }

    private func save() {
        if stored.channels.count > Self.channelLimit {
            let keep = stored.channels.sorted { $0.value.updated > $1.value.updated }.prefix(Self.channelLimit)
            stored.channels = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        if stored.picks.count > Self.pickLimit {
            let keep = stored.picks.sorted { $0.value.date > $1.value.date }.prefix(Self.pickLimit)
            stored.picks = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        if let data = try? JSONEncoder().encode(stored) { defaults.set(data, forKey: Self.defaultsKey) }
    }
}
#endif

// MARK: - Ranking

struct KyroSportsRankingInput: Equatable, Sendable {
    var preference: KyroSportsBroadcastPreference = .bestAvailable
    var health: KyroSportsStreamHealthSnapshot = .empty
    var preferredNetwork: String? = nil
    var preferredFeed: KyroSportsBroadcastFeed? = nil
    static let standard = Self()
}

/// The kind of broadcast, in Best Available order.
enum KyroSportsBroadcastKind: Int, Comparable, Sendable {
    /// The channel exists for this event: its name lists the matchup, or it is an event slot
    /// (ESPN+ 07, NFL 03, Game Pass, PPV) whose guide lists it.
    case dedicated = 0
    case national
    case regional
    /// A local CBS, NBC, FOX, ABC (or similar) station.
    case local
    case alternate

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .dedicated: "Game feed"
        case .national: "National"
        case .regional: "Regional"
        case .local: "Local affiliate"
        case .alternate: "Alternate"
        }
    }
}

enum KyroSportsBroadcastFeed: String, Sendable {
    case home, away

    var label: String { self == .home ? "Home feed" : "Away feed" }
}

enum TVSportsBroadcastSettings {
    static let networkKey = "kyro.tv.sports.preferredNetwork"
    static let feedKey = "kyro.tv.sports.preferredFeed"
    static let networks = ["", "ESPN", "ESPN2", "FOX", "FS1", "CBS", "NBC", "ABC", "TNT", "TBS", "Sky Sports", "TSN"]
}

/// What the ranking knew about one accepted channel. Shown on its row.
struct KyroSportsBroadcastAssessment: Equatable, Sendable {
    var kind: KyroSportsBroadcastKind
    var advertised: KyroSportsAdvertisedQuality
    /// Measured by the player in earlier playback; replaces `advertised.resolution`.
    var measured: KyroSportsVideoFacts?
    var feed: KyroSportsBroadcastFeed?
    var isFailing = false
    /// Plays but keeps failing or stalling (`KyroSportsStreamHealth.isUnstable`).
    var isUnstable = false
    var reliability = 1
    var isRememberedPick = false
    /// The first row the picker shows: what Kyro would play.
    var isRecommended = false

    var resolution: KyroSportsVideoResolution {
        measured.map { KyroSportsVideoResolution(height: $0.height) } ?? advertised.resolution
    }

    var isQualityMeasured: Bool { measured != nil }

    var dynamicRange: KyroSportsDynamicRange? { measured.map(\.dynamicRange) ?? advertised.dynamicRange }

    /// "4K HDR10 · listed", "1080p 60 fps · measured". Nil when nothing is known.
    var qualityLabel: String? {
        var parts: [String] = []
        if let label = resolution.label {
            parts.append(!isQualityMeasured && advertised.interlaced && resolution == .fhd ? "1080i" : label)
        }
        if let range = dynamicRange { parts.append(range.label) }
        if let rate = measured?.frameRate, rate >= 47.5 { parts.append("\(Int(rate.rounded())) fps") }
        else if !isQualityMeasured, let rate = advertised.frameRate { parts.append("\(rate) fps") }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " ") + (isQualityMeasured ? " · measured" : " · listed")
    }
}

enum KyroSportsBroadcastRanking {
    /// Orders accepted matches and attaches each one's assessment. Removes exact duplicates (the
    /// same stream address listed twice); distinct feeds of one network stay.
    static func order(_ matches: [KyroSportsStreamMatch], game: KyroSportsGame,
                      context: KyroSportsStreamMatcher.MatchContext?, input: KyroSportsRankingInput,
                      now: Date) -> [KyroSportsStreamMatch] {
        let pick = input.health.picks[game.id.description]
        var keyed: [(key: [Int], match: KyroSportsStreamMatch)] = matches.map { match in
            var match = match
            let assessment = assess(match, context: context, input: input, pick: pick, now: now)
            match.broadcast = assessment
            return (sortKey(match, assessment, preference: input.preference, input: input), match)
        }
        keyed.sort { lhs, rhs in
            if lhs.key != rhs.key { return lhs.key.lexicographicallyPrecedes(rhs.key) }
            return KyroSportsStreamMatcher.rankedBefore(lhs.match, rhs.match)
        }
        var addresses = Set<URL>()
        var ordered = keyed.map(\.match).filter { addresses.insert($0.channel.streamURL).inserted }
        if !ordered.isEmpty { ordered[0].broadcast?.isRecommended = true }
        return ordered
    }

    /// Labels for channels that are not ranked (listed-broadcaster leads), order unchanged.
    static func annotate(_ matches: [KyroSportsStreamMatch], context: KyroSportsStreamMatcher.MatchContext?,
                         input: KyroSportsRankingInput, now: Date) -> [KyroSportsStreamMatch] {
        matches.map { match in
            var match = match
            match.broadcast = assess(match, context: context, input: input, pick: nil, now: now)
            return match
        }
    }

    static func assess(_ match: KyroSportsStreamMatch, context: KyroSportsStreamMatcher.MatchContext?,
                       input: KyroSportsRankingInput, pick: String?, now: Date) -> KyroSportsBroadcastAssessment {
        let health = input.health.channels[match.channel.id]
        let kind = kind(of: match)
        return KyroSportsBroadcastAssessment(
            kind: kind, advertised: .parse(match.channel.name), measured: health?.measured(at: now),
            feed: feed(of: match, kind: kind, context: context),
            isFailing: health?.isFailing(at: now) ?? false, isUnstable: !(health?.isFailing(at: now) ?? false) && (health?.isUnstable(at: now) ?? false),
            reliability: health?.reliability(at: now) ?? 1,
            isRememberedPick: pick == match.channel.id && !(health?.isFailing(at: now) ?? false))
    }

    /// Smaller sorts first.
    static func sortKey(_ match: KyroSportsStreamMatch, _ assessment: KyroSportsBroadcastAssessment,
                        preference: KyroSportsBroadcastPreference, input: KyroSportsRankingInput) -> [Int] {
        let remembered = assessment.isRememberedPick ? 0 : 1
        let evidence = match.isAutoPlayEligible ? 0 : 1
        let failing = assessment.isFailing ? 1 : 0
        let kind = assessment.kind.rawValue
        let resolution = assessment.resolution
        // Best quality first; an unknown resolution sits between HD and SD.
        let best: Int = switch resolution {
        case .uhd: 0
        case .fhd: 1
        case .hd: 2
        case .unknown: 3
        case .sd: 4
        }
        let near1080: Int = switch resolution {
        case .fhd: 0
        case .uhd: 1
        case .hd: 2
        case .unknown: 3
        case .sd: 4
        }
        let lowest: Int = switch resolution {
        case .sd: 0
        case .hd: 1
        case .unknown: 2
        case .fhd: 3
        case .uhd: 4
        }
        let measured = assessment.isQualityMeasured ? 0 : 1
        let hdr = assessment.dynamicRange == nil ? 1 : 0
        let startup = input.health.channels[match.channel.id]?.medianStartupMilliseconds ?? 8_000
        let channelTokens = KyroSportsStreamMatcher.phraseTokens(match.channel.name)
        let preferredNetwork = input.preferredNetwork.map {
            let network = KyroSportsStreamMatcher.phraseTokens($0)
            return !network.isEmpty && (KyroSportsStreamMatcher.contains(network, in: channelTokens)
                || (network.count == 1 && channelTokens.contains { isGluedNetwork($0, network[0]) }))
        } ?? false
        let preferredFeed = input.preferredFeed.map { $0 == assessment.feed } ?? false
        let head = [evidence, failing, remembered, preferredNetwork ? 0 : 1, preferredFeed ? 0 : 1]
        // Among streams of the same kind and quality, this device's own history decides: one that
        // played and has not failed since, then the faster start (2 s steps; unknown counts as
        // 6 s, between a quick and a slow measured start).
        let played = 3 - assessment.reliability
        let startupStep = min((input.health.channels[match.channel.id]?.medianStartupMilliseconds ?? 6_000) / 2_000, 5)
        // A feed that keeps failing or stalling loses about one quality step, no more: a healthy
        // 1080p feed leads an unstable 4K one, which still leads a healthy 720p one. Evidence
        // (`head`, `kind`) is untouched, and Lowest Bandwidth and Most Reliable keep their rules.
        let unstable = assessment.isUnstable ? 3 : 0
        switch preference {
        case .bestAvailable:
            return head + [kind, best * 2 + unstable, played, startupStep, measured, hdr]
        case .prefer1080p:
            return head + [kind, near1080 * 2 + unstable, played, startupStep, measured, hdr]
        case .mostReliable:
            return head + [3 - assessment.reliability, kind, startup / 500, best, measured]
        case .lowestBandwidth:
            return head + [lowest, kind, measured]
        }
    }

    // MARK: Classification

    static func kind(of match: KyroSportsStreamMatch) -> KyroSportsBroadcastKind {
        if match.source == .channelName { return .dedicated }
        let name = KyroSportsStreamMatcher.normalized(match.channel.name)
        let group = KyroSportsStreamMatcher.normalized(match.channel.category)
        let tokens = KyroSportsStreamMatcher.phraseTokens(match.channel.name)
        if isEventSlot(name: name, group: group, tokens: tokens) { return .dedicated }
        if containsAny(regionalNetworks, tokens) || tokens.first == "yes" { return .regional }
        if containsAny(nationalNetworks, tokens) { return .national }
        let core = coreTokens(tokens)
        if let network = broadcastNetworks.first(where: { network in core.contains { $0 == network || isGluedNetwork($0, network) } }) {
            // "NBC", "USA | FOX 4K", "NBC4K": the network's own feed. "FOX 5 Atlanta", "WNBC": a station.
            let rest = core.filter { $0 != network && !isGluedNetwork($0, network) }
            return rest.isEmpty ? .national : .local
        }
        if core.contains(where: isCallSign) { return .local }
        return .alternate
    }

    private static func isEventSlot(name: String, group: String, tokens: [String]) -> Bool {
        if eventServices.contains(where: { name.contains($0) }) { return true }
        if eventGroups.contains(where: { group.contains($0) }) { return true }
        // "NFL 03", "USA | NCAAF 12", "NBA 7": a league word directly followed by a slot number.
        for (index, token) in tokens.enumerated() where slotLeagues.contains(token) {
            if index + 1 < tokens.count, let number = Int(tokens[index + 1]), (0...99).contains(number) { return true }
        }
        return false
    }

    private static func feed(of match: KyroSportsStreamMatch, kind: KyroSportsBroadcastKind,
                             context: KyroSportsStreamMatcher.MatchContext?) -> KyroSportsBroadcastFeed? {
        let text = KyroSportsStreamMatcher.normalized(match.channel.name + " " + (match.program?.title ?? ""))
        for (feed, phrases) in [(KyroSportsBroadcastFeed.home, ["home feed", "(home)", "[home]", "home broadcast", "home stream"]),
                                (.away, ["away feed", "(away)", "[away]", "away broadcast", "away stream", "road feed"])]
        where phrases.contains(where: text.contains) {
            return feed
        }
        // A team's own regional network carries that team's broadcast.
        guard kind == .regional, let context else { return nil }
        let tokens = KyroSportsStreamMatcher.phraseTokens(match.channel.name)
        let home = context.home.strength(in: tokens) != nil
        let away = context.away.strength(in: tokens) != nil
        if home != away { return home ? .home : .away }
        return nil
    }

    private static func containsAny(_ phrases: [[String]], _ tokens: [String]) -> Bool {
        phrases.contains { KyroSportsStreamMatcher.contains($0, in: tokens) }
    }

    /// The name without country, quality and feed words.
    private static func coreTokens(_ tokens: [String]) -> [String] {
        tokens.filter { !decorations.contains($0) && !qualityWords.contains($0) && KyroSportsStreamMatcher.languageTags[$0] == nil }
    }

    private static func isGluedNetwork(_ token: String, _ network: String) -> Bool {
        token.count > network.count && token.hasPrefix(network)
            && decorations.union(qualityWords).contains(String(token.dropFirst(network.count)))
    }

    private static func isCallSign(_ token: String) -> Bool {
        token.range(of: #"\A[kw][a-z]{2,3}(tv|dt|cd|ld)?\z"#, options: .regularExpression) != nil
            && !["kids", "west", "wild", "word", "world", "work", "wow", "wwe", "kick"].contains(token)
    }

    private static let qualityWords: Set<String> = [
        "4k", "uhd", "fhd", "hd", "sd", "1080p", "1080i", "1080", "720p", "720", "2160p", "2160", "hdr", "hdr10",
        "hlg", "dv", "dovi", "50fps", "60fps", "50p", "60p"
    ]
    private static let decorations: Set<String> = [
        "us", "usa", "uk", "ca", "tv", "live", "east", "west", "pacific", "national", "feed", "backup", "alt",
        "network", "channel", "plus", "the", "en", "eng", "english", "hevc", "h265", "raw", "multi", "audio", "sports"
    ]

    static let broadcastNetworks = ["cbs", "nbc", "fox", "abc", "cw", "pbs", "telemundo", "univision", "unimas", "ion", "mynetwork", "mntv"]

    static let nationalNetworks: [[String]] = [
        "espn", "espn2", "espnu", "espnews", "espn deportes", "fs1", "fs2", "fox sports 1", "fox sports 2",
        "cbs sports network", "cbssn", "cbs sports net", "cbs sports golazo", "tnt", "tbs", "trutv", "usa network",
        "nfl network", "nba tv", "nhl network", "mlb network", "golf channel", "tennis channel", "big ten network",
        "btn", "sec network", "secn", "acc network", "accn", "pac 12 network", "longhorn network", "fox deportes",
        "tudn", "univision deportes", "bein sports", "bein", "sky sports", "tsn", "bt sport", "tnt sports", "eurosport",
        "supersport", "optus sport", "stan sport", "viaplay", "canal", "movistar", "sport tv", "premier sports",
        "laliga tv", "nbcsn", "nbc sports network", "fox soccer plus", "golazo", "willow", "outdoor channel",
        "motortrend", "speed"
    ].map { KyroSportsStreamMatcher.phraseTokens($0) }

    static let regionalNetworks: [[String]] = [
        "bally sports", "fanduel sports", "fdsn", "nbc sports bay area", "nbc sports california", "nbc sports chicago",
        "nbc sports boston", "nbc sports philadelphia", "nbc sports washington", "nbcs", "msg", "msg2", "msg sportsnet",
        "nesn", "yes network", "sny", "masn", "marquee", "altitude", "root sports", "att sportsnet", "at and t sportsnet",
        "spectrum sportsnet", "spectrum sports", "monumental", "kraken hockey network", "chsn", "space city home network",
        "sportsnet pittsburgh", "sportsnet la", "sportsnet new york", "sportsnet one", "sportsnet ontario",
        "sportsnet east", "sportsnet west", "sportsnet pacific", "victory", "scripps sports", "rsn", "mlb local",
        "nhl local", "nba local"
    ].map { KyroSportsStreamMatcher.phraseTokens($0) }

    private static let eventServices = [
        "espn+", "espn plus", "peacock", "paramount+", "paramount plus", "dazn", "flosports", "flohockey",
        "flofootball", "sunday ticket", "game pass", "gamepass", "league pass", "center ice", "extra innings",
        "mlb.tv", "mlbtv", "nhl.tv", "nfl+", "ppv", "pay per view", "pay-per-view", "prime video", "thursday night football",
        "apple tv", "mls season pass", "fanatiz", "victory+", "b1g+", "big ten plus", "accnx", "acc network extra",
        "sec network+", "espn3", "event channel", "live event", "match centre", "match center", "nba league", "fubo sports network"
    ]

    private static let eventGroups = [
        "event", "ppv", "pay per view", "game pass", "league pass", "sunday ticket", "espn+", "espn plus",
        "peacock", "dazn", "center ice", "extra innings", "mls season pass", "flosports", "live sport"
    ]

    private static let slotLeagues: Set<String> = [
        "nfl", "ncaaf", "ncaab", "ncaam", "ncaaw", "cfb", "cbb", "nba", "wnba", "nhl", "mlb", "mls", "epl",
        "ucl", "uel", "laliga", "seriea", "bundesliga", "ligue1", "ufc", "boxing", "f1", "nascar", "indycar",
        "motogp", "tennis", "atp", "wta", "golf", "pga", "soccer", "football", "hockey", "basketball", "baseball",
        "game", "match", "event", "events"
    ]
}
