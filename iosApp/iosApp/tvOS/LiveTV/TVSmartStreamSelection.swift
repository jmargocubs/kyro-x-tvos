#if os(tvOS) || KYRO_SMART_STREAM_HOST_CHECKS
import CryptoKit
import Foundation

/// Ranks only feeds the caller has independently matched to the same live event or programme.
/// No discovery, probing, network calls or displayed quality scores.
enum TVSmartStreamSelection {
    struct Weights {
        var reliability = 35.0
        var quality = 25.0
        var stability = 20.0
        var startup = 10.0
        var preference = 10.0
    }

    struct Feed {
        let id: String
        let url: URL
        let streamID: Int?
        let name: String
        let favorite: Bool
    }

    struct Sample: Codable, Equatable {
        let date: Date
        let started: Bool
        var secondsToStart: Double?
        var stable: Bool?
        var height: Int?
        /// Experimental 8: the engine's measured source frame rate. Absent in older samples.
        var frameRate: Double? = nil
    }

    enum Quality: Equatable {
        case measured(Int)
        case advertised(Int)
        case unknown
    }

    static let historyLifetime: TimeInterval = 30 * 86_400
    static let samplesPerFeed = 12
    static let defaultAlternateLimit = 5
    static let expandedAlternateLimit = 10
    /// Shared with `TVAlternateFeedLimit.storageKey` (main Settings since Experimental 6).
    static let expandedAlternatesKey = "kyro.tv.smartStream.expandedAlternates"

    #if os(tvOS) || KYRO_SPORTS_RANKING_HOST_TESTS
    /// Reuses observations already written by the tvOS engine; no probes or second store.
    static func sportsHealth(_ history: [String: [Sample]], now: Date) -> KyroSportsStreamHealthSnapshot {
        var snapshot = KyroSportsStreamHealthSnapshot()
        for (id, samples) in history {
            var health = KyroSportsStreamHealth()
            for sample in samples.sorted(by: { $0.date < $1.date })
            where now.timeIntervalSince(sample.date) < historyLifetime {
                if sample.started {
                    let video = sample.height.flatMap { $0 > 0 ? KyroSportsVideoFacts(height: $0, frameRate: sample.frameRate, dynamicRange: nil) : nil }
                    health.recordSuccess(at: sample.date, startup: sample.secondsToStart, video: video)
                } else {
                    health.recordFailure(at: sample.date, unavailableAtSource: false)
                }
            }
            snapshot.channels[id] = health
        }
        return snapshot
    }

    static func sportsQueue(_ ordered: [KyroSportsStreamMatch], feed: (KyroSportsStreamMatch) -> Feed,
                            excluding current: Feed? = nil, provider: UUID, limit: Int) -> [KyroSportsStreamMatch] {
        var ids = Set([current?.id].compactMap { $0 })
        var urls = Set([current?.url].compactMap { $0 })
        var streams = Set([current?.streamID].compactMap { $0 })
        let prefix = provider.uuidString + ":"
        var result: [KyroSportsStreamMatch] = []
        for match in ordered {
            guard result.count < limit else { break }
            let candidate = feed(match)
            guard candidate.id.hasPrefix(prefix), !ids.contains(candidate.id), !urls.contains(candidate.url),
                  candidate.streamID.map({ !streams.contains($0) }) ?? true else { continue }
            ids.insert(candidate.id)
            urls.insert(candidate.url)
            if let streamID = candidate.streamID { streams.insert(streamID) }
            result.append(match)
        }
        return result
    }
    #endif

    static func rank(_ feeds: [Feed], excluding current: Feed? = nil, provider: UUID,
                     history: [String: [Sample]], now: Date, weights: Weights = .init()) -> [Feed] {
        func value(_ feed: Feed) -> Double {
            let samples = weightedSamples(history[feed.id] ?? [], now: now)
            // The neutral comparison point isn't a score assigned to a stream. No observations
            // contribute no adjustment, and a single observation has less influence than several.
            func evidence(_ observation: (Sample) -> Double?) -> Double {
                var weight = 0.0
                var total = 0.0
                for (sample, recency) in samples {
                    guard let measured = observation(sample) else { continue }
                    weight += recency
                    total += (measured - 0.5) * recency
                }
                return total / (2 + weight)
            }
            let quality: Double
            if samples.contains(where: { ($0.0.height ?? 0) > 0 }) {
                quality = evidence { sample in
                    sample.height.flatMap { $0 > 0 ? qualityValue($0, frameRate: sample.frameRate) : nil }
                }
            } else if case .advertised(let height) = Self.quality(name: feed.name, measuredHeight: nil) {
                quality = (qualityValue(height) - 0.5) * 0.2
            } else {
                quality = 0
            }
            return weights.reliability * evidence { $0.started ? 1 : 0 }
                + weights.quality * quality
                + weights.stability * evidence { $0.stable.map { $0 ? 1 : 0 } }
                + weights.startup * evidence { $0.secondsToStart.map { 1 - min(max($0, 0) / 12, 1) } }
                + weights.preference * (feed.favorite ? 0.5 : 0)
        }
        let prefix = provider.uuidString + ":"
        var ids = Set([current?.id].compactMap { $0 })
        var addresses = Set([current?.url].compactMap { $0 })
        var streams = Set([current?.streamID].compactMap { $0 })
        return feeds.enumerated()
            .filter { $0.element.id.hasPrefix(prefix) }
            .map { (order: $0.offset, feed: $0.element, adjustment: value($0.element)) }
            .sorted {
                if $0.adjustment != $1.adjustment { return $0.adjustment > $1.adjustment }
                return $0.order < $1.order
            }
            .compactMap { candidate in
                let feed = candidate.feed
                guard !ids.contains(feed.id), !addresses.contains(feed.url),
                      feed.streamID.map({ !streams.contains($0) }) ?? true else { return nil }
                ids.insert(feed.id)
                addresses.insert(feed.url)
                if let stream = feed.streamID { streams.insert(stream) }
                return feed
            }
    }

    /// Each observation with its weight: halved every 7 days, gone after 30. A failure from the
    /// last day counts double, so a feed that just failed drops at once and then recovers as the
    /// failure ages or new plays succeed. Samples are stored by day, so "the last day" is today
    /// or yesterday's bucket.
    static func weightedSamples(_ samples: [Sample], now: Date) -> [(Sample, Double)] {
        samples.compactMap { sample -> (Sample, Double)? in
            let age = now.timeIntervalSince(sample.date)
            guard age >= 0, age < historyLifetime else { return nil }
            let recency = pow(0.5, age / (7 * 86_400))
            return (sample, !sample.started && age < recentFailureWindow ? recency * 2 : recency)
        }
    }

    static let recentFailureWindow: TimeInterval = 86_400

    // MARK: Displayed scores

    /// What the Alternate Feeds and Sports cards may say about one feed (Experimental 8). Every
    /// state says how much evidence stands behind it; unknown factors stay unknown.
    ///
    /// - Not measured: no play of this feed on this Apple TV in 30 days, and its name advertises
    ///   nothing. No score.
    /// - Estimated: no play yet, but the provider's channel name advertises a resolution. The card
    ///   says "Estimated" beside "Advertised 1080p" and shows no number: resolution alone says
    ///   nothing about reliability, stability or startup.
    /// - Preliminary: at least one real observation on this Apple TV (a start, including the one
    ///   playing now, or a failure to start). The score uses only the factors measured so far,
    ///   re-weighted among themselves, and the card says how many factors it rests on.
    /// - Verified: at least four plays in 30 days, the newest within 14 days, at least two
    ///   stability verdicts and a measured resolution.
    struct Summary: Equatable {
        enum Confidence: Equatable { case preliminary, verified }
        /// Measured factors. Preference is the viewer's own choice and never counts as evidence.
        enum Factor: String, CaseIterable, Equatable { case reliability, quality, stability, startup }
        enum State: Equatable {
            case notMeasured
            case estimated
            /// 0-100 from the measured factors only.
            case scored(Int, confidence: Confidence)
        }
        let state: State
        let quality: Quality
        /// The newest measured source frame rate, nil when never measured.
        let frameRate: Double?
        let plays: Int
        let failures: Int
        /// Days since the newest play, nil when none.
        let lastPlayedDaysAgo: Int?
        /// Median seconds to first picture over successful plays, nil when none.
        let typicalStartSeconds: Double?
        /// The measured factors a score rests on, in weight order.
        let factors: [Factor]
    }

    static let verifiedPlays = 4
    static let verifiedStabilityVerdicts = 2
    static let verifiedFreshness: TimeInterval = 14 * 86_400

    /// The card's headline, always naming its confidence.
    static func scoreText(_ summary: Summary) -> String {
        switch summary.state {
        case .notMeasured: "Not measured"
        case .estimated: "Estimated"
        case .scored(let score, .preliminary): "Preliminary \(score)"
        case .scored(let score, .verified): "Verified \(score)"
        }
    }

    /// One line for a list row (Sports streams): "Preliminary 72 · Measured 720p · 59.94 fps · 1 play".
    static func cardLine(_ summary: Summary) -> String {
        [scoreText(summary), qualityText(summary.quality, frameRate: summary.frameRate), statsText(summary)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// Experimental 9: one Alternate Feeds card, line by line. In the Experimental 8 physical test,
    /// ESPN 4K's card put the
    /// badge, "Playing" and "Measured 4K · 59.94 fps" on one line and the plays, start time and
    /// factors on another, each cut to one line; the badge read "Preliminar…". Now each fact has a
    /// line of its own. The score line is never truncated, the measurement line names resolution
    /// and frame rate only, and the evidence line is compact and may wrap.
    struct CardContent: Equatable {
        /// "Preliminary 76", "Verified 88", "Estimated" or "Not measured". Drawn at its full size.
        let score: String
        /// "Measured 4K · 59.94 fps" or "Advertised 1080p"; nil when nothing is known.
        let quality: String?
        /// "1 play · starts in 2 s · 3/4 factors"; nil before any play.
        let evidence: String?
    }

    static func cardContent(_ summary: Summary) -> CardContent {
        let evidence = [statsText(summary), compactBasisText(summary)].compactMap { $0 }
        return CardContent(score: scoreText(summary),
                           quality: qualityText(summary.quality, frameRate: summary.frameRate),
                           evidence: evidence.isEmpty ? nil : evidence.joined(separator: " · "))
    }

    /// "3/4 factors", the card's short form of `basisText`.
    static func compactBasisText(_ summary: Summary) -> String? {
        guard case .scored = summary.state, summary.factors.count < Summary.Factor.allCases.count else { return nil }
        return "\(summary.factors.count)/\(Summary.Factor.allCases.count) factors"
    }

    /// "2 of 4 factors measured", while a score rests on only some of them.
    static func basisText(_ summary: Summary) -> String? {
        guard case .scored = summary.state, summary.factors.count < Summary.Factor.allCases.count else { return nil }
        return "\(summary.factors.count) of \(Summary.Factor.allCases.count) factors measured"
    }

    /// Measured and advertised quality are labelled as such; unknown says nothing.
    static func qualityText(_ quality: Quality, frameRate: Double? = nil) -> String? {
        switch quality {
        case .measured(let height):
            guard let name = resolutionName(height) else { return nil }
            guard let frameRate, frameRate.isFinite, frameRate > 1 else { return "Measured \(name)" }
            return "Measured \(name) · " + String(format: "%.4g fps", frameRate)
        case .advertised(let height): return resolutionName(height).map { "Advertised \($0)" }
        case .unknown: return nil
        }
    }

    static func resolutionName(_ height: Int) -> String? {
        switch height {
        case ..<1: nil
        case 2000...: "4K"
        case 1000...: "1080p"
        case 700...: "720p"
        default: "\(height)p"
        }
    }

    static func summary(for feed: Feed, samples: [Sample], measuredHeight: Int? = nil, now: Date,
                        weights: Weights = .init()) -> Summary {
        let weighted = weightedSamples(samples, now: now)
        let plays = weighted.count
        let failures = weighted.filter { !$0.0.started }.count
        // The newest measurement describes the feed as it is now, not its best day.
        let newestMeasured = weighted.map(\.0).filter { ($0.height ?? 0) > 0 }.max { $0.date < $1.date }
        let quality = Self.quality(name: feed.name, measuredHeight: measuredHeight ?? newestMeasured?.height)
        let frameRate = newestMeasured?.frameRate.flatMap { $0.isFinite && $0 > 1 ? $0 : nil }
        let starts = weighted.compactMap { $0.0.started ? $0.0.secondsToStart : nil }.sorted()
        let typical = starts.isEmpty ? nil : starts[starts.count / 2]
        let newest = weighted.map(\.0.date).max()
        let days = newest.map { max(0, Int(now.timeIntervalSince($0) / 86_400)) }
        guard plays > 0 else {
            let state: Summary.State = if case .unknown = quality { .notMeasured } else { .estimated }
            return Summary(state: state, quality: quality, frameRate: frameRate, plays: 0, failures: 0,
                           lastPlayedDaysAgo: nil, typicalStartSeconds: nil, factors: [])
        }
        func average(_ value: (Sample) -> Double?) -> Double? {
            var total = 0.0, weight = 0.0
            for (sample, recency) in weighted {
                guard let measured = value(sample) else { continue }
                total += measured * recency
                weight += recency
            }
            return weight > 0 ? total / weight : nil
        }
        // Only measured factors count; their weights are renormalised. Advertised resolution never
        // contributes to a displayed score.
        var parts: [(factor: Summary.Factor?, value: Double, weight: Double)] = []
        if let value = average({ $0.started ? 1 : 0 }) { parts.append((.reliability, value, weights.reliability)) }
        if case .measured(let height) = quality {
            parts.append((.quality, qualityValue(height, frameRate: frameRate), weights.quality))
        }
        if let value = average({ $0.stable.map { $0 ? 1 : 0 } }) { parts.append((.stability, value, weights.stability)) }
        if let value = average({ $0.secondsToStart.map { 1 - min(max($0, 0) / 12, 1) } }) {
            parts.append((.startup, value, weights.startup))
        }
        parts.append((nil, feed.favorite ? 1 : 0.5, weights.preference))
        let total = parts.reduce(0) { $0 + $1.weight }
        let score = Int((parts.reduce(0) { $0 + $1.value * $1.weight } / max(total, 1) * 100).rounded())
        let verdicts = weighted.filter { $0.0.stable != nil }.count
        let fresh = newest.map { now.timeIntervalSince($0) <= verifiedFreshness } ?? false
        let measuredQuality: Bool = if case .measured = quality { true } else { false }
        let verified = plays >= verifiedPlays && verdicts >= verifiedStabilityVerdicts && fresh && measuredQuality
        return Summary(state: .scored(min(100, max(0, score)), confidence: verified ? .verified : .preliminary),
                       quality: quality, frameRate: frameRate, plays: plays, failures: failures,
                       lastPlayedDaysAgo: days, typicalStartSeconds: typical, factors: parts.compactMap(\.factor))
    }

    // MARK: Event identity

    /// Words that name a feed's variant, not its station: "US: ESPN FHD" and "USA | ESPN HD" are
    /// one station; "AL: Birmingham NBC" and "AK: Anchorage NBC" are two.
    private static let variantWords: Set<String> = [
        "hd", "fhd", "uhd", "sd", "4k", "8k", "hevc", "h265", "h264", "1080p", "1080i", "720p", "2160p",
        "50fps", "60fps", "backup", "alt", "raw", "vip", "us", "usa", "uk", "ca", "en", "eng", "live",
    ]

    static func stationIdentity(_ name: String) -> String {
        words(name).filter { !variantWords.contains($0) }.joined(separator: " ")
    }

    /// True when one guide listing is attached to more than one station. Many IPTV catalogs give
    /// every regional affiliate of a network the same guide ID; that listing then shows one
    /// market's game while each affiliate airs its own, so it cannot prove which game a given
    /// affiliate carries. Quality and backup variants of one station do not count.
    static func listingIsShared(byStationsNamed names: [String]) -> Bool {
        Set(names.map(stationIdentity).filter { !$0.isEmpty }).count > 1
    }

    /// Experimental 6: which strict same-event matches may play or be offered. Channel-name matches
    /// (a dedicated event feed naming both teams, the league and the kickoff) stay. A guide match
    /// stays only when its listing belongs to one station, so a national network's quality
    /// variants (ESPN HD, ESPN FHD) stay while regional affiliates sharing one listing do not.
    /// `stationsOnListing` is nil when the provider's listing map is unavailable; then nothing
    /// shows the listing belongs to one station, and the guide match is left out.
    static func eligibleMatches<Match>(_ strict: [Match], isGuide: (Match) -> Bool, channelName: (Match) -> String,
                                       stationsOnListing: (Match) -> [String]?) -> (eligible: [Match], sharedRejected: Int) {
        var shared = 0
        let eligible = strict.filter { match in
            guard isGuide(match) else { return true }
            guard let stations = stationsOnListing(match) else { return false }
            if listingIsShared(byStationsNamed: stations + [channelName(match)]) {
                shared += 1
                return false
            }
            return true
        }
        return (eligible, shared)
    }

    /// The Watch Live queue: eligible matches ranked by this engine, best first, at most `limit`.
    /// The Sports coordinator tries them in this order, one at a time.
    static func watchLiveQueue<Match>(_ eligible: [Match], feed: (Match) -> Feed, provider: UUID,
                                      history: [String: [Sample]], now: Date, limit: Int) -> [Match] {
        var byID: [String: Match] = [:]
        let feeds = eligible.map { match -> Feed in
            let feed = feed(match)
            if byID[feed.id] == nil { byID[feed.id] = match }
            return feed
        }
        return rank(feeds, provider: provider, history: history, now: now).prefix(limit).compactMap { byID[$0.id] }
    }

    /// What a card can say about a feed's measured behaviour on this Apple TV, or nil before any
    /// play: "4 plays · starts in 2 s · 1 failed".
    static func statsText(_ summary: Summary) -> String? {
        guard summary.plays > 0 else { return nil }
        var parts = [summary.plays == 1 ? "1 play" : "\(summary.plays) plays"]
        if let start = summary.typicalStartSeconds { parts.append("starts in \(max(1, Int(start.rounded()))) s") }
        if summary.failures > 0 { parts.append("\(summary.failures) failed") }
        return parts.joined(separator: " · ")
    }

    static func quality(name: String, measuredHeight: Int?) -> Quality {
        if let measuredHeight, measuredHeight > 0 { return .measured(measuredHeight) }
        let tokens = Set(words(name))
        if !tokens.isDisjoint(with: ["4k", "uhd", "2160p"]) { return .advertised(2160) }
        if !tokens.isDisjoint(with: ["fhd", "1080p"]) { return .advertised(1080) }
        if tokens.contains("720p") { return .advertised(720) }
        // "HD" and "SD" alone do not identify a resolution.
        return .unknown
    }

    static func qualityValue(_ height: Int) -> Double {
        if height >= 2160 { return 1 }
        if height >= 1080 { return 0.7 }
        if height >= 720 { return 0.4 }
        return 0.15
    }

    /// Experimental 8: a measured 50/60 fps source (sports motion) adds a small step, never past
    /// the next resolution tier. An unknown rate adds nothing.
    static func qualityValue(_ height: Int, frameRate: Double?) -> Double {
        let base = qualityValue(height)
        guard let frameRate, frameRate.isFinite, frameRate >= 49 else { return base }
        return min(1, base + 0.1)
    }

    /// Title and time alone may describe unrelated episodes or two games on adjacent stations.
    /// Across distinct guide keys require corroborating episode, subtitle or descriptive text.
    static func sameProgramme(title: String, subtitle: String?, episode: String?, summary: String?,
                              otherTitle: String, otherSubtitle: String?, otherEpisode: String?, otherSummary: String?,
                              sameGuideKey: Bool, startDifference: TimeInterval, endDifference: TimeInterval) -> Bool {
        let titleWords = words(title)
        guard !titleWords.isEmpty, titleWords == words(otherTitle), abs(startDifference) <= 120,
              abs(endDifference) <= 300 else { return false }
        let evidence = [(episode, otherEpisode, 1), (subtitle, otherSubtitle, 2), (summary, otherSummary, 8)]
        let compare = evidence.map { (words($0.0 ?? ""), words($0.1 ?? ""), $0.2) }
        guard !compare.contains(where: { !$0.0.isEmpty && !$0.1.isEmpty && $0.0 != $0.1 }) else { return false }
        return sameGuideKey || compare.contains { $0.0.count >= $0.2 && $0.0 == $0.1 }
    }

    static func words(_ string: String) -> [String] {
        string.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    private static let kickoffZoneIdentifiers: [String: String] = [
        "ET": "America/New_York", "CT": "America/Chicago", "MT": "America/Denver", "PT": "America/Los_Angeles",
        "UTC": "UTC", "GMT": "UTC"
    ]

    private static let kickoffFixedZoneOffsets: [String: Int] = [
        "EST": -5 * 3_600, "EDT": -4 * 3_600, "CST": -6 * 3_600, "CDT": -5 * 3_600,
        "MST": -7 * 3_600, "MDT": -6 * 3_600, "PST": -8 * 3_600, "PDT": -7 * 3_600,
        "BST": 1 * 3_600, "CET": 1 * 3_600, "CEST": 2 * 3_600
    ]

    private static func kickoffTimeZone(_ abbreviation: String) -> TimeZone? {
        if let id = kickoffZoneIdentifiers[abbreviation] { return TimeZone(identifier: id) }
        if let seconds = kickoffFixedZoneOffsets[abbreviation] { return TimeZone(secondsFromGMT: seconds) }
        return nil
    }

    /// Counts every explicit zoned timestamp annotation in `text` (ISO-8601, 12-hour zoned, or
    /// 24-hour zoned). Any string with more than one annotation is contradictory and fails closed.
    private static func kickoffAnnotationCount(in uppercased: String) -> Int {
        let iso = uppercased.matches(of: #/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?(?:Z|[+-]\d{2}:\d{2})/#).count
        let clock12 = uppercased.matches(of:
            #/\b\d{1,2}:\d{2}\s*(?:AM|PM)\s+(?:ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#).count
        let clock24 = uppercased.matches(of:
            #/\b(?:[01]?\d|2[0-3]):[0-5]\d\s+(?:ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#).count
        return iso + clock12 + clock24
    }

    /// Extracts an explicit doubleheader game number ("Game 1", "Gm 2", "G1") when present.
    static func doubleheaderGameNumber(in text: String) -> Int? {
        let upper = text.uppercased()
        let matches = upper.matches(of: #/\b(?:GAME|GM\.?|G)\s*([12])\b/#)
        let numbers = Set(matches.compactMap { Int($0.output.1) })
        return numbers.count == 1 ? numbers.first : nil
    }

    /// True when both strings specify explicit doubleheader game numbers and they disagree.
    static func doubleheaderConflicts(_ lhs: String, _ rhs: String) -> Bool {
        guard let a = doubleheaderGameNumber(in: lhs), let b = doubleheaderGameNumber(in: rhs) else { return false }
        return a != b
    }

    /// Parses a single explicit zoned timestamp in `name` and returns its absolute delta in seconds
    /// from `kickoff`, or `nil` if unzoned, malformed, or containing multiple timestamps.
    static func zonedKickoffDelta(_ name: String, from kickoff: Date) -> TimeInterval? {
        let upper = name.uppercased()
        guard kickoffAnnotationCount(in: upper) == 1 else { return nil }
        let formatter = ISO8601DateFormatter()
        let iso = name.matches(of: #/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})/#)
            .compactMap { formatter.date(from: String($0.output)) }
        if iso.count == 1, let ts = iso.first { return abs(ts.timeIntervalSince(kickoff)) }
        guard iso.isEmpty else { return nil }
        func delta(year: Int?, month: Int, day: Int, hour: Int, minute: Int, zone: TimeZone) -> TimeInterval? {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let expected = calendar.dateComponents([.year], from: kickoff)
            var comps = DateComponents()
            comps.year = year ?? expected.year ?? 2026
            comps.month = month; comps.day = day; comps.hour = hour; comps.minute = minute; comps.timeZone = zone
            guard let parsed = calendar.date(from: comps) else { return nil }
            return abs(parsed.timeIntervalSince(kickoff))
        }
        let m12 = upper.matches(of:
            #/\b(\d{1,2})\/(\d{1,2})\s+@?\s*(\d{1,2}):(\d{2})\s*(AM|PM)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        if m12.count == 1, let g = m12.first?.output,
           let mo = Int(g.1), let dy = Int(g.2), let hr = Int(g.3), (1...12).contains(hr),
           let mn = Int(g.4), (0...59).contains(mn), let z = kickoffTimeZone(String(g.6)) {
            return delta(year: nil, month: mo, day: dy, hour: hr % 12 + (g.5 == "PM" ? 12 : 0), minute: mn, zone: z)
        }
        let m24 = upper.matches(of:
            #/\b(\d{1,2})\/(\d{1,2})\s+@?\s*([01]?\d|2[0-3]):([0-5]\d)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        if m24.count == 1, let g = m24.first?.output,
           let mo = Int(g.1), let dy = Int(g.2), let hr = Int(g.3),
           let mn = Int(g.4), let z = kickoffTimeZone(String(g.5)) {
            return delta(year: nil, month: mo, day: dy, hour: hr, minute: mn, zone: z)
        }
        let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        let n12 = upper.matches(of:
            #/\b(\d{1,2})\s+(JAN(?:UARY)?|FEB(?:RUARY)?|MAR(?:CH)?|APR(?:IL)?|MAY|JUN(?:E)?|JUL(?:Y)?|AUG(?:UST)?|SEP(?:TEMBER)?|OCT(?:OBER)?|NOV(?:EMBER)?|DEC(?:EMBER)?)\.?(?:\s+(20\d{2}))?\s+@?\s*(\d{1,2}):(\d{2})\s*(AM|PM)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        if n12.count == 1, let g = n12.first?.output,
           let dy = Int(g.1), let mo = months.firstIndex(of: String(g.2.prefix(3))),
           let hr = Int(g.4), (1...12).contains(hr), let mn = Int(g.5), (0...59).contains(mn),
           let z = kickoffTimeZone(String(g.7)) {
            return delta(year: g.3.flatMap { Int($0) }, month: mo + 1, day: dy,
                         hour: hr % 12 + (g.6 == "PM" ? 12 : 0), minute: mn, zone: z)
        }
        let n24 = upper.matches(of:
            #/\b(\d{1,2})\s+(JAN(?:UARY)?|FEB(?:RUARY)?|MAR(?:CH)?|APR(?:IL)?|MAY|JUN(?:E)?|JUL(?:Y)?|AUG(?:UST)?|SEP(?:TEMBER)?|OCT(?:OBER)?|NOV(?:EMBER)?|DEC(?:EMBER)?)\.?(?:\s+(20\d{2}))?\s+@?\s*([01]?\d|2[0-3]):([0-5]\d)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        if n24.count == 1, let g = n24.first?.output,
           let dy = Int(g.1), let mo = months.firstIndex(of: String(g.2.prefix(3))),
           let hr = Int(g.4), let mn = Int(g.5), let z = kickoffTimeZone(String(g.6)) {
            return delta(year: g.3.flatMap { Int($0) }, month: mo + 1, day: dy, hour: hr, minute: mn, zone: z)
        }
        return nil
    }

    /// Checks whether a parsed zoned date/time agrees with `kickoff` within a bounded ±15 min
    /// tolerance (accommodating tip-off / rain-delay shifts while still rejecting wrong days,
    /// wrong timezones, and other-game slots).
    private static func zonedDateMatches(year: Int?, month: Int, day: Int, hour: Int, minute: Int,
                                         zone: TimeZone, kickoff: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let expected = calendar.dateComponents([.year], from: kickoff)
        let resolvedYear = year ?? expected.year ?? 2026
        var comps = DateComponents()
        comps.year = resolvedYear
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.timeZone = zone
        guard let parsed = calendar.date(from: comps) else { return false }
        return abs(parsed.timeIntervalSince(kickoff)) <= 15 * 60
    }

    /// A date without a kickoff is insufficient (for example a same-day doubleheader).
    /// Undated/timeless names can still be shown by Sports' manual discovery.
    static func namesKickoff(_ name: String, at kickoff: Date) -> Bool {
        let upper = name.uppercased()
        guard kickoffAnnotationCount(in: upper) == 1 else { return false }
        let formatter = ISO8601DateFormatter()
        let iso = name.matches(of: #/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})/#)
            .compactMap { formatter.date(from: String($0.output)) }
        if iso.count == 1, let timestamp = iso.first {
            return abs(timestamp.timeIntervalSince(kickoff)) <= 15 * 60
        }
        guard iso.isEmpty else { return false }
        let matches12 = upper.matches(of:
            #/\b(\d{1,2})\/(\d{1,2})\s+@?\s*(\d{1,2}):(\d{2})\s*(AM|PM)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        if matches12.count == 1, let groups = matches12.first?.output,
           let month = Int(groups.1), let day = Int(groups.2), let hour = Int(groups.3),
           (1...12).contains(hour), let minute = Int(groups.4), (0...59).contains(minute),
           let zone = kickoffTimeZone(String(groups.6)) {
            return zonedDateMatches(year: nil, month: month, day: day,
                                    hour: hour % 12 + (groups.5 == "PM" ? 12 : 0),
                                    minute: minute, zone: zone, kickoff: kickoff)
        }
        let matches24 = upper.matches(of:
            #/\b(\d{1,2})\/(\d{1,2})\s+@?\s*([01]?\d|2[0-3]):([0-5]\d)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        guard matches24.count == 1, let groups = matches24.first?.output,
              let month = Int(groups.1), let day = Int(groups.2), let hour = Int(groups.3),
              let minute = Int(groups.4), let zone = kickoffTimeZone(String(groups.5)) else { return false }
        return zonedDateMatches(year: nil, month: month, day: day, hour: hour, minute: minute, zone: zone, kickoff: kickoff)
    }

    /// Dated event slots used by tennis providers (e.g. "11 Dec 10:10 AM ET" or "11 Dec 15:10 UTC").
    /// Match the date in the advertised zone, not the device zone. Unzoned, repeated or
    /// malformed timestamps are never promoted to confirmed identity.
    static func tennisKickoff(_ name: String, at kickoff: Date) -> (agrees: Bool, prefix: String) {
        let text = name.uppercased()
        guard kickoffAnnotationCount(in: text) == 1 else { return (false, "") }
        let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        let named12 = text.matches(of:
            #/\b(\d{1,2})\s+(JAN(?:UARY)?|FEB(?:RUARY)?|MAR(?:CH)?|APR(?:IL)?|MAY|JUN(?:E)?|JUL(?:Y)?|AUG(?:UST)?|SEP(?:TEMBER)?|OCT(?:OBER)?|NOV(?:EMBER)?|DEC(?:EMBER)?)\.?(?:\s+(20\d{2}))?\s+@?\s*(\d{1,2}):(\d{2})\s*(AM|PM)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        if named12.count == 1, let match = named12.first {
            let g = match.output
            guard let day = Int(g.1), let month = months.firstIndex(of: String(g.2.prefix(3))),
                  let hour = Int(g.4), (1...12).contains(hour), let minute = Int(g.5), (0...59).contains(minute),
                  let zone = kickoffTimeZone(String(g.7)) else { return (false, "") }
            let prefix = String(text[..<match.range.lowerBound])
            return (zonedDateMatches(year: g.3.flatMap { Int($0) }, month: month + 1, day: day,
                                     hour: hour % 12 + (g.6 == "PM" ? 12 : 0),
                                     minute: minute, zone: zone, kickoff: kickoff), prefix)
        }
        let named24 = text.matches(of:
            #/\b(\d{1,2})\s+(JAN(?:UARY)?|FEB(?:RUARY)?|MAR(?:CH)?|APR(?:IL)?|MAY|JUN(?:E)?|JUL(?:Y)?|AUG(?:UST)?|SEP(?:TEMBER)?|OCT(?:OBER)?|NOV(?:EMBER)?|DEC(?:EMBER)?)\.?(?:\s+(20\d{2}))?\s+@?\s*([01]?\d|2[0-3]):([0-5]\d)\s+(ET|CT|MT|PT|EST|EDT|CST|CDT|MST|MDT|PST|PDT|UTC|GMT|BST|CET|CEST)\b/#)
        if named24.count == 1, let match = named24.first {
            let g = match.output
            guard let day = Int(g.1), let month = months.firstIndex(of: String(g.2.prefix(3))),
                  let hour = Int(g.4), let minute = Int(g.5),
                  let zone = kickoffTimeZone(String(g.6)) else { return (false, "") }
            let prefix = String(text[..<match.range.lowerBound])
            return (zonedDateMatches(year: g.3.flatMap { Int($0) }, month: month + 1, day: day,
                                     hour: hour, minute: minute, zone: zone, kickoff: kickoff), prefix)
        }
        guard named12.isEmpty, named24.isEmpty,
              namesKickoff(name, at: kickoff), let at = name.lastIndex(of: "@") else { return (false, "") }
        return (true, String(name[..<at]))
    }
}

/// Experimental 6: what Sports Watch Live considered, confirmed and ranked, for the lifecycle
/// journal (exported with Play/Pause-hold). Channel names only: never an address or account.
enum TVSmartStreamDiagnostics {
    static func selectionDetail(considered: Int, confirmed: Int, ranked: [String]) -> String {
        let order = ranked.isEmpty ? "none" : ranked.map { $0.replacingOccurrences(of: ">", with: " ") }.joined(separator: " > ")
        return "considered=\(considered) confirmed=\(confirmed) ranked=\(order)"
    }

    #if !KYRO_SMART_STREAM_HOST_CHECKS
    @MainActor static func recordSelection(considered: Int, confirmed: Int, ranked: [String]) {
        KyroLifecycleJournal.record("sports", "tv_stream_selection",
                                    selectionDetail(considered: considered, confirmed: confirmed, ranked: ranked))
    }

    @MainActor static func recordAttempt(_ name: String, outcome: String) {
        KyroLifecycleJournal.record("sports", "tv_stream_\(outcome)", "channel=\(name)")
    }
    #endif
}

/// Experimental 8: one live play's measurement, from the tune request to its end. Before this, a
/// play was written only when it ended, and the engine's resolution hook was never connected, so
/// the feed on screen always read "Not measured" while the player showed 720p, H.264, 59.94 fps.
///
/// Now the first picture writes a provisional sample at once (it survives a relaunch), a later
/// engine measurement refines that same sample, and the end of the play completes it. Each write
/// names the sample it replaces, so one play never adds more than one observation.
struct TVSmartStreamObservation: Equatable {
    struct Measurement: Equatable {
        var height: Int
        var frameRate: Double?
    }

    struct Write: Equatable {
        let sample: TVSmartStreamSelection.Sample
        let replacing: TVSmartStreamSelection.Sample?
    }

    /// A stall at least this long makes the play unstable.
    static let stallSeconds: Double = 3
    /// A play this long with no long stall earns a stability verdict.
    static let stableAfterSeconds: Double = 30
    /// The engine reports source dimensions shortly after the first frame; check again then.
    static let measurementDelaySeconds: Double = 6
    /// Experimental 9: a second local read for sources whose dimensions arrive later (some 4K
    /// HEVC feeds). Reads the engine's own values only; never a probe or a connection.
    static let lateMeasurementDelaySeconds: Double = 15

    let channelID: String
    let requestedAt: Double
    private(set) var motionAt: Double?
    var bufferAt: Double?
    var stabilityFailed = false
    private(set) var measurement: Measurement?
    /// The sample this play last stored, nil before its first picture.
    private(set) var recorded: TVSmartStreamSelection.Sample?

    init(channelID: String, requestedAt: Double) {
        self.channelID = channelID
        self.requestedAt = requestedAt
    }

    var hasStarted: Bool { motionAt != nil }

    /// Takes a measurement only when it reports real dimensions; zero means not known yet.
    mutating func measure(_ value: Measurement?) -> Bool {
        guard let value, value.height > 0 else { return false }
        let rate = value.frameRate.flatMap { $0.isFinite && $0 > 1 ? $0 : nil }
        let next = Measurement(height: value.height, frameRate: rate ?? measurement?.frameRate)
        guard next != measurement else { return false }
        measurement = next
        return true
    }

    /// The first picture: a provisional, successful sample with its startup time.
    mutating func firstPicture(at now: Double, measurement value: Measurement?, day: Date) -> Write? {
        guard motionAt == nil else { return nil }
        motionAt = now
        _ = measure(value)
        return store(sample(day: day, stable: nil, started: true))
    }

    /// A measurement that arrived after the first picture refines the provisional sample.
    mutating func refine(_ value: Measurement?, day: Date) -> Write? {
        guard let recorded, measure(value) else { return nil }
        return store(sample(day: day, stable: recorded.stable, started: recorded.started))
    }

    /// The 30 s checkpoint with the engine's current measurement (Experimental 9). Before this, the
    /// measurement was absorbed first and then dropped whenever the checkpoint wrote nothing (a stall
    /// in progress, or a verdict already stored). The absorbed value no longer counted as "new", so
    /// no later refine stored it either, and the card kept an unmeasured sample until the play ended.
    mutating func checkpoint(at now: Double, measurement value: Measurement?, day: Date) -> Write? {
        let changed = measure(value)
        if let write = checkpoint(at: now, day: day) { return write }
        guard changed, let recorded else { return nil }
        return store(sample(day: day, stable: recorded.stable, started: recorded.started))
    }

    /// Thirty seconds into a play the stability verdict is known; the card need not wait for the
    /// viewer to leave. A stall in progress gives no verdict yet.
    mutating func checkpoint(at now: Double, day: Date) -> Write? {
        guard let motionAt, let recorded, recorded.stable == nil, bufferAt == nil,
              now - motionAt >= Self.stableAfterSeconds else { return nil }
        return store(sample(day: day, stable: !stabilityFailed, started: true))
    }

    /// The play ended. Cancelling before the first picture is not a failure and writes nothing.
    mutating func finish(at now: Double, failure: Bool, includeStability: Bool,
                         measurement value: Measurement?, day: Date) -> Write? {
        let started = motionAt != nil
        guard started || failure else { return nil }
        _ = measure(value)
        let unstable = stabilityFailed || failure || bufferAt.map { now - $0 >= Self.stallSeconds } == true
        let longEnough = motionAt.map { now - $0 >= Self.stableAfterSeconds } ?? false
        let verdict: Bool? = started && includeStability && (unstable || longEnough) ? !unstable : nil
        // A verdict already earned at the checkpoint stands when this end gives none (background).
        return store(sample(day: day, stable: verdict ?? recorded?.stable, started: started))
    }

    private func sample(day: Date, stable: Bool?, started: Bool) -> TVSmartStreamSelection.Sample {
        .init(date: day, started: started, secondsToStart: motionAt.map { $0 - requestedAt },
              stable: stable, height: measurement?.height, frameRate: measurement?.frameRate)
    }

    private mutating func store(_ sample: TVSmartStreamSelection.Sample) -> Write? {
        let write = Write(sample: sample, replacing: recorded)
        recorded = sample
        return write
    }

    /// Samples are stored by day only: no viewing timestamps.
    static func day(_ date: Date) -> Date {
        Date(timeIntervalSince1970: floor(date.timeIntervalSince1970 / 86_400) * 86_400)
    }
}

/// Device-local bounded observations. Keys are salted digests; no programmes, names, URLs,
/// account IDs, credentials or viewing timestamps beyond the sample's day are stored.
@MainActor
final class TVSmartStreamHistory {
    private static let dataKey = "kyro.tv.smartStream.history.v1"
    private static let saltKey = "kyro.tv.smartStream.salt.v1"
    private let defaults: UserDefaults
    private let salt: String
    private var values: [String: [TVSmartStreamSelection.Sample]]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        salt = defaults.string(forKey: Self.saltKey) ?? UUID().uuidString
        defaults.set(salt, forKey: Self.saltKey)
        values = defaults.data(forKey: Self.dataKey)
            .flatMap { try? JSONDecoder().decode([String: [TVSmartStreamSelection.Sample]].self, from: $0) } ?? [:]
    }

    func observations(for feeds: [TVSmartStreamSelection.Feed]) -> [String: [TVSmartStreamSelection.Sample]] {
        var observations: [String: [TVSmartStreamSelection.Sample]] = [:]
        for feed in feeds { observations[feed.id] = values[key(feed.id)] }
        return observations
    }

    /// Adds `sample`, or (Experimental 8) updates the provisional sample written when this play's
    /// first picture arrived. `previous` must be exactly the stored newest sample, so a play can
    /// only ever refine its own observation, never another play's.
    func record(_ sample: TVSmartStreamSelection.Sample, for id: String,
                replacing previous: TVSmartStreamSelection.Sample? = nil) {
        let digest = key(id)
        let cutoff = sample.date.addingTimeInterval(-TVSmartStreamSelection.historyLifetime)
        var samples = values[digest] ?? []
        if let previous, samples.last == previous { samples.removeLast() }
        values[digest] = Array((samples + [sample]).suffix(TVSmartStreamSelection.samplesPerFeed))
        values = values.filter { $0.value.last.map { $0.date > cutoff } ?? false }
        if values.count > 256 {
            let recent = values.sorted { ($0.value.last?.date ?? .distantPast) > ($1.value.last?.date ?? .distantPast) }
            values = Dictionary(uniqueKeysWithValues: Array(recent.prefix(256)))
        }
        if let data = try? JSONEncoder().encode(values) { defaults.set(data, forKey: Self.dataKey) }
    }

    private func key(_ id: String) -> String {
        Data(SHA256.hash(data: Data((salt + ":" + id).utf8))).base64EncodedString()
    }
}

/// Explicit, reversible, device-local confirmation that a specific channel carries a live event.
/// Scoped to provider, event and catalog revision, and expired with the event.
/// Never populated by manual playback starts or passive stream quality measurements.
/// Keys are salted SHA-256 digests; no channel names, URLs, or provider credentials are stored.
final class TVLocalMatchConfirmationStore {
    struct Entry: Codable, Equatable {
        let catalogRevision: Int
        let expiresAt: Date
    }

    private static let dataKey = "kyro.tv.localMatchConfirmation.v1"
    private static let saltKey = "kyro.tv.localMatchConfirmation.salt.v1"
    private static let maxEntries = 64
    private static let maximumLifetime: TimeInterval = 6 * 3_600
    private let defaults: UserDefaults
    private let salt: String
    private var entries: [String: Entry]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        salt = defaults.string(forKey: Self.saltKey) ?? UUID().uuidString
        defaults.set(salt, forKey: Self.saltKey)
        entries = defaults.data(forKey: Self.dataKey)
            .flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    func confirm(channelID: String, providerID: UUID, eventID: String, catalogRevision: Int,
                 eventStart: Date?, now: Date = .now) {
        prune(now: now)
        let eventEnd = (eventStart ?? now).addingTimeInterval(Self.maximumLifetime)
        let expiresAt = min(now.addingTimeInterval(Self.maximumLifetime), max(now.addingTimeInterval(15 * 60), eventEnd))
        entries[digest(channelID: channelID, providerID: providerID, eventID: eventID)] = Entry(
            catalogRevision: catalogRevision, expiresAt: expiresAt)
        if entries.count > Self.maxEntries {
            let newest = entries.sorted { $0.value.expiresAt > $1.value.expiresAt }
            entries = Dictionary(uniqueKeysWithValues: Array(newest.prefix(Self.maxEntries)))
        }
        persist()
    }

    func revoke(channelID: String, providerID: UUID, eventID: String) {
        entries.removeValue(forKey: digest(channelID: channelID, providerID: providerID, eventID: eventID))
        persist()
    }

    func isConfirmed(channelID: String, providerID: UUID, eventID: String, catalogRevision: Int,
                     now: Date = .now) -> Bool {
        let key = digest(channelID: channelID, providerID: providerID, eventID: eventID)
        guard let entry = entries[key] else { return false }
        guard entry.catalogRevision == catalogRevision, now < entry.expiresAt else {
            entries.removeValue(forKey: key)
            persist()
            return false
        }
        return true
    }

    private func prune(now: Date) {
        entries = entries.filter { now < $0.value.expiresAt }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Self.dataKey)
        }
    }

    private func digest(channelID: String, providerID: UUID, eventID: String) -> String {
        let payload = "\(salt)|\(providerID.uuidString)|\(eventID)|\(channelID)"
        return Data(SHA256.hash(data: Data(payload.utf8))).base64EncodedString()
    }
}
#endif
