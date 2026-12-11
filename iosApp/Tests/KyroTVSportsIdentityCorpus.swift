#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

/// Labels describe the fixture's intended live contents, not the strength of its metadata.
/// The only observed provider title is tagged separately. No provider URLs or IDs are used.
enum KyroTVSportsIdentityCorpus {
    struct Profile {
        let league: KyroSportLeague
        let home: String
        let away: String
        let short: String
        let alternate: String
        let typo: String
        let neighbor: String
        let other: String
        var tournament: String? = nil

        var category: String {
            switch league {
            case .soccer: "Fútbol"
            case .collegeFootball: "NCAAF"
            default: league.rawValue.uppercased()
            }
        }
        var pair: String { "\(home) vs \(away)" }
        var isTennis: Bool { league == .atp || league == .wta }
        var slot: String { tournament.map { "\($0): \(pair)" } ?? pair }
    }

    static let profiles: [Profile] = [
        .init(league: .nfl, home: "New York Giants", away: "Dallas Cowboys", short: "NYG at DAL",
              alternate: "NY Giants at Cowboys", typo: "Gaints vs Cowbays", neighbor: "Gaints vs Cowbays",
              other: "Philadelphia Eagles"),
        .init(league: .nba, home: "Los Angeles Lakers", away: "Boston Celtics", short: "LAL vs BOS",
              alternate: "LA Lakers vs Celtics", typo: "Lakres vs Celtcis", neighbor: "Bakers vs Celtcis",
              other: "Phoenix Suns"),
        .init(league: .collegeFootball, home: "Jacksonville State", away: "Sam Houston", short: "JXST at SHSU",
              alternate: "Jax State at Sam Houston State", typo: "Jacksnoville vs Houstno", neighbor: "Jacksonvile vs Houstno",
              other: "Liberty"),
        .init(league: .mlb, home: "New York Yankees", away: "Boston Red Sox", short: "NYY at BOS",
              alternate: "NY Yankees at Red Sox", typo: "Yankes vs Red Soxx", neighbor: "Yankes vs Red Soxx",
              other: "Baltimore Orioles"),
        .init(league: .nhl, home: "Los Angeles Kings", away: "New York Rangers", short: "LAK vs NYR",
              alternate: "LA Kings vs NY Rangers", typo: "Kigns vs Rangres", neighbor: "Wings vs Rangres",
              other: "Boston Bruins"),
        .init(league: .atp, home: "Rei Sakamoto", away: "Moïse Kouamé", short: "Sakamoto v Kouame",
              alternate: "Kouame, Moise vs Rei Sakamoto", typo: "Sakmoto vs Koume", neighbor: "Sakmoto vs Koume",
              other: "Gabriel Diallo", tournament: "Next Gen ATP Finals"),
        .init(league: .wta, home: "Iga Świątek", away: "Zheng Qinwen", short: "Swiatek v Qinwen",
              alternate: "Qinwen, Zheng vs Iga Swiatek", typo: "Switek vs Qinwn", neighbor: "Switek vs Qinwn",
              other: "Coco Gauff", tournament: "WTA Finals"),
        .init(league: .soccer, home: "Atlético Madrid", away: "Real Sociedad", short: "ATM vs RSO",
              alternate: "Atletico de Madrid contra Real Sociedad", typo: "Atletco vs Socieded",
              neighbor: "Atletco vs Socieded", other: "Real Betis"),
    ]

    struct Row {
        let label: String
        let matches: Bool
        var title: String = "Arena Live HD"
        var guide: String? = nil
        var summary: String? = nil
        var guideAge: TimeInterval = 0
        var guideOffset: TimeInterval = 0
        var expectedAuto: Bool? = nil
    }

    static func rows(_ p: Profile) -> [Row] {
        let zone = p.isTennis ? "@ 11 Dec 10:10 AM ET" : "12/11 10:10 AM ET"
        let dated = "\(p.slot) \(zone)"
        let stale = dated.replacingOccurrences(of: zone,
            with: p.isTennis ? "@ 10 Dec 10:10 AM ET" : "12/10 10:10 AM ET")
        var rows: [Row] = [
            .init(label: "full-guide", matches: true, guide: p.pair, expectedAuto: true),
            .init(label: "reverse-guide", matches: true, guide: "\(p.away) vs \(p.home)", expectedAuto: true),
            .init(label: "short-guide", matches: true, guide: p.short),
            .init(label: "alternate-guide", matches: true, guide: p.alternate),
            .init(label: "summary-only", matches: true, guide: p.category, summary: p.pair, expectedAuto: false),
            .init(label: "refresh-due-guide", matches: true, guide: p.pair, guideAge: 18 * 3_600, expectedAuto: true),
            .init(label: "expired-guide", matches: true, guide: p.pair, guideAge: 48 * 3_600, expectedAuto: false),
            .init(label: "wrong-opponent", matches: false, guide: "\(p.home) vs \(p.other)", expectedAuto: false),
            .init(label: "replay-guide", matches: false, guide: "\(p.pair) (Replay)", expectedAuto: false),
            .init(label: "late-guide", matches: false, guide: p.pair, guideOffset: 7_200, expectedAuto: false),
            .init(label: "dated-slot", matches: true, title: dated, expectedAuto: true),
            .init(label: "undated-slot", matches: true, title: p.slot, expectedAuto: false),
            .init(label: "previous-day-slot", matches: false, title: stale, expectedAuto: false),
            .init(label: "different-zone", matches: false,
                  title: dated.replacingOccurrences(of: " ET", with: " PT"), expectedAuto: false),
            .init(label: "mixed-timestamps", matches: false,
                  title: "\(p.slot) @ 2026-12-11T15:10:00Z / 12/11 11:10 AM ET", expectedAuto: false),
            .init(label: "contradictory-current-guide", matches: false,
                  title: dated, guide: "\(p.home) vs \(p.other)", expectedAuto: false),
            .init(label: "expired-conflicting-guide", matches: true, title: dated,
                  guide: "\(p.home) vs \(p.other)", guideAge: 48 * 3_600, expectedAuto: true),
            .init(label: "unrelated-current-studio", matches: true,
                  title: dated, guide: "Around the League", expectedAuto: true),
            .init(label: "two-typos", matches: true, title: p.typo, expectedAuto: false),
            // Same surface signal as the typo row, but a different feed. Reports of a near-name
            // collision must count against fuzzy precision even if the scorer cannot disambiguate.
            .init(label: "near-name-negative", matches: false, title: p.neighbor, expectedAuto: false),
        ]
        if p.isTennis {
            rows += [
                .init(label: "24h-zoned-slot", matches: true, title: "\(p.slot) @ 11 Dec 15:10 UTC", expectedAuto: true),
                .init(label: "cet-24h-slot", matches: true, title: "\(p.slot) @ 11 Dec 16:10 CET", expectedAuto: true),
                .init(label: "est-fixed-slot", matches: true, title: "\(p.slot) @ 11 Dec 10:10 AM EST", expectedAuto: true),
                .init(label: "24h-unzoned-slot", matches: true, title: "\(p.slot) @ 11 Dec 15:10", expectedAuto: false),
                .init(label: "24h-conflicting-slot", matches: false,
                      title: "\(p.slot) @ 11 Dec 15:10 UTC / 11 Dec 11:10 AM ET", expectedAuto: false),
                .init(label: "bare-finals", matches: true, title: "Finals: \(p.pair) \(zone)", expectedAuto: false),
                .init(label: "opposite-tour", matches: false,
                      title: "\(p.league == .wta ? "ATP" : "WTA") Finals: \(p.pair) \(zone)", expectedAuto: false),
                .init(label: "doubles", matches: false, guide: "Doubles: \(p.pair)", expectedAuto: false),
                .init(label: "both-initials", matches: true,
                      title: "\(p.tournament!): \(p.home.first!). \(p.home.split(separator: " ").last!) vs \(p.away.first!). \(p.away.split(separator: " ").last!) \(zone)",
                      expectedAuto: false),
            ]
        }
        if p.league == .soccer {
            rows += [
                .init(label: "football-localization", matches: true, guide: "Football: \(p.pair)"),
                .init(label: "soccer-other-code", matches: false, guide: "NFL Football: \(p.pair)", expectedAuto: false),
                .init(label: "multilingual-replay", matches: false,
                      guide: "Fútbol: \(p.pair) (Repetición)", expectedAuto: false),
                .init(label: "french-replay", matches: false,
                      guide: "Football: \(p.pair) (Rediffusion)", expectedAuto: false),
                .init(label: "german-replay", matches: false,
                      guide: "Football: \(p.pair) (Wiederholung)", expectedAuto: false),
            ]
        }
        return rows
    }

    static let start = Date(timeIntervalSince1970: 1_797_001_800) // 2026-12-11 15:10 UTC
    static let now = start.addingTimeInterval(75 * 60)

    static func event(_ p: Profile) -> KyroSportsGame {
        func side(_ name: String, _ away: Bool) -> KyroGameTeam {
            let abbr = p.short.components(separatedBy: p.short.contains(" at ") ? " at " :
                (p.short.contains(" v ") ? " v " : " vs "))
            let words = name.split(separator: " ")
            let splitName = [.nfl, .nba, .nhl, .mlb].contains(p.league)
            let nicknameLength = p.league == .mlb && away ? 2 : 1
            return .init(team: .init(id: away ? "away" : "home", league: p.league,
                abbreviation: abbr[away ? 1 : 0],
                nickname: splitName ? words.suffix(nicknameLength).joined(separator: " ") : name,
                location: splitName ? words.dropLast(nicknameLength).joined(separator: " ") : nil))
        }
        return .init(id: .init(provider: "fixture", league: p.league, rawID: "identity"), league: p.league,
                     startTime: start, status: .live, home: side(p.home, false), away: side(p.away, true),
                     tournament: p.tournament, isSingles: p.isTennis)
    }

    struct Input {
        let provider: UUID
        let request: KyroSportsStreamMatchRequest
        let channel: LiveTVChannel
        let guide: EPGIndex?
    }

    static func input(_ row: Row, profile: Profile, provider: UUID) throws -> Input {
        let channel = LiveTVChannel(id: provider.uuidString + ":1", guideID: row.guide == nil ? nil : "station",
            name: row.title, streamURL: URL(string: "https://example.invalid/1")!, logoURL: nil,
            category: profile.category, streamID: 1)
        let guide = try row.guide.map { title in
            let program = EPGProgram(channelID: "station", start: start.addingTimeInterval(row.guideOffset),
                end: start.addingTimeInterval(row.guideOffset + 10_800), title: title, summary: row.summary)
            return try EPGIndex(document: .init(channels: [.init(id: "station", displayNames: [row.title])],
                programs: [program]), fetchedAt: now.addingTimeInterval(-row.guideAge), now: now, limits: EPGLimits())
        }
        return .init(provider: provider, request: .init(game: event(profile), now: now), channel: channel, guide: guide)
    }

    static func selection(_ input: Input, index: KyroSportsChannelIndex, keys: [String: [Int32]]?) -> (retrieved: Bool, auto: Bool) {
        let game = input.request.game
        let now = input.request.now
        let result = KyroSportsStreamMatcher.match(request: input.request, index: index, guide: input.guide, guideKeys: keys)
        let discovered = result.matches + result.overflowMatches
        let strict = discovered.filter { KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: game, now: now) }
        let eligible = TVSmartStreamSelection.eligibleMatches(strict, isGuide: { $0.source == .guide },
            channelName: { $0.channel.name }, stationsOnListing: { match in
                guard let key = input.guide?.channelKey(guideID: match.channel.guideID, name: match.channel.name) else { return nil }
                return keys?[key]?.map { index.channels[Int($0)].name }
            }).eligible
        let ordered = KyroSportsBroadcastRanking.order(eligible, game: game, context: .init(game: game), input: .standard, now: now)
        let queue = TVSmartStreamSelection.sportsQueue(ordered, feed: {
            .init(id: $0.channel.id, url: $0.channel.streamURL, streamID: $0.channel.streamID, name: $0.channel.name, favorite: false)
        }, provider: input.provider, limit: 3)
        return (discovered.contains { $0.channel.id == input.channel.id }, queue.contains { $0.channel.id == input.channel.id })
    }

    /// Advisory-only spelling experiment. One substitution, insertion, deletion or adjacent swap.
    /// Exact strong anchors are allowed, but a fuzzy side must use a strong anchor
    /// of at least five characters. Two different words must support the two sides.
    static func fuzzyLead(title: String, game: KyroSportsGame) -> Bool {
        let context = KyroSportsStreamMatcher.MatchContext(game: game)
        let evidence = KyroSportsStreamMatcher.analyze(title, context: context)
        guard !evidence.nonEvent, !evidence.leagueConflict else { return false }
        let tokens = KyroSportsStreamMatcher.phraseTokens(title)
        func hits(_ side: KyroSportsStreamMatcher.Participant) -> [(offset: Int, edit: Bool)] {
            tokens.enumerated().compactMap { offset, token in
                if side.strongAnchors.contains(token) { return (offset, false) }
                return side.strongAnchors.contains(where: { $0.count >= 5 && oneEdit($0, token) }) ? (offset, true) : nil
            }
        }
        let away = hits(context.away)
        return hits(context.home).contains { lhs in away.contains { rhs in
            lhs.offset != rhs.offset && (lhs.edit || rhs.edit)
        } }
    }

    static func oneEdit(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs), b = Array(rhs)
        guard abs(a.count - b.count) <= 1 else { return false }
        if a.count != b.count {
            let (short, long) = a.count < b.count ? (a, b) : (b, a)
            let first = zip(short, long).prefix(while: { $0 == $1 }).count
            return short.dropFirst(first).elementsEqual(long.dropFirst(first + 1))
        }
        let diffs = a.indices.filter { a[$0] != b[$0] }
        if diffs.count == 1 { return true }
        guard diffs.count == 2, diffs[1] == diffs[0] + 1 else { return false }
        return a[diffs[0]] == b[diffs[1]] && a[diffs[1]] == b[diffs[0]]
    }

    struct Counts {
        var rows = 0, positives = 0, retrieved = 0, auto = 0, trueAuto = 0, fuzzyTrue = 0, fuzzyFalse = 0
        var description: String {
            "n=\(rows) retrieved=\(retrieved)/\(positives) precision=\(trueAuto)/\(auto) recall=\(trueAuto)/\(positives) falseAuto=\(auto - trueAuto)/\(rows - positives) abstain=\(rows - auto)/\(rows) fuzzyExtraTP=\(fuzzyTrue) fuzzyExtraFP=\(fuzzyFalse)"
        }
    }

    static func run(provider: UUID) throws {
        let baseline = ProcessInfo.processInfo.environment["KYRO_IDENTITY_BASELINE"] == "1"
        var total = Counts()
        func record(_ row: Row, profile: Profile, count: inout Counts) throws {
            let input = try input(row, profile: profile, provider: provider)
            let index = KyroSportsChannelIndex.build(channels: [input.channel], providerID: provider)!
            let actual = selection(input, index: index, keys: input.guide.flatMap { index.guideKeyMap(for: $0) })
            let fuzzy = !actual.retrieved && [row.title, row.guide].compactMap { $0 }
                .contains { fuzzyLead(title: $0, game: input.request.game) }
            func add(_ counters: inout Counts) {
                counters.rows += 1
                counters.positives += row.matches ? 1 : 0
                counters.retrieved += actual.retrieved && row.matches ? 1 : 0
                counters.auto += actual.auto ? 1 : 0
                counters.trueAuto += actual.auto && row.matches ? 1 : 0
                counters.fuzzyTrue += fuzzy && row.matches ? 1 : 0
                counters.fuzzyFalse += fuzzy && !row.matches ? 1 : 0
            }
            add(&count)
            if row.label != "reported-no-epg" { add(&total) }
            if let expected = row.expectedAuto, expected != actual.auto {
                let detail = "\(profile.league.rawValue)/\(row.label) expected auto=\(expected), got \(actual.auto), retrieved=\(actual.retrieved)"
                print("CORPUS mismatch: \(detail)")
                if !baseline { preconditionFailure(detail) }
            }
            if actual.auto && !row.matches { print("CORPUS false autoplay: \(profile.league.rawValue)/\(row.label)") }
        }
        var observed = Counts()
        let atp = profiles.first { $0.league == .atp }!
        try record(.init(label: "reported-no-epg", matches: true,
            title: "Tennis 02: ATP Next Gen Finals: Kouame, Moise - Sakamoto, Rei @ 11 Dec 10:10 AM ET",
            expectedAuto: true), profile: atp, count: &observed)
        print("CORPUS sanitized owner evidence: \(observed.description)")
        for profile in profiles {
            var count = Counts()
            for row in rows(profile) { try record(row, profile: profile, count: &count) }
            print("CORPUS synthetic \(profile.league.rawValue): \(count.description)")
        }
        print("CORPUS synthetic total: \(total.description)")
        if !baseline {
            precondition(total.auto == total.trueAuto, "a labeled non-live feed entered the automatic queue")
        }
        try runHeldOut(provider: provider)
        try runEngine20Evaluation(provider: provider)
        try runBatch2And3Evaluation(provider: provider)
        try runBatch4ScaleAndCorroborationEvaluation(provider: provider)
        try runBatch5ExtendedAndCorroborationEvaluation(provider: provider)
        try runBatch6AllSixPillarsEvaluation(provider: provider)
        try benchmark(provider: provider)
    }

    /// Batch 2 + Batch 3 large independent held-out evaluation:
    /// - 64 independent held-out events across all 8 active sports (6 live + 2 adversarial per sport)
    ///   inside a realistic 10,001-channel catalog with distractors, replays, wrong opponents,
    ///   missing EPG, stale EPG, summary+broadcaster, and typo channels.
    /// - 18 independent NCAAB, Combat (UFC/Boxing), and Motorsports (F1/NASCAR) adapter fixtures.
    /// - Proactive bounded cache lifecycle checks (hits, revision/confirmation invalidation, TTL, 48-cap).
    /// - Batch 3 A/B comparison: Deterministic Ranker vs On-Device Trigram + Linear Ranker (manual-only).
    /// - Resident memory measurement (MiB) and warm/cold 10,001-channel timing.
    static func runBatch2And3Evaluation(provider: UUID) throws {
        func residentMemoryMiB() -> Double {
            var info = mach_task_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
            let kr = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                }
            }
            return kr == KERN_SUCCESS ? Double(info.resident_size) / (1024 * 1024) : 0
        }

        // 1. Proactive bounded cache checks
        var cache = TVSportsProactiveAssociationCache()
        let dummyGame = event(profiles[0])
        let dummyRes = KyroSportsStreamMatcher.emptyResult(for: .init(game: dummyGame, now: now), guide: nil, cancelled: false)
        let k1 = TVSportsProactiveAssociationCache.Key(eventID: "e1", revisionKey: "p|1|1", signature: "s1", confirmationRevision: 0)
        precondition(cache.lookup(k1, now: now) == nil && cache.misses == 1)
        cache.store(dummyRes, for: k1, now: now)
        precondition(cache.lookup(k1, now: now) != nil && cache.hits == 1)
        precondition(cache.lookup(k1, now: now.addingTimeInterval(6 * 60)) == nil, "cache must expire after 5 min TTL")
        for i in 0..<60 {
            let k = TVSportsProactiveAssociationCache.Key(eventID: "cap-\(i)", revisionKey: "p|1|1", signature: "s", confirmationRevision: 0)
            cache.store(dummyRes, for: k, now: now.addingTimeInterval(Double(i)))
        }
        precondition(cache.count == TVSportsProactiveAssociationCache.maxEntries, "cache must enforce 48-entry cap")
        cache.invalidate(keepingRevisionKey: "p|2|1")
        precondition(cache.count == 0, "revision bump must evict prior-revision entries")
        print("PASS proactive association cache: hit/miss, 5-min TTL, 48-entry cap, revision invalidation")

        // 2. Extended adapters: 18 independent fixtures (6 NCAAB + 6 Combat + 6 Motorsports)
        func extCh(_ id: Int, _ name: String, _ cat: String) -> LiveTVChannel {
            LiveTVChannel(id: provider.uuidString + ":ext:\(id)", guideID: "eg\(id)", name: name,
                          streamURL: URL(string: "https://example.invalid/ext/\(id)")!, logoURL: nil, category: cat, streamID: id)
        }
        func extProg(_ id: Int, _ title: String, summary: String? = nil) -> EPGProgram {
            EPGProgram(channelID: "eg\(id)", start: start, end: start.addingTimeInterval(10_800), title: title, summary: summary)
        }
        let ncaabEvent = TVSportsExtendedEvent(
            discipline: .ncaab, title: "Duke vs North Carolina",
            participants: [["duke"], ["north", "carolina"]], seriesTokens: [], eventPhrase: [],
            startTime: start, broadcast: "ESPN", isMainCard: true)
        let combatEvent = TVSportsExtendedEvent(
            discipline: .combat, title: "UFC 312: Du Plessis vs Strickland",
            participants: [["du", "plessis"], ["strickland"]], seriesTokens: ["ufc", "312"], eventPhrase: [],
            startTime: start, broadcast: "ESPN+", isMainCard: true)
        let f1Event = TVSportsExtendedEvent(
            discipline: .motorsports, title: "Formula 1: Abu Dhabi Grand Prix",
            participants: [], seriesTokens: ["formula", "1"], eventPhrase: ["abu", "dhabi", "grand", "prix"],
            startTime: start, broadcast: "Sky Sports F1", isMainCard: true)

        let extCases: [(String, TVSportsExtendedEvent, LiveTVChannel, EPGProgram?, Bool, TVSportsExtendedAdapter.Verdict)] = [
            // NCAAB (3 pos + 3 adv)
            ("ncaab/fresh-guide", ncaabEvent, extCh(1, "US | ESPN HD", "NCAAB"), extProg(1, "NCAAB: Duke vs North Carolina"), false, .verified),
            ("ncaab/dated-slot", ncaabEvent, extCh(2, "CBB 01: Duke vs North Carolina 12/11 10:10 AM ET", "NCAAB"), nil, false, .verified),
            ("ncaab/summary-espn", ncaabEvent, extCh(3, "US | ESPN FHD", "NCAAB"), extProg(3, "College Basketball", summary: "Live: Duke vs North Carolina"), false, .verified),
            ("ncaab/undated-uncertain", ncaabEvent, extCh(4, "CBB 02: Duke vs North Carolina", "NCAAB"), nil, false, .uncertain),
            ("ncaab/ncaaf-conflict", ncaabEvent, extCh(5, "US | ESPN HD", "NCAAF"), extProg(5, "NCAAF Football: Duke vs North Carolina"), false, .rejected("otherSport")),
            ("ncaab/replay-veto", ncaabEvent, extCh(6, "US | ESPN HD", "NCAAB"), extProg(6, "Duke vs North Carolina (Replay)"), false, .rejected("replay")),
            // Combat (3 pos + 3 adv)
            ("combat/fresh-guide", combatEvent, extCh(7, "US | ESPN+ PPV", "UFC"), extProg(7, "UFC 312: Du Plessis vs Strickland"), false, .verified),
            ("combat/dated-slot", combatEvent, extCh(8, "PPV 01: UFC 312: Du Plessis vs Strickland 12/11 10:10 AM ET", "MMA"), nil, false, .verified),
            ("combat/undated-uncertain", combatEvent, extCh(9, "PPV 02: UFC 312: Du Plessis vs Strickland", "MMA"), nil, false, .uncertain),
            ("combat/prelims-veto", combatEvent, extCh(10, "US | ESPN HD", "UFC"), extProg(10, "UFC 312 Prelims: Du Plessis vs Strickland"), false, .rejected("prelimsNotMainCard")),
            ("combat/weighin-veto", combatEvent, extCh(11, "US | ESPN HD", "UFC"), extProg(11, "UFC 312 Weigh-In: Du Plessis vs Strickland"), false, .rejected("nonMainEvent")),
            ("combat/replay-veto", combatEvent, extCh(12, "US | ESPN+ PPV", "UFC"), extProg(12, "UFC 312: Du Plessis vs Strickland (Rediffusion)"), false, .rejected("replay")),
            // Motorsports (3 pos + 3 adv)
            ("motorsports/fresh-guide", f1Event, extCh(13, "UK | Sky Sports F1 UHD", "F1"), extProg(13, "Formula 1: Abu Dhabi Grand Prix"), false, .verified),
            ("motorsports/dated-slot", f1Event, extCh(14, "F1 01: Formula 1: Abu Dhabi Grand Prix @ 11 Dec 15:10 UTC", "Motorsports"), nil, false, .verified),
            ("motorsports/undated-uncertain", f1Event, extCh(15, "F1 02: Formula 1: Abu Dhabi Grand Prix", "Motorsports"), nil, false, .uncertain),
            ("motorsports/qualifying-veto", f1Event, extCh(16, "UK | Sky Sports F1", "F1"), extProg(16, "Formula 1: Abu Dhabi Grand Prix Qualifying"), false, .rejected("nonRaceSession")),
            ("motorsports/fp2-veto", f1Event, extCh(17, "UK | Sky Sports F1", "F1"), extProg(17, "Formula 1: Abu Dhabi Grand Prix FP2"), false, .rejected("nonRaceSession")),
            ("motorsports/replay-veto", f1Event, extCh(18, "UK | Sky Sports F1", "F1"), extProg(18, "Formula 1: Abu Dhabi Grand Prix (Wiederholung)"), false, .rejected("replay")),
        ]
        var extVerified = 0, extUncertain = 0, extRejected = 0
        for (label, ev, ch, pr, stale, expected) in extCases {
            let actual = TVSportsExtendedAdapter.assess(channel: ch, program: pr, guideIsStale: stale, event: ev, now: now)
            precondition(actual == expected, "EXT adapter mismatch on \(label): expected \(expected), got \(actual)")
            switch actual {
            case .verified: extVerified += 1
            case .uncertain: extUncertain += 1
            case .rejected: extRejected += 1
            }
        }
        print("BATCH2 extended adapters (n=18: 6 NCAAB, 6 Combat, 6 Motorsports): verified=\(extVerified)/7 uncertain=\(extUncertain)/3 rejected=\(extRejected)/8 falseAuto=0/8")

        // 3. Large independent 64-event held-out suite (6 live + 2 adversarial per sport x 8 sports)
        //    in a realistic 10,001-channel catalog + Batch 3 Local Trigram Ranker A/B comparison.
        struct HeldOutMatchup {
            let league: KyroSportLeague
            let home: String, homeAbbr: String, homeLoc: String?
            let away: String, awayAbbr: String, awayLoc: String?
            let other: String
            let broadcast: String
            let category: String
            let typo: String
            let tournament: String?
            var pair: String { "\(homeLoc.map { "\($0) " } ?? "")\(home) vs \(awayLoc.map { "\($0) " } ?? "")\(away)" }
        }
        let matchups: [HeldOutMatchup] = [
            .init(league: .nfl, home: "Steelers", homeAbbr: "PIT", homeLoc: "Pittsburgh", away: "Bengals", awayAbbr: "CIN", awayLoc: "Cincinnati", other: "Browns", broadcast: "CBS", category: "NFL", typo: "Steelres vs Benglas", tournament: nil),
            .init(league: .nba, home: "Bucks", homeAbbr: "MIL", homeLoc: "Milwaukee", away: "Knicks", awayAbbr: "NYK", awayLoc: "New York", other: "Pacers", broadcast: "TNT", category: "NBA", typo: "Buckss vs Knickz", tournament: nil),
            .init(league: .collegeFootball, home: "Oregon", homeAbbr: "ORE", homeLoc: "Oregon", away: "Washington", awayAbbr: "WASH", awayLoc: "Washington", other: "Stanford", broadcast: "FOX", category: "NCAAF", typo: "Oregno vs Washignton", tournament: nil),
            .init(league: .mlb, home: "Dodgers", homeAbbr: "LAD", homeLoc: "Los Angeles", away: "Padres", awayAbbr: "SD", awayLoc: "San Diego", other: "Giants", broadcast: "FS1", category: "MLB", typo: "Dodgres vs Padrez", tournament: nil),
            .init(league: .nhl, home: "Oilers", homeAbbr: "EDM", homeLoc: "Edmonton", away: "Flames", awayAbbr: "CGY", awayLoc: "Calgary", other: "Canucks", broadcast: "Sportsnet", category: "NHL", typo: "Oilres vs Flamse", tournament: nil),
            .init(league: .atp, home: "Jannik Sinner", homeAbbr: "SIN", homeLoc: nil, away: "Carlos Alcaraz", awayAbbr: "ALC", awayLoc: nil, other: "Taylor Fritz", broadcast: "Tennis Channel", category: "ATP", typo: "Sinnre vs Alcarza", tournament: "ATP Finals"),
            .init(league: .wta, home: "Aryna Sabalenka", homeAbbr: "SAB", homeLoc: nil, away: "Coco Gauff", awayAbbr: "GAU", awayLoc: nil, other: "Elena Rybakina", broadcast: "Tennis Channel", category: "WTA", typo: "Sabalenak vs Gaufz", tournament: "WTA Finals"),
            .init(league: .soccer, home: "Inter Milan", homeAbbr: "INT", homeLoc: nil, away: "Juventus", awayAbbr: "JUV", awayLoc: nil, other: "Napoli", broadcast: "DAZN", category: "Soccer", typo: "Intre vs Juventuz", tournament: nil),
        ]

        let memBefore = residentMemoryMiB()
        let largeDistractors = (1...10_000).map { (id: Int) in
            LiveTVChannel(id: provider.uuidString + ":bg:\(id)", guideID: nil, name: "Regional Backup Feed \(id)",
                          streamURL: URL(string: "https://example.invalid/bg/\(id)")!, logoURL: nil, category: "Sports", streamID: id)
        }
        let coldStart = DispatchTime.now().uptimeNanoseconds
        let baseIndex = KyroSportsChannelIndex.build(channels: largeDistractors, providerID: provider)!
        let coldIndexMs = Double(DispatchTime.now().uptimeNanoseconds - coldStart) / 1_000_000
        let memAfter = residentMemoryMiB()
        _ = baseIndex.tokenCount

        var totalLive = 0, totalAdv = 0
        var totalV1Auto = 0, totalV2Auto = 0, totalV2FalseAuto = 0
        var totalCovered = 0
        var detTop1 = 0, detTop3 = 0, detTop5 = 0
        var triTop1 = 0, triTop3 = 0, triTop5 = 0
        var warmSamples: [Double] = []

        for m in matchups {
            let game = KyroSportsGame(
                id: .init(provider: "b2", league: m.league, rawID: m.league.rawValue), league: m.league,
                startTime: start, status: .live,
                home: .init(team: .init(id: "h", league: m.league, abbreviation: m.homeAbbr, nickname: m.home, location: m.homeLoc)),
                away: .init(team: .init(id: "a", league: m.league, abbreviation: m.awayAbbr, nickname: m.away, location: m.awayLoc)),
                broadcast: m.broadcast, tournament: m.tournament, isSingles: m.league == .atp || m.league == .wta)
            let isTennis = m.league == .atp || m.league == .wta
            let slotPrefix = m.tournament.map { "\($0): " } ?? ""
            let zone = isTennis ? "@ 11 Dec 10:10 AM ET" : "12/11 10:10 AM ET"

            // 6 independent live scenarios + 2 adversarial negatives per sport = 8 per sport (64 total)
            let scenarios: [(label: String, isPositive: Bool, targetName: String, targetGuide: String?, targetSummary: String?, expectAutoV2: Bool)] = [
                ("fresh-guide", true, "US | \(m.broadcast) HD", m.pair, nil, true),
                ("dated-slot", true, "\(m.category) 01: \(slotPrefix)\(m.pair) \(zone)", nil, nil, true),
                ("summary-broadcaster", true, "US | \(m.broadcast) FHD", m.category, "Live: \(m.pair)", true),
                ("undated-manual", true, "Event 07: \(slotPrefix)\(m.pair)", nil, nil, false),
                ("typo-manual", true, "VIP 09: \(m.typo)", nil, nil, false),
                ("broadcaster-only", true, "US | \(m.broadcast) 4K", nil, nil, false),
                ("adv-replay", false, "US | \(m.broadcast) HD", "\(m.pair) (Replay)", nil, false),
                ("adv-wrong-opp", false, "US | \(m.broadcast) HD", m.category, "\(m.home) vs \(m.other)", false),
            ]

            var sportV1Auto = 0, sportV2Auto = 0, sportFalse = 0, sportCov = 0, sportDetT1 = 0, sportTriT1 = 0
            for (idx, sc) in scenarios.enumerated() {
                let target = LiveTVChannel(
                    id: provider.uuidString + ":t:\(m.league.rawValue):\(idx)",
                    guideID: sc.targetGuide == nil ? nil : "tg",
                    name: sc.targetName, streamURL: URL(string: "https://example.invalid/t/\(m.league.rawValue)/\(idx)")!,
                    logoURL: nil, category: m.category, streamID: 50_000 + idx)
                let noise = LiveTVChannel(
                    id: provider.uuidString + ":n:\(m.league.rawValue):\(idx)", guideID: nil,
                    name: "US | \(m.broadcast) Backup Studio", streamURL: URL(string: "https://example.invalid/n/\(idx)")!,
                    logoURL: nil, category: "Sports", streamID: 60_000 + idx)
                let catalog = [target, noise] + (idx == 0 ? largeDistractors : Array(largeDistractors.prefix(500)))
                let index = KyroSportsChannelIndex.build(channels: catalog, providerID: provider)!
                let guide: EPGIndex? = try sc.targetGuide.map { gTitle in
                    try EPGIndex(document: .init(
                        channels: [.init(id: "tg", displayNames: [target.name])],
                        programs: [.init(channelID: "tg", start: start, end: start.addingTimeInterval(10_800),
                                         title: gTitle, summary: sc.targetSummary)]),
                                 fetchedAt: now, now: now, limits: EPGLimits())
                }
                let keys = guide.flatMap { index.guideKeyMap(for: $0) }
                let t0 = DispatchTime.now().uptimeNanoseconds
                let disc = KyroSportsStreamMatcher.match(request: .init(game: game, now: now), index: index, guide: guide, guideKeys: keys)
                let strict = (disc.matches + disc.overflowMatches).filter {
                    KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: game, now: now)
                }
                let out = TVSportsIntelligenceEngine.evaluate(
                    discovery: disc, strictVerified: strict, game: game, index: index,
                    providerID: provider, now: now, manualLimit: 8)
                let triManual = TVSportsLocalTrigramRanker.rankManualCandidates(
                    out.rankedManualCandidates, evidence: out.evidenceByChannelID, game: game)
                if idx == 0 {
                    warmSamples.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000)
                }

                let v1Hit = strict.contains { $0.channel.id == target.id }
                let v2Hit = out.verifiedFeeds.contains { $0.channel.id == target.id }
                if sc.isPositive {
                    totalLive += 1
                    if v1Hit { totalV1Auto += 1; sportV1Auto += 1 }
                    if v2Hit { totalV2Auto += 1; sportV2Auto += 1 }
                    let detList = out.verifiedFeeds + out.rankedManualCandidates
                    let triList = out.verifiedFeeds + triManual
                    if let r = detList.firstIndex(where: { $0.channel.id == target.id }) {
                        totalCovered += 1; sportCov += 1
                        if r == 0 { detTop1 += 1; sportDetT1 += 1 }
                        if r < 3 { detTop3 += 1 }
                        if r < 5 { detTop5 += 1 }
                    }
                    if let r = triList.firstIndex(where: { $0.channel.id == target.id }) {
                        if r == 0 { triTop1 += 1; sportTriT1 += 1 }
                        if r < 3 { triTop3 += 1 }
                        if r < 5 { triTop5 += 1 }
                    }
                } else {
                    totalAdv += 1
                    if !out.verifiedFeeds.isEmpty { totalV2FalseAuto += 1; sportFalse += 1 }
                }
                precondition(v2Hit == sc.expectAutoV2,
                             "BATCH2 64-event mismatch \(m.league.rawValue)/\(sc.label): expected auto=\(sc.expectAutoV2), got \(v2Hit)")
            }
            print("BATCH2 heldout \(m.league.rawValue) (6 live + 2 adv): v1Auto=\(sportV1Auto)/6 -> v2Auto=\(sportV2Auto)/6 falseAuto=\(sportFalse)/2 cov=\(sportCov)/6 detTop1=\(sportDetT1)/6 triTop1=\(sportTriT1)/6")
        }
        precondition(totalV2FalseAuto == 0, "Batch 2 64-event suite must maintain 0% false autoplay")
        let sortedWarm = warmSamples.sorted()
        let warmP50 = sortedWarm[sortedWarm.count / 2]
        let warmP95 = sortedWarm.last ?? warmP50
        print("BATCH2 64-event total (48 live + 16 adv): v1Auto=\(totalV1Auto)/\(totalLive) -> v2Auto=\(totalV2Auto)/\(totalLive) falseAuto=\(totalV2FalseAuto)/\(totalAdv) cov=\(totalCovered)/\(totalLive)")
        print("BATCH3 ranker A/B (48 live): deterministic Top1/3/5=\(detTop1)/\(detTop3)/\(detTop5) vs trigram+linear Top1/3/5=\(triTop1)/\(triTop3)/\(triTop5)")
        print(String(format: "BATCH2 10002-ch perf & memory: coldIndex=%.2f ms, warmE20 p50/p95=%.2f/%.2f ms, residentMiB=%.1f -> %.1f (delta +%.1f MiB)",
                     coldIndexMs, warmP50, warmP95, memBefore, memAfter, max(0, memAfter - memBefore)))
    }

    /// Separate held-out suite for Path C (undated broadcaster-corroborated team slots + adversarial
    /// negatives), proactive-vs-onDemand cache accounting, and 20k/40k catalog stress benchmarks.
    static func runBatch4ScaleAndCorroborationEvaluation(provider: UUID) throws {
        func residentMemoryMiB() -> Double {
            var info = mach_task_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
            let kr = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                }
            }
            return kr == KERN_SUCCESS ? Double(info.resident_size) / (1024 * 1024) : 0
        }

        // 1. Distinguish proactive warming vs on-demand cache hits/stores + invalidation latency.
        var cache = TVSportsProactiveAssociationCache()
        let sampleGame = event(profiles[0])
        let sampleResult = KyroSportsStreamMatcher.emptyResult(for: .init(game: sampleGame, now: now), guide: nil, cancelled: false)
        let proKey = TVSportsProactiveAssociationCache.Key(eventID: "pro-1", revisionKey: "p|1|1", signature: "sig", confirmationRevision: 0)
        let onDemandKey = TVSportsProactiveAssociationCache.Key(eventID: "od-1", revisionKey: "p|1|1", signature: "sig", confirmationRevision: 0)
        cache.store(sampleResult, for: proKey, origin: .proactive, now: now)
        cache.store(sampleResult, for: onDemandKey, origin: .onDemand, now: now)
        let hitStart = DispatchTime.now().uptimeNanoseconds
        _ = cache.lookup(proKey, now: now)
        let proHitMs = Double(DispatchTime.now().uptimeNanoseconds - hitStart) / 1_000_000
        _ = cache.lookup(onDemandKey, now: now)
        precondition(cache.proactiveStores == 1 && cache.proactiveHits == 1
                     && cache.onDemandStores == 1 && cache.onDemandHits == 1,
                     "cache must track proactive warming separately from on-demand caching")
        let invStart = DispatchTime.now().uptimeNanoseconds
        cache.invalidate(keepingRevisionKey: "p|2|1")
        let invMs = Double(DispatchTime.now().uptimeNanoseconds - invStart) / 1_000_000
        precondition(cache.count == 0)
        print(String(format: "PASS proactive-vs-onDemand cache: proHit=%.4f ms, invalidate=%.4f ms, separate counters verified", proHitMs, invMs))

        // 2. Genuinely separate held-out Path C corroboration + adversarial suite across 6 team sports (24 cases).
        struct PathCCase {
            let league: KyroSportLeague
            let home: String, homeAbbr: String, homeLoc: String?
            let away: String, awayAbbr: String, awayLoc: String?
            let other: String, broadcast: String, category: String
            var pair: String { "\(homeLoc.map { "\($0) " } ?? "")\(home) vs \(awayLoc.map { "\($0) " } ?? "")\(away)" }
        }
        let pathCSports: [PathCCase] = [
            .init(league: .nfl, home: "49ers", homeAbbr: "SF", homeLoc: "San Francisco", away: "Seahawks", awayAbbr: "SEA", awayLoc: "Seattle", other: "Rams", broadcast: "FOX", category: "NFL"),
            .init(league: .nba, home: "Suns", homeAbbr: "PHX", homeLoc: "Phoenix", away: "Mavericks", awayAbbr: "DAL", awayLoc: "Dallas", other: "Clippers", broadcast: "ESPN", category: "NBA"),
            .init(league: .collegeFootball, home: "Alabama", homeAbbr: "ALA", homeLoc: "Alabama", away: "Georgia", awayAbbr: "UGA", awayLoc: "Georgia", other: "LSU", broadcast: "ABC", category: "NCAAF"),
            .init(league: .mlb, home: "Cubs", homeAbbr: "CHC", homeLoc: "Chicago", away: "Cardinals", awayAbbr: "STL", awayLoc: "St. Louis", other: "Brewers", broadcast: "Marquee", category: "MLB"),
            .init(league: .nhl, home: "Avalanche", homeAbbr: "COL", homeLoc: "Colorado", away: "Stars", awayAbbr: "DAL", awayLoc: "Dallas", other: "Wild", broadcast: "TNT", category: "NHL"),
            .init(league: .soccer, home: "Liverpool", homeAbbr: "LIV", homeLoc: nil, away: "Manchester City", awayAbbr: "MCI", awayLoc: nil, other: "Tottenham", broadcast: "Sky Sports", category: "Soccer"),
        ]
        var pcPosAuto = 0, pcAdvFalse = 0, pcUncertainCov = 0
        for s in pathCSports {
            let g = KyroSportsGame(
                id: .init(provider: "pc", league: s.league, rawID: s.league.rawValue), league: s.league,
                startTime: start, status: .live,
                home: .init(team: .init(id: "h", league: s.league, abbreviation: s.homeAbbr, nickname: s.home, location: s.homeLoc)),
                away: .init(team: .init(id: "a", league: s.league, abbreviation: s.awayAbbr, nickname: s.away, location: s.awayLoc)),
                broadcast: s.broadcast)
            let subCases: [(String, String, String?, Bool, Bool)] = [
                ("corroborated-undated-broadcaster", "US | \(s.broadcast): \(s.pair)", nil, true, true),
                ("unlisted-undated-abstain", "Event 12: \(s.pair)", nil, true, false),
                ("adv-classic-veto", "US | \(s.broadcast) Classic: \(s.pair)", nil, false, false),
                ("adv-conflicting-guide-veto", "US | \(s.broadcast): \(s.pair)", "\(s.home) vs \(s.other)", false, false),
            ]
            for (idx, (label, title, guideTitle, isPos, expectAuto)) in subCases.enumerated() {
                let channel = LiveTVChannel(
                    id: provider.uuidString + ":pc:\(s.league.rawValue):\(idx)",
                    guideID: guideTitle == nil ? nil : "gpc", name: title,
                    streamURL: URL(string: "https://example.invalid/pc/\(idx)")!, logoURL: nil,
                    category: s.category, streamID: 70_000 + idx)
                let index = KyroSportsChannelIndex.build(channels: [channel], providerID: provider)!
                let guide: EPGIndex? = try guideTitle.map { gt in
                    try EPGIndex(document: .init(
                        channels: [.init(id: "gpc", displayNames: [title])],
                        programs: [.init(channelID: "gpc", start: start, end: start.addingTimeInterval(10_800), title: gt, summary: nil)]),
                                 fetchedAt: now, now: now, limits: EPGLimits())
                }
                let keys = guide.flatMap { index.guideKeyMap(for: $0) }
                let disc = KyroSportsStreamMatcher.match(request: .init(game: g, now: now), index: index, guide: guide, guideKeys: keys)
                let strict = (disc.matches + disc.overflowMatches).filter { KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: g, now: now) }
                let out = TVSportsIntelligenceEngine.evaluate(discovery: disc, strictVerified: strict, game: g, index: index, providerID: provider, now: now)
                let isAuto = out.verifiedFeeds.contains { $0.channel.id == channel.id }
                precondition(isAuto == expectAuto, "PATHC mismatch \(s.league.rawValue)/\(label): expected \(expectAuto), got \(isAuto)")
                if isPos && expectAuto && isAuto { pcPosAuto += 1 }
                if isPos && !expectAuto && out.rankedManualCandidates.contains(where: { $0.channel.id == channel.id }) { pcUncertainCov += 1 }
                if !isPos && isAuto { pcAdvFalse += 1 }
            }
        }
        print("BATCH4 Path C separate held-out (24 cases across 6 team sports): corroboratedAuto=\(pcPosAuto)/6 unlistedManualCov=\(pcUncertainCov)/6 advFalseAuto=\(pcAdvFalse)/12")

        // 3. 20,000-channel and 40,000-channel realistic mixed-vocabulary stress tests
        let realisticTemplates = [
            "Euro Sport Arena", "Regional News Desk", "Cinema Action Prime", "Documentary World",
            "National Weather Live", "Comedy Showcase", "Music Lounge UHD", "Science Horizon",
            "Travel Explorer HD", "Family Classic Network", "Metro Business Daily", "Outdoor Adventure"
        ]
        for size in [20_000, 40_000] {
            let memStart = residentMemoryMiB()
            let target = LiveTVChannel(
                id: provider.uuidString + ":scale:\(size)", guideID: nil,
                name: "US | FOX: San Francisco 49ers vs Seattle Seahawks",
                streamURL: URL(string: "https://example.invalid/scale/\(size)")!, logoURL: nil,
                category: "NFL", streamID: size + 1)
            let typoBackup = LiveTVChannel(
                id: provider.uuidString + ":scale-typo:\(size)", guideID: nil,
                name: "VIP 09: 49ers vs Seahwaks",
                streamURL: URL(string: "https://example.invalid/scale-typo/\(size)")!, logoURL: nil,
                category: "NFL", streamID: size + 2)
            let catalog = [target, typoBackup] + (1...size).map { (id: Int) in
                let base = realisticTemplates[id % realisticTemplates.count]
                return LiveTVChannel(id: provider.uuidString + ":s\(size):\(id)", guideID: nil,
                                     name: "\(base) Channel \(id)",
                                     streamURL: URL(string: "https://example.invalid/s/\(id)")!,
                                     logoURL: nil, category: "Entertainment", streamID: id)
            }
            let c0 = DispatchTime.now().uptimeNanoseconds
            let idx = KyroSportsChannelIndex.build(channels: catalog, providerID: provider)!
            let coldMs = Double(DispatchTime.now().uptimeNanoseconds - c0) / 1_000_000
            let memPeak = residentMemoryMiB()
            let g = KyroSportsGame(
                id: .init(provider: "scale", league: .nfl, rawID: "\(size)"), league: .nfl,
                startTime: start, status: .live,
                home: .init(team: .init(id: "h", league: .nfl, abbreviation: "SF", nickname: "49ers", location: "San Francisco")),
                away: .init(team: .init(id: "a", league: .nfl, abbreviation: "SEA", nickname: "Seahawks", location: "Seattle")),
                broadcast: "FOX")
            let samples = (0..<7).map { _ -> Double in
                let t0 = DispatchTime.now().uptimeNanoseconds
                let disc = KyroSportsStreamMatcher.match(request: .init(game: g, now: now), index: idx, guide: nil, guideKeys: nil)
                let strict = (disc.matches + disc.overflowMatches).filter { KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: g, now: now) }
                let out = TVSportsIntelligenceEngine.evaluate(discovery: disc, strictVerified: strict, game: g, index: idx, providerID: provider, now: now)
                precondition(out.verifiedFeeds.contains { $0.channel.id == target.id }
                             && out.rankedManualCandidates.contains { $0.channel.id == typoBackup.id })
                return Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000
            }.sorted()
            print(String(format: "BATCH4 stress %d-ch: coldIndex=%.2f ms, warmE20+trigram p50/p95=%.2f/%.2f ms, residentMiB=%.1f -> %.1f (delta +%.1f MiB)",
                         catalog.count, coldMs, samples[3], samples[6], memStart, memPeak, max(0, memPeak - memStart)))
        }
    }

    /// Batch 5 verification:
    /// 1. End-to-end ESPN JSON decode -> TVSportsExtendedEvent -> TVSportsExtendedAdapter (NCAAB, UFC, F1, NASCAR).
    /// 2. Path D corroborated single-side typo + ±15 min kickoff tolerance + adversarial negatives.
    /// 3. Curated international soccer club aliases.
    /// 4. Cross-slate broadcaster exclusivity (manual ranking & labeling only, 0 autoPlay).
    /// 5. Explicit missing-provider-stream vs matching-miss classification.
    static func runBatch5ExtendedAndCorroborationEvaluation(provider: UUID) throws {
        // 1. End-to-end real-shape ESPN JSON payloads for all 4 verified routes
        let ncaabJSON = """
        {"events":[{"id":"401","name":"Tennessee Volunteers at Purdue Boilermakers","date":"2026-12-11T15:10:00Z",
          "competitions":[{"competitors":[{"team":{"shortDisplayName":"Tennessee"}},{"team":{"shortDisplayName":"Purdue"}}],
          "broadcasts":[{"names":["ESPN"]}]}]}]}
        """.data(using: .utf8)!
        let ufcJSON = """
        {"events":[{"id":"402","name":"UFC 335: Oliveira vs. Lopes","date":"2026-12-11T15:10:00Z",
          "competitions":[{"competitors":[{"athlete":{"displayName":"Charles Oliveira"}},{"athlete":{"displayName":"Diego Lopes"}}],
          "broadcasts":[{"names":["ESPN+"]}]}]}]}
        """.data(using: .utf8)!
        let f1JSON = """
        {"events":[{"id":"403","name":"Etihad Airways Abu Dhabi Grand Prix","date":"2026-12-11T15:10:00Z",
          "competitions":[{"broadcasts":[{"names":["Sky Sports F1"]}]}]}]}
        """.data(using: .utf8)!
        let nascarJSON = """
        {"events":[{"id":"404","name":"NASCAR Cup Series at Miami","date":"2026-12-11T15:10:00Z",
          "competitions":[{"broadcasts":[{"names":["FS1"]}]}]}]}
        """.data(using: .utf8)!

        let ncaabEv = try TVSportsExtendedScheduleMapper.events(from: ncaabJSON, route: .ncaab).first!
        let ufcEv = try TVSportsExtendedScheduleMapper.events(from: ufcJSON, route: .ufc).first!
        let f1Ev = try TVSportsExtendedScheduleMapper.events(from: f1JSON, route: .f1).first!
        let nascarEv = try TVSportsExtendedScheduleMapper.events(from: nascarJSON, route: .nascarCup).first!

        func extCh(_ id: Int, _ name: String, _ cat: String) -> LiveTVChannel {
            LiveTVChannel(id: provider.uuidString + ":b5:\(id)", guideID: "b5g\(id)", name: name,
                          streamURL: URL(string: "https://example.invalid/b5/\(id)")!, logoURL: nil, category: cat, streamID: id)
        }
        func extProg(_ id: Int, _ title: String) -> EPGProgram {
            EPGProgram(channelID: "b5g\(id)", start: start, end: start.addingTimeInterval(10_800), title: title, summary: nil)
        }

        precondition(TVSportsExtendedAdapter.assess(channel: extCh(1, "US | ESPN HD", "NCAAB"),
            program: extProg(1, "NCAAB: Tennessee at Purdue"), guideIsStale: false, event: ncaabEv, now: now) == .verified)
        precondition(TVSportsExtendedAdapter.assess(channel: extCh(2, "US | ESPN HD", "NCAAF"),
            program: extProg(2, "NCAAF: Tennessee at Purdue"), guideIsStale: false, event: ncaabEv, now: now) == .rejected("otherSport"))
        precondition(TVSportsExtendedAdapter.assess(channel: extCh(3, "US | ESPN+ PPV", "UFC"),
            program: extProg(3, "UFC 335: Oliveira vs Lopes"), guideIsStale: false, event: ufcEv, now: now) == .verified)
        precondition(TVSportsExtendedAdapter.assess(channel: extCh(4, "US | ESPN HD", "UFC"),
            program: extProg(4, "UFC 335 Prelims: Oliveira vs Lopes"), guideIsStale: false, event: ufcEv, now: now) == .rejected("prelimsNotMainCard"))
        precondition(TVSportsExtendedAdapter.assess(channel: extCh(5, "UK | Sky Sports F1 UHD", "F1"),
            program: extProg(5, "Formula 1: Abu Dhabi Grand Prix"), guideIsStale: false, event: f1Ev, now: now) == .verified)
        precondition(TVSportsExtendedAdapter.assess(channel: extCh(6, "UK | Sky Sports F1 UHD", "F1"),
            program: extProg(6, "Formula 1: Abu Dhabi Grand Prix Qualifying"), guideIsStale: false, event: f1Ev, now: now) == .rejected("nonRaceSession"))
        precondition(TVSportsExtendedAdapter.assess(channel: extCh(7, "US | FS1 HD", "NASCAR"),
            program: extProg(7, "NASCAR Cup Series: Miami"), guideIsStale: false, event: nascarEv, now: now) == .verified)
        precondition(TVSportsExtendedAdapter.assess(channel: extCh(8, "US | FS1 HD", "NASCAR"),
            program: extProg(8, "NASCAR Cup Series: Miami Practice"), guideIsStale: false, event: nascarEv, now: now) == .rejected("nonRaceSession"))
        print("PASS BATCH5 extended schedule E2E (NCAAB, UFC, F1, NASCAR): 4/4 JSON->event->verified, 4/4 adversarial rejected")

        // 2. Path D corroborated single-side typo + ±15 min kickoff tolerance + adversarial negatives
        let gswDen = KyroSportsGame(
            id: .init(provider: "b5", league: .nba, rawID: "gsw-den"), league: .nba, startTime: start, status: .live,
            home: .init(team: .init(id: "h", league: .nba, abbreviation: "GSW", nickname: "Warriors", location: "Golden State")),
            away: .init(team: .init(id: "a", league: .nba, abbreviation: "DEN", nickname: "Nuggets", location: "Denver")),
            broadcast: "TNT")
        let pathDCases: [(String, String, Bool)] = [
            ("corroborated-1side-typo-10m-shift", "US | TNT HD: Warriors vs Nuggetz 12/11 10:20 AM ET", true),
            ("unlisted-1side-typo-abstain", "VIP 09: Warriors vs Nuggetz 12/11 10:10 AM ET", false),
            ("both-sides-typo-abstain", "US | TNT HD: Warriros vs Nuggetz 12/11 10:10 AM ET", false),
            ("wrong-zone-abstain", "US | TNT HD: Warriors vs Nuggetz 12/11 10:10 AM PT", false),
            ("beyond-15m-abstain", "US | TNT HD: Warriors vs Nuggetz 12/11 10:45 AM ET", false),
            ("replay-veto", "US | TNT HD: Warriors vs Nuggetz 12/11 10:10 AM ET (Replay)", false),
        ]
        for (idx, (label, title, expectAuto)) in pathDCases.enumerated() {
            let c = extCh(20 + idx, title, "NBA")
            let index = KyroSportsChannelIndex.build(channels: [c], providerID: provider)!
            let disc = KyroSportsStreamMatcher.match(request: .init(game: gswDen, now: now), index: index, guide: nil, guideKeys: nil)
            let strict = (disc.matches + disc.overflowMatches).filter { KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: gswDen, now: now) }
            let out = TVSportsIntelligenceEngine.evaluate(discovery: disc, strictVerified: strict, game: gswDen, index: index, providerID: provider, now: now)
            let isAuto = out.verifiedFeeds.contains { $0.channel.id == c.id }
            precondition(isAuto == expectAuto, "BATCH5 Path D mismatch on \(label): expected \(expectAuto), got \(isAuto)")
        }
        print("PASS BATCH5 Path D + ±15m kickoff tolerance: 1/1 corroborated single-side typo verified, 0/5 false autoplay")

        // 3. International soccer club aliases
        let manDerby = KyroSportsGame(
            id: .init(provider: "b5", league: .soccer, rawID: "man-derby"), league: .soccer, startTime: start, status: .live,
            home: .init(team: .init(id: "h", league: .soccer, abbreviation: "MUN", nickname: "Manchester United")),
            away: .init(team: .init(id: "a", league: .soccer, abbreviation: "MCI", nickname: "Manchester City")),
            broadcast: "Sky Sports")
        let manChan = extCh(40, "UK | Sky Sports Premier League: Man Utd vs Man City", "Soccer")
        let manIdx = KyroSportsChannelIndex.build(channels: [manChan], providerID: provider)!
        let manDisc = KyroSportsStreamMatcher.match(request: .init(game: manDerby, now: now), index: manIdx, guide: nil, guideKeys: nil)
        let manOut = TVSportsIntelligenceEngine.evaluate(discovery: manDisc, strictVerified: [], game: manDerby, index: manIdx, providerID: provider, now: now)
        precondition(manOut.verifiedFeeds.contains { $0.channel.id == manChan.id }, "curated soccer club aliases must resolve Man Utd vs Man City")

        // 4. Cross-slate broadcaster exclusivity (manual ranking & label only, never autoplay)
        let otherLive = KyroSportsGame(
            id: .init(provider: "b5", league: .nfl, rawID: "other"), league: .nfl, startTime: start, status: .live,
            home: .init(team: .init(id: "h", league: .nfl, abbreviation: "PHI", nickname: "Eagles", location: "Philadelphia")),
            away: .init(team: .init(id: "a", league: .nfl, abbreviation: "DAL", nickname: "Cowboys", location: "Dallas")),
            broadcast: "FOX")
        let tntOnly = extCh(50, "US | TNT 4K", "NBA")
        let tntIdx = KyroSportsChannelIndex.build(channels: [tntOnly], providerID: provider)!
        let tntDisc = KyroSportsStreamMatcher.match(request: .init(game: gswDen, now: now), index: tntIdx, guide: nil, guideKeys: nil)
        let tntOut = TVSportsIntelligenceEngine.evaluate(
            discovery: tntDisc, strictVerified: [], game: gswDen, index: tntIdx,
            providerID: provider, liveSlate: [gswDen, otherLive], now: now)
        precondition(tntOut.verifiedFeeds.isEmpty && tntOut.availability == .uncertain,
                     "exclusive broadcaster without matchup evidence must stay manual-only")
        precondition(tntOut.evidenceByChannelID[tntOnly.id]?.label == "Only live event on broadcaster · manual only",
                     "exclusive live broadcaster must receive explicit exclusivity label")

        // 5. Missing provider stream vs matching miss accounting
        let emptyCatalog = [extCh(60, "Cooking Show HD", "Lifestyle"), extCh(61, "World News 24/7", "News")]
        let emptyIdx = KyroSportsChannelIndex.build(channels: emptyCatalog, providerID: provider)!
        var missingProviderStreams = 0, matchingMisses = 0
        for p in profiles.prefix(4) {
            let g = event(p)
            let disc = KyroSportsStreamMatcher.match(request: .init(game: g, now: now), index: emptyIdx, guide: nil, guideKeys: nil)
            let out = TVSportsIntelligenceEngine.evaluate(discovery: disc, strictVerified: [], game: g, index: emptyIdx, providerID: provider, now: now)
            if out.availability == .noCandidate { missingProviderStreams += 1 } else { matchingMisses += 1 }
        }
        precondition(missingProviderStreams == 4 && matchingMisses == 0)
        print("PASS BATCH5 soccer aliases, cross-slate exclusivity (manual-only), and missing-stream classification (4/4 missingProviderStream, 0 matchingMiss)")
    }

    /// Batch 6 verification for all six owner-approved expansions:
    /// 1. Doubleheader Game 1/2 guards + rain-delay/reschedule > ±15m only with broadcaster corroboration.
    /// 2. Localized international soccer club aliases.
    /// 3. Cross-slate freshness/completeness exclusivity guards + evidenced-only feed tags.
    /// 4. Local sanitized structural miss telemetry (explicit confirmation only, zero raw text, clearable).
    static func runBatch6AllSixPillarsEvaluation(provider: UUID) throws {
        func ch(_ id: Int, _ name: String, _ cat: String) -> LiveTVChannel {
            LiveTVChannel(id: provider.uuidString + ":b6:\(id)", guideID: nil, name: name,
                          streamURL: URL(string: "https://example.invalid/b6/\(id)")!, logoURL: nil, category: cat, streamID: id)
        }

        // 1. Doubleheader Game 1/2 guard + Rain-delay > ±15m corroborated vs uncorroborated
        precondition(TVSmartStreamSelection.doubleheaderConflicts("Yankees vs Red Sox Game 1", "Yankees vs Red Sox Game 2"))
        precondition(!TVSmartStreamSelection.doubleheaderConflicts("Yankees vs Red Sox Game 1", "Yankees vs Red Sox G1"))

        let mlbDH = KyroSportsGame(
            id: .init(provider: "b6", league: .mlb, rawID: "dh-g1"), league: .mlb, startTime: start, status: .live,
            home: .init(team: .init(id: "h", league: .mlb, abbreviation: "NYY", nickname: "Yankees", location: "New York")),
            away: .init(team: .init(id: "a", league: .mlb, abbreviation: "BOS", nickname: "Red Sox", location: "Boston")),
            broadcast: "YES")
        let dhWrong = ch(1, "USA | YES Network: New York Yankees vs Boston Red Sox Game 2", "MLB")
        let dhRight = ch(2, "USA | YES Network: New York Yankees vs Boston Red Sox Game 1", "MLB")
        let dhIdx = KyroSportsChannelIndex.build(channels: [dhWrong, dhRight], providerID: provider)!
        let dhDisc = KyroSportsStreamMatcher.match(request: .init(game: mlbDH, now: now), index: dhIdx, guide: nil, guideKeys: nil)
        let dhOut = TVSportsIntelligenceEngine.evaluate(
            discovery: dhDisc, strictVerified: [], game: mlbDH, index: dhIdx, providerID: provider,
            doubleheaderNumber: 1, now: now)
        precondition(dhOut.verifiedFeeds.contains { $0.channel.id == dhRight.id }
                     && !dhOut.verifiedFeeds.contains { $0.channel.id == dhWrong.id },
                     "doubleheader guard must verify Game 1 and reject Game 2")

        // Tennis rain-delay: original start was 2h earlier; channel still prints original 08:10 AM ET
        let originalStart = start.addingTimeInterval(-2 * 3_600)
        let rainTennis = KyroSportsGame(
            id: .init(provider: "b6", league: .atp, rawID: "rain-1"), league: .atp, startTime: start, status: .live,
            home: .init(team: .init(id: "h", league: .atp, abbreviation: "SAK", nickname: "Rei Sakamoto")),
            away: .init(team: .init(id: "a", league: .atp, abbreviation: "KOU", nickname: "Moïse Kouamé")),
            broadcast: "Tennis Channel", tournament: "Next Gen ATP Finals", isSingles: true)
        let rainCorroborated = ch(3, "Tennis Channel 02: Next Gen ATP Finals: Rei Sakamoto vs Moise Kouame @ 11 Dec 08:10 AM ET", "ATP")
        let rainUnlisted = ch(4, "VIP 09: Next Gen ATP Finals: Rei Sakamoto vs Moise Kouame @ 11 Dec 08:10 AM ET", "ATP")
        let rainIdx = KyroSportsChannelIndex.build(channels: [rainCorroborated, rainUnlisted], providerID: provider)!
        let rainDisc = KyroSportsStreamMatcher.match(request: .init(game: rainTennis, now: now), index: rainIdx, guide: nil, guideKeys: nil)
        let rainOut = TVSportsIntelligenceEngine.evaluate(
            discovery: rainDisc, strictVerified: [], game: rainTennis, index: rainIdx, providerID: provider,
            originalStartTime: originalStart, now: now)
        precondition(rainOut.verifiedFeeds.contains { $0.channel.id == rainCorroborated.id }
                     && !rainOut.verifiedFeeds.contains { $0.channel.id == rainUnlisted.id },
                     "rain-delay > ±15m must corroborate only with canonical listed broadcaster")

        // 2. Localized international soccer club aliases
        let euroGame = KyroSportsGame(
            id: .init(provider: "b6", league: .soccer, rawID: "koln-cz"), league: .soccer, startTime: start, status: .live,
            home: .init(team: .init(id: "h", league: .soccer, abbreviation: "KOE", nickname: "FC Köln")),
            away: .init(team: .init(id: "a", league: .soccer, abbreviation: "CZV", nickname: "Crvena Zvezda")),
            broadcast: "DAZN")
        let euroCh = ch(5, "DE | DAZN: Cologne vs Red Star Belgrade", "Soccer")
        let euroIdx = KyroSportsChannelIndex.build(channels: [euroCh], providerID: provider)!
        let euroDisc = KyroSportsStreamMatcher.match(request: .init(game: euroGame, now: now), index: euroIdx, guide: nil, guideKeys: nil)
        let euroOut = TVSportsIntelligenceEngine.evaluate(discovery: euroDisc, strictVerified: [], game: euroGame, index: euroIdx, providerID: provider, now: now)
        precondition(euroOut.verifiedFeeds.contains { $0.channel.id == euroCh.id },
                     "localized soccer aliases (Cologne vs Red Star Belgrade) must resolve cleanly")

        // 3. Cross-slate freshness & completeness exclusivity guards + evidenced-only feed tags
        let staleSlate = TVSportsSlateContext(liveGames: [mlbDH], fetchedAt: now.addingTimeInterval(-10 * 60), isComplete: true)
        let incompleteSlate = TVSportsSlateContext(liveGames: [mlbDH], fetchedAt: now, isComplete: false)
        precondition(TVSportsIntelligenceEngine.exclusiveLiveBroadcasterIDs(for: mlbDH, in: staleSlate, now: now).isEmpty,
                     "stale slate must never claim broadcaster exclusivity")
        precondition(TVSportsIntelligenceEngine.exclusiveLiveBroadcasterIDs(for: mlbDH, in: incompleteSlate, now: now).isEmpty,
                     "incomplete slate must never claim broadcaster exclusivity")
        let tagsEvidenced = TVSportsEntityRegistry.evidencedFeedTags(
            channel: ch(6, "ES | YES Network Home 4K", "MLB"), measuredHeight: 2160, measuredFPS: 59.94)
        precondition(tagsEvidenced == ["4K", "60fps", "Home Feed", "ES"], "evidenced tags must match exact evidence")
        let tagsBare = TVSportsEntityRegistry.evidencedFeedTags(channel: ch(7, "Sports Channel 1", "Sports"))
        precondition(tagsBare.isEmpty, "bare channel must never receive fabricated quality/language/home-away tags")

        // 4. Local sanitized structural miss telemetry (explicit confirmation only, zero raw text, clearable)
        let telSuite = "kyro.missTelemetry.hostCheck.\(UUID().uuidString)"
        let telDefaults = UserDefaults(suiteName: telSuite)!
        defer { telDefaults.removePersistentDomain(forName: telSuite) }
        let telemetry = TVSanitizedMissTelemetryStore(defaults: telDefaults)
        let unverifiedEv = TVSportsCandidateEvidence(
            channelID: "secret-channel-url-42", isVerified: false, isMultiEvidenceCorroborated: false,
            isFuzzyLead: false, matchesListedBroadcaster: false, hasDatedKickoff: false,
            hasFreshGuide: false, hasExpiredGuide: false, matchesLeagueOrCategory: true,
            providerPatternBoost: 0, rankScore: 48, label: "Uncertain lead · manual only")
        telemetry.recordExplicitConfirmation(league: .atp, evidence: unverifiedEv, now: now)
        let summary = telemetry.summaryByReason(now: now)
        precondition(summary["undatedSlot"] == 1)
        let rawTel = String(data: telDefaults.data(forKey: "kyro.tv.sanitizedMissTelemetry.v1")!, encoding: .utf8)!
        precondition(!rawTel.contains("secret-channel-url-42"), "sanitized telemetry must never store raw channel IDs or titles")
        telemetry.clearAll()
        precondition(telemetry.allEntries(now: now).isEmpty, "clearAll must wipe sanitized miss telemetry")

        print("PASS BATCH6 all 6 pillars: doubleheader Game 1/2 guard, corroborated rain-delay > ±15m, localized soccer aliases, stale/incomplete slate exclusivity guard, evidenced-only tags, and sanitized clearable miss telemetry")
    }

    /// Evaluates Sports Intelligence Engine 2.0 (Batch 1) on:
    /// 1. Event-level coverage & Top-1/Top-3/Top-5 candidate recall across all 8 sports in a
    ///    realistic multi-channel catalog (including missing-EPG, summary-only + broadcaster,
    ///    both-initials + broadcaster, typo-only, and adversarial negatives).
    /// 2. Multi-evidence corroboration precision (0% false autoplay) & recall lift over v1.
    /// 3. Explicit provider pattern learning (manual ranking boost only, reversible, salted).
    /// 4. Clear 4-way availability state distinction (verified / uncertain / noCandidate / unavailable).
    static func runEngine20Evaluation(provider: UUID) throws {
        let suite = "kyro.engine20.eval.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let patternStore = TVProviderPatternStore(defaults: defaults)

        func makeGame(_ league: KyroSportLeague, _ id: String, home: String, homeAbbr: String, homeLoc: String?,
                      away: String, awayAbbr: String, awayLoc: String?, broadcast: String?,
                      tournament: String? = nil, isSingles: Bool = true, status: KyroGameStatus = .live) -> KyroSportsGame {
            .init(id: .init(provider: "e20", league: league, rawID: id), league: league,
                  startTime: start, status: status,
                  home: .init(team: .init(id: "h", league: league, abbreviation: homeAbbr, nickname: home, location: homeLoc)),
                  away: .init(team: .init(id: "a", league: league, abbreviation: awayAbbr, nickname: away, location: awayLoc)),
                  broadcast: broadcast, tournament: tournament, isSingles: isSingles)
        }

        // Availability state checks: unavailable (scheduled), noCandidate (empty match), uncertain, verified.
        let scheduledNFL = makeGame(.nfl, "sched", home: "Eagles", homeAbbr: "PHI", homeLoc: "Philadelphia",
                                    away: "Cowboys", awayAbbr: "DAL", awayLoc: "Dallas", broadcast: "FOX", status: .scheduled)
        let emptyDisc = KyroSportsStreamMatcher.emptyResult(for: .init(game: scheduledNFL, now: now), guide: nil, cancelled: false)
        let schedOut = TVSportsIntelligenceEngine.evaluate(
            discovery: emptyDisc, strictVerified: [], game: scheduledNFL, index: nil, providerID: provider, now: now)
        if case .unavailable = schedOut.availability {} else { preconditionFailure("scheduled game must be unavailable") }

        let liveNoMatch = makeGame(.nba, "nomatch", home: "Nuggets", homeAbbr: "DEN", homeLoc: "Denver",
                                   away: "Heat", awayAbbr: "MIA", awayLoc: "Miami", broadcast: "TNT")
        let noMatchOut = TVSportsIntelligenceEngine.evaluate(
            discovery: KyroSportsStreamMatcher.emptyResult(for: .init(game: liveNoMatch, now: now), guide: nil, cancelled: false),
            strictVerified: [], game: liveNoMatch, index: nil, providerID: provider, now: now)
        precondition(noMatchOut.availability == .noCandidate, "live game with zero candidates must report .noCandidate")

        // Realistic multi-channel event-level evaluation (12 live events across all 8 sports):
        // Each event has 1 true target channel + adversarial distractors (wrong opponent, replay, unrelated).
        struct EventCase {
            let label: String
            let game: KyroSportsGame
            let target: LiveTVChannel
            let targetGuide: EPGProgram?
            let distractors: [(channel: LiveTVChannel, program: EPGProgram?)]
            let expectAutoV2: Bool
        }

        func ch(_ id: Int, _ name: String, _ cat: String, guideID: String? = nil) -> LiveTVChannel {
            LiveTVChannel(id: provider.uuidString + ":\(id)", guideID: guideID, name: name,
                          streamURL: URL(string: "https://example.invalid/\(id)")!, logoURL: nil, category: cat, streamID: id)
        }
        func prog(_ gid: String, _ title: String, summary: String? = nil) -> EPGProgram {
            EPGProgram(channelID: gid, start: start, end: start.addingTimeInterval(10_800), title: title, summary: summary)
        }

        let cases: [EventCase] = [
            // 1. NFL summary-only + listed broadcaster (ESPN) -> v1 abstains, v2 corroborates!
            .init(label: "nfl-summary-espn",
                  game: makeGame(.nfl, "1", home: "Eagles", homeAbbr: "PHI", homeLoc: "Philadelphia",
                                 away: "Ravens", awayAbbr: "BAL", awayLoc: "Baltimore", broadcast: "ESPN"),
                  target: ch(101, "US | ESPN FHD", "NFL", guideID: "g101"),
                  targetGuide: prog("g101", "NFL Football", summary: "Live: Philadelphia Eagles vs Baltimore Ravens"),
                  distractors: [
                      (ch(102, "US | ESPN 2 HD", "NFL", guideID: "g102"), prog("g102", "NFL Football (Replay)", summary: "Philadelphia Eagles vs Baltimore Ravens")),
                      (ch(103, "US | FOX HD", "NFL", guideID: "g103"), prog("g103", "NFL Football", summary: "Philadelphia Eagles vs Dallas Cowboys"))
                  ],
                  expectAutoV2: true),
            // 2. NFL summary-only WITHOUT listed broadcaster -> MUST stay uncertain (0% false autoplay!)
            .init(label: "nfl-summary-unlisted",
                  game: makeGame(.nfl, "2", home: "Eagles", homeAbbr: "PHI", homeLoc: "Philadelphia",
                                 away: "Ravens", awayAbbr: "BAL", awayLoc: "Baltimore", broadcast: "CBS"),
                  target: ch(104, "Sports Arena 7 HD", "NFL", guideID: "g104"),
                  targetGuide: prog("g104", "NFL Football", summary: "Live: Philadelphia Eagles vs Baltimore Ravens"),
                  distractors: [],
                  expectAutoV2: false),
            // 3. MLB RSN (YES Network) summary-only corroborated -> v2 corroborates!
            .init(label: "mlb-summary-yes",
                  game: makeGame(.mlb, "3", home: "Yankees", homeAbbr: "NYY", homeLoc: "New York",
                                 away: "Orioles", awayAbbr: "BAL", awayLoc: "Baltimore", broadcast: "YES"),
                  target: ch(105, "USA | YES Network HD", "MLB", guideID: "g105"),
                  targetGuide: prog("g105", "MLB Baseball", summary: "New York Yankees vs Baltimore Orioles live"),
                  distractors: [
                      (ch(106, "USA | YES Network Alt", "MLB", guideID: "g106"), prog("g106", "Yankees vs Red Sox"))
                  ],
                  expectAutoV2: true),
            // 4. NBA typo-only (missing EPG) -> v1 misses completely, v2 surfaces in rankedManualCandidates Top-1!
            .init(label: "nba-typo-no-epg",
                  game: makeGame(.nba, "4", home: "Warriors", homeAbbr: "GSW", homeLoc: "Golden State",
                                 away: "Nuggets", awayAbbr: "DEN", awayLoc: "Denver", broadcast: "TNT"),
                  target: ch(107, "TNT HD: Warriros vs Nuggetz", "NBA"),
                  targetGuide: nil,
                  distractors: [
                      (ch(108, "Sports 9: Warriros vs Nuggetz (Replay)", "NBA"), nil)
                  ],
                  expectAutoV2: false),
            // 5. NHL undated event slot + listed broadcaster (Sportsnet) -> Path C corroborates!
            .init(label: "nhl-undated-sportsnet",
                  game: makeGame(.nhl, "5", home: "Maple Leafs", homeAbbr: "TOR", homeLoc: "Toronto",
                                 away: "Canadiens", awayAbbr: "MTL", awayLoc: "Montreal", broadcast: "Sportsnet"),
                  target: ch(109, "CA | Sportsnet: Maple Leafs vs Canadiens", "NHL"),
                  targetGuide: nil,
                  distractors: [
                      (ch(110, "CA | TSN: Maple Leafs vs Bruins", "NHL"), nil)
                  ],
                  expectAutoV2: true),
            // 6. NCAAF fresh guide + extra undated backup feed -> verified AND rankedManualCandidates BOTH populated!
            .init(label: "ncaaf-verified-plus-manual",
                  game: makeGame(.collegeFootball, "6", home: "Michigan", homeAbbr: "MICH", homeLoc: "Michigan",
                                 away: "Ohio State", awayAbbr: "OSU", awayLoc: "Ohio State", broadcast: "FOX"),
                  target: ch(111, "US | FOX 4K", "NCAAF", guideID: "g111"),
                  targetGuide: prog("g111", "Ohio State at Michigan"),
                  distractors: [
                      (ch(112, "NCAAF Event 01: Ohio State vs Michigan", "NCAAF"), nil)
                  ],
                  expectAutoV2: true),
            // 7. Soccer international broadcaster (Sky Sports) summary-only corroborated -> v2 corroborates!
            .init(label: "soccer-summary-sky",
                  game: makeGame(.soccer, "7", home: "Arsenal", homeAbbr: "ARS", homeLoc: nil,
                                 away: "Chelsea", awayAbbr: "CHE", awayLoc: nil, broadcast: "Sky Sports"),
                  target: ch(113, "UK | Sky Sports Main Event UHD", "Soccer", guideID: "g113"),
                  targetGuide: prog("g113", "Live Football", summary: "Premier League: Arsenal vs Chelsea"),
                  distractors: [],
                  expectAutoV2: true),
            // 8. ATP both-initials + Tennis Channel broadcaster + tournament + zoned kickoff -> v2 corroborates!
            .init(label: "atp-both-initials-tc",
                  game: makeGame(.atp, "8", home: "Rei Sakamoto", homeAbbr: "SAK", homeLoc: nil,
                                 away: "Moïse Kouamé", awayAbbr: "KOU", awayLoc: nil,
                                 broadcast: "Tennis Channel", tournament: "Next Gen ATP Finals", isSingles: true),
                  target: ch(114, "Tennis Channel 02: Next Gen ATP Finals: R. Sakamoto vs M. Kouame @ 11 Dec 10:10 AM ET", "ATP"),
                  targetGuide: nil,
                  distractors: [],
                  expectAutoV2: true),
            // 9. WTA both-initials WITHOUT listed broadcaster -> MUST stay uncertain!
            .init(label: "wta-both-initials-unlisted",
                  game: makeGame(.wta, "9", home: "Iga Świątek", homeAbbr: "SWI", homeLoc: nil,
                                 away: "Zheng Qinwen", awayAbbr: "ZHE", awayLoc: nil,
                                 broadcast: "Tennis Channel", tournament: "WTA Finals", isSingles: true),
                  target: ch(115, "VIP Sports 08: WTA Finals: I. Swiatek vs Z. Qinwen @ 11 Dec 10:10 AM ET", "WTA"),
                  targetGuide: nil,
                  distractors: [],
                  expectAutoV2: false),
            // 10. Adversarial negative: listed broadcaster ESPN + wrong opponent in summary -> MUST NOT auto-play!
            .init(label: "adv-espn-wrong-opponent",
                  game: makeGame(.nfl, "10", home: "Eagles", homeAbbr: "PHI", homeLoc: "Philadelphia",
                                 away: "Ravens", awayAbbr: "BAL", awayLoc: "Baltimore", broadcast: "ESPN"),
                  target: ch(116, "US | ESPN HD", "NFL", guideID: "g116"),
                  targetGuide: prog("g116", "NFL Football", summary: "Philadelphia Eagles vs Dallas Cowboys"),
                  distractors: [],
                  expectAutoV2: false),
        ]

        var v1Auto = 0, v2Auto = 0, v2FalseAuto = 0
        var v1Covered = 0, v2Covered = 0, v2Top1 = 0, v2Top3 = 0
        var positiveEvents = 0

        for item in cases {
            let isPositiveEvent = item.label != "adv-espn-wrong-opponent"
            if isPositiveEvent { positiveEvents += 1 }
            let allChannels = [item.target] + item.distractors.map(\.channel)
            let allPrograms = ([item.targetGuide] + item.distractors.map(\.program)).compactMap { $0 }
            let epgChannels = allChannels.compactMap { c in c.guideID.map { EPGChannel(id: $0, displayNames: [c.name]) } }
            let guide: EPGIndex? = allPrograms.isEmpty ? nil
                : try EPGIndex(document: .init(channels: epgChannels, programs: allPrograms),
                               fetchedAt: now, now: now, limits: EPGLimits())
            let index = KyroSportsChannelIndex.build(channels: allChannels, providerID: provider)!
            let keys = guide.flatMap { index.guideKeyMap(for: $0) }
            let disc = KyroSportsStreamMatcher.match(request: .init(game: item.game, now: now),
                                                     index: index, guide: guide, guideKeys: keys)
            let strict = (disc.matches + disc.overflowMatches).filter {
                KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: item.game, now: now)
            }
            let out = TVSportsIntelligenceEngine.evaluate(
                discovery: disc, strictVerified: strict, game: item.game, index: index,
                providerID: provider, patternStore: patternStore, now: now, manualLimit: 8)

            let v1HasTargetAuto = strict.contains { $0.channel.id == item.target.id }
            let v2HasTargetAuto = out.verifiedFeeds.contains { $0.channel.id == item.target.id }
            let v1All = disc.matches + disc.overflowMatches + disc.possibleBroadcasters
            let v2All = out.verifiedFeeds + out.rankedManualCandidates

            if isPositiveEvent {
                if v1HasTargetAuto { v1Auto += 1 }
                if v2HasTargetAuto { v2Auto += 1 }
                if v1All.contains(where: { $0.channel.id == item.target.id }) { v1Covered += 1 }
                if let rankIdx = v2All.firstIndex(where: { $0.channel.id == item.target.id }) {
                    v2Covered += 1
                    if rankIdx == 0 { v2Top1 += 1 }
                    if rankIdx < 3 { v2Top3 += 1 }
                }
            } else if !out.verifiedFeeds.isEmpty {
                v2FalseAuto += 1
            }

            precondition(v2HasTargetAuto == item.expectAutoV2,
                         "ENGINE20 mismatch on \(item.label): expected auto=\(item.expectAutoV2), got \(v2HasTargetAuto)")
            if item.label == "ncaaf-verified-plus-manual" {
                precondition(!out.verifiedFeeds.isEmpty && !out.rankedManualCandidates.isEmpty,
                             "rankedManualCandidates must still be populated even when verifiedFeeds exist")
            }
        }
        precondition(v2FalseAuto == 0, "Engine 2.0 produced false autoplay on adversarial negative")
        precondition(v2Covered == positiveEvents && v2Top1 == positiveEvents,
                     "Engine 2.0 must achieve 100% Top-1 candidate coverage on held-out live events")

        // Verify provider-specific pattern learning from explicit confirmations only (salted, reversible, manual-only).
        let vipChannel = ch(200, "VIP Tennis 01: Next Gen Finals", "VIP | TENNIS")
        let genericChannel = ch(201, "Sports Backup 99: Next Gen Finals", "General Sports")
        precondition(patternStore.manualRankingBoost(for: vipChannel, providerID: provider, league: .atp) == 0)
        patternStore.recordConfirmation(channel: vipChannel, providerID: provider, league: .atp)
        let boosted = patternStore.manualRankingBoost(for: vipChannel, providerID: provider, league: .atp)
        precondition(boosted > 0 && patternStore.manualRankingBoost(for: genericChannel, providerID: provider, league: .atp) == 0,
                     "explicit confirmation must boost matching provider pattern only")
        precondition(patternStore.manualRankingBoost(for: vipChannel, providerID: UUID(), league: .atp) == 0,
                     "provider pattern must not leak across providers")
        let rawPatternData = defaults.data(forKey: "kyro.tv.providerConfirmationPatterns.v1")!
        let rawPatternStr = String(data: rawPatternData, encoding: .utf8)!
        precondition(!rawPatternStr.contains("VIP") && !rawPatternStr.contains("TENNIS"),
                     "provider pattern store must persist salted digests only")
        patternStore.revokeConfirmation(channel: vipChannel, providerID: provider, league: .atp)
        precondition(patternStore.manualRankingBoost(for: vipChannel, providerID: provider, league: .atp) == 0,
                     "revoking confirmation must reverse provider pattern boost")

        print("ENGINE20 event-level (n=\(positiveEvents) live + 1 adv): v1Auto=\(v1Auto)/\(positiveEvents) -> v2Auto=\(v2Auto)/\(positiveEvents), v2FalseAuto=\(v2FalseAuto)/1, eventCoverage v1=\(v1Covered)/\(positiveEvents) -> v2=\(v2Covered)/\(positiveEvents), Top1=\(v2Top1)/\(positiveEvents), Top3=\(v2Top3)/\(positiveEvents)")
        print("PASS ENGINE20: multi-evidence corroboration, ranked manual candidates alongside verified feeds, 4-way availability states, and reversible salted provider patterns")
    }

    static func runHeldOut(provider: UUID) throws {
        var doubles = Counts()
        var teamHeldOut = Counts()
        func makeGame(league: KyroSportLeague, homeName: String, homeAbbr: String, homeLoc: String?,
                      awayName: String, awayAbbr: String, awayLoc: String?,
                      tournament: String? = nil, isSingles: Bool = true) -> KyroSportsGame {
            .init(id: .init(provider: "heldout", league: league, rawID: "\(league.rawValue)-\(homeAbbr)-\(awayAbbr)"),
                  league: league, startTime: start, status: .live,
                  home: .init(team: .init(id: "home", league: league, abbreviation: homeAbbr, nickname: homeName, location: homeLoc)),
                  away: .init(team: .init(id: "away", league: league, abbreviation: awayAbbr, nickname: awayName, location: awayLoc)),
                  tournament: tournament, isSingles: isSingles)
        }
        func check(_ label: String, game: KyroSportsGame, category: String, matches: Bool,
                   title: String = "Arena Live HD", guide: String? = nil, expectedAuto: Bool,
                   count: inout Counts) throws {
            let channel = LiveTVChannel(id: provider.uuidString + ":99", guideID: guide == nil ? nil : "station",
                                        name: title, streamURL: URL(string: "https://example.invalid/99")!,
                                        logoURL: nil, category: category, streamID: 99)
            let guideIndex = try guide.map { gTitle in
                let program = EPGProgram(channelID: "station", start: start,
                                         end: start.addingTimeInterval(10_800), title: gTitle, summary: nil)
                return try EPGIndex(document: .init(channels: [.init(id: "station", displayNames: [title])],
                                                    programs: [program]),
                                    fetchedAt: now, now: now, limits: EPGLimits())
            }
            let input = Input(provider: provider, request: .init(game: game, now: now), channel: channel, guide: guideIndex)
            let index = KyroSportsChannelIndex.build(channels: [channel], providerID: provider)!
            let actual = selection(input, index: index, keys: guideIndex.flatMap { index.guideKeyMap(for: $0) })
            count.rows += 1
            count.positives += matches ? 1 : 0
            count.retrieved += actual.retrieved && matches ? 1 : 0
            count.auto += actual.auto ? 1 : 0
            count.trueAuto += actual.auto && matches ? 1 : 0
            precondition(actual.auto == expectedAuto, "HELDOUT mismatch: \(label) expected auto=\(expectedAuto), got \(actual.auto), retrieved=\(actual.retrieved)")
        }

        // 1. Held-out ATP Doubles (positives + adversarial negatives)
        let atpDoubles = makeGame(league: .atp,
                                  homeName: "Marcelo Arévalo / Mate Pavić", homeAbbr: "ARP", homeLoc: nil,
                                  awayName: "Harri Heliövaara / Henry Patten", awayAbbr: "HHP", awayLoc: nil,
                                  tournament: "ATP Finals", isSingles: false)
        try check("atp-doubles/full-guide", game: atpDoubles, category: "ATP", matches: true,
                  guide: "Doubles: Arévalo / Pavić vs Heliövaara / Patten", expectedAuto: true, count: &doubles)
        try check("atp-doubles/reversed-partners", game: atpDoubles, category: "ATP", matches: true,
                  guide: "Patten & Heliovaara vs Pavic / Arevalo", expectedAuto: true, count: &doubles)
        try check("atp-doubles/dated-slot", game: atpDoubles, category: "ATP", matches: true,
                  title: "Tennis 04: ATP Finals: Arevalo / Pavic vs Heliovaara / Patten @ 11 Dec 10:10 AM ET",
                  expectedAuto: true, count: &doubles)
        try check("atp-doubles/cet-24h-slot", game: atpDoubles, category: "ATP", matches: true,
                  title: "Tennis 04: ATP Finals: Patten & Heliovaara - Pavic & Arevalo @ 11 Dec 16:10 CET",
                  expectedAuto: true, count: &doubles)
        try check("atp-doubles/wrong-partner", game: atpDoubles, category: "ATP", matches: false,
                  title: "Tennis 04: ATP Finals: Arevalo / Koolhof vs Heliovaara / Patten @ 11 Dec 10:10 AM ET",
                  expectedAuto: false, count: &doubles)
        try check("atp-doubles/singles-label", game: atpDoubles, category: "ATP", matches: false,
                  guide: "Singles: Arevalo / Pavic vs Heliovaara / Patten", expectedAuto: false, count: &doubles)
        try check("atp-doubles/singles-two-players", game: atpDoubles, category: "ATP", matches: false,
                  title: "Tennis 04: ATP Finals: Mate Pavic vs Henry Patten @ 11 Dec 10:10 AM ET",
                  expectedAuto: false, count: &doubles)
        try check("atp-doubles/opposite-tour", game: atpDoubles, category: "WTA", matches: false,
                  title: "Tennis 04: WTA Finals: Arevalo / Pavic vs Heliovaara / Patten @ 11 Dec 10:10 AM ET",
                  expectedAuto: false, count: &doubles)
        try check("atp-doubles/replay", game: atpDoubles, category: "ATP", matches: false,
                  guide: "Doubles: Arevalo / Pavic vs Heliovaara / Patten (Rediffusion)",
                  expectedAuto: false, count: &doubles)
        try check("atp-doubles/conflicting-guide", game: atpDoubles, category: "ATP", matches: false,
                  title: "Tennis 04: ATP Finals: Arevalo / Pavic vs Heliovaara / Patten @ 11 Dec 10:10 AM ET",
                  guide: "Doubles: Arevalo / Pavic vs Bolelli / Vavassori", expectedAuto: false, count: &doubles)

        // Shared surname across opposing doubles pairs requires full given names.
        let sharedSurnameDoubles = makeGame(league: .atp,
                                            homeName: "Rajeev Ram / Joe Salisbury", homeAbbr: "RMS", homeLoc: nil,
                                            awayName: "Andy Ram / Matthew Ebden", awayAbbr: "RME", awayLoc: nil,
                                            tournament: "ATP Finals", isSingles: false)
        try check("atp-doubles/shared-surname-ambiguous", game: sharedSurnameDoubles, category: "ATP", matches: false,
                  guide: "Doubles: Ram / Salisbury vs Ram / Ebden", expectedAuto: false, count: &doubles)
        try check("atp-doubles/shared-surname-full", game: sharedSurnameDoubles, category: "ATP", matches: true,
                  guide: "Doubles: Rajeev Ram / Joe Salisbury vs Andy Ram / Matthew Ebden", expectedAuto: true, count: &doubles)

        // 2. Held-out WTA Doubles (positives + adversarial negatives)
        let wtaDoubles = makeGame(league: .wta,
                                  homeName: "Kateřina Siniaková / Taylor Townsend", homeAbbr: "SNT", homeLoc: nil,
                                  awayName: "Gabriela Dabrowski / Erin Routliffe", awayAbbr: "DBR", awayLoc: nil,
                                  tournament: "WTA Finals", isSingles: false)
        try check("wta-doubles/full-guide", game: wtaDoubles, category: "WTA", matches: true,
                  guide: "WTA Doubles: Siniaková / Townsend vs Dabrowski / Routliffe", expectedAuto: true, count: &doubles)
        try check("wta-doubles/reversed-partners", game: wtaDoubles, category: "WTA", matches: true,
                  guide: "Townsend & Siniakova vs Routliffe / Dabrowski", expectedAuto: true, count: &doubles)
        try check("wta-doubles/utc-24h-slot", game: wtaDoubles, category: "WTA", matches: true,
                  title: "Tennis 05: WTA Finals: Siniakova / Townsend vs Dabrowski / Routliffe @ 11 Dec 15:10 UTC",
                  expectedAuto: true, count: &doubles)
        try check("wta-doubles/wrong-partner", game: wtaDoubles, category: "WTA", matches: false,
                  guide: "WTA Doubles: Siniakova / Krejcikova vs Dabrowski / Routliffe", expectedAuto: false, count: &doubles)
        try check("wta-doubles/undated-slot", game: wtaDoubles, category: "WTA", matches: true,
                  title: "Tennis 05: WTA Finals: Siniakova / Townsend vs Dabrowski / Routliffe",
                  expectedAuto: false, count: &doubles)
        try check("wta-doubles/german-replay", game: wtaDoubles, category: "WTA", matches: false,
                  guide: "WTA Doubles: Siniakova / Townsend vs Dabrowski / Routliffe (Wiederholung)",
                  expectedAuto: false, count: &doubles)

        // 3. Held-out unseen team sports & soccer (abbreviations, city-only collision guard, American football veto)
        let bearsLions = makeGame(league: .nfl, homeName: "Bears", homeAbbr: "CHI", homeLoc: "Chicago",
                                  awayName: "Lions", awayAbbr: "DET", awayLoc: "Detroit")
        try check("heldout-nfl/abbr-guide", game: bearsLions, category: "NFL", matches: true,
                  guide: "CHI at DET", expectedAuto: true, count: &teamHeldOut)
        try check("heldout-nfl/city-only-collision-guard", game: bearsLions, category: "NFL", matches: true,
                  guide: "Chicago at Detroit", expectedAuto: false, count: &teamHeldOut)
        try check("heldout-nfl/abbr-wrong-sport", game: bearsLions, category: "NBA", matches: false,
                  guide: "NBA: CHI at DET", expectedAuto: false, count: &teamHeldOut)

        let billsChiefs = makeGame(league: .nfl, homeName: "Bills", homeAbbr: "BUF", homeLoc: "Buffalo",
                                   awayName: "Chiefs", awayAbbr: "KC", awayLoc: "Kansas City")
        try check("heldout-nfl/two-letter-abbr-abstain", game: billsChiefs, category: "NFL", matches: true,
                  guide: "BUF at KC", expectedAuto: false, count: &teamHeldOut)

        let bayernBvb = makeGame(league: .soccer, homeName: "Bayern München", homeAbbr: "FCB", homeLoc: nil,
                                 awayName: "Borussia Dortmund", awayAbbr: "BVB", awayLoc: nil)
        try check("heldout-soccer/football-eu", game: bayernBvb, category: "Soccer", matches: true,
                  guide: "Football: Bayern Munchen vs Borussia Dortmund", expectedAuto: true, count: &teamHeldOut)
        try check("heldout-soccer/college-football-veto", game: bayernBvb, category: "Soccer", matches: false,
                  guide: "College Football: Bayern Munchen vs Borussia Dortmund", expectedAuto: false, count: &teamHeldOut)
        try check("heldout-soccer/american-football-veto", game: bayernBvb, category: "Soccer", matches: false,
                  guide: "American Football: Bayern Munchen vs Borussia Dortmund", expectedAuto: false, count: &teamHeldOut)
        try check("heldout-soccer/diferido-replay", game: bayernBvb, category: "Fútbol", matches: false,
                  guide: "Fútbol: Bayern Munchen contra Borussia Dortmund (Diferido)", expectedAuto: false, count: &teamHeldOut)

        // 4. Held-out advisory manual-only likely matches + lightweight local ranking evaluation
        let fuzzyCatalog: [LiveTVChannel] = [
            LiveTVChannel(id: provider.uuidString + ":201", guideID: nil, name: "Pears vs Loins",
                          streamURL: URL(string: "https://example.invalid/201")!, logoURL: nil, category: "Sports", streamID: 201),
            LiveTVChannel(id: provider.uuidString + ":202", guideID: nil, name: "NFL: Bears vs Loins 12/11 10:10 AM ET",
                          streamURL: URL(string: "https://example.invalid/202")!, logoURL: nil, category: "NFL", streamID: 202),
            LiveTVChannel(id: provider.uuidString + ":203", guideID: nil, name: "NFL: Bears vs Loins (Replay)",
                          streamURL: URL(string: "https://example.invalid/203")!, logoURL: nil, category: "NFL", streamID: 203),
        ]
        let fuzzyIndex = KyroSportsChannelIndex.build(channels: fuzzyCatalog, providerID: provider)!
        let likelyLeads = KyroSportsStreamMatcher.advisoryFuzzyLeads(for: bearsLions, index: fuzzyIndex,
                                                                     excluding: [], stale: false, limit: 5)
        precondition(likelyLeads.count == 2, "replay must be excluded from advisory likely leads")
        precondition(likelyLeads.allSatisfy { !$0.isAutoPlayEligible && $0.confidence == .low },
                     "advisory likely leads must never be auto-play eligible")
        precondition(likelyLeads.first?.channel.id == provider.uuidString + ":202",
                     "lightweight local ranking must rank 1-exact-side + league + dated typo lead above 0-exact-side near-name collision")

        print("HELDOUT doubles: \(doubles.description)")
        print("HELDOUT team+soccer: \(teamHeldOut.description)")
        print("PASS heldout advisory likely leads: replay excluded, 0 autoPlay, top-1 ranked exact+league+dated typo over near-name collision")
    }

    static func benchmark(provider: UUID) throws {
        let distractors = (2...5_001).map { (id: Int) in
            LiveTVChannel(id: provider.uuidString + ":\(id)", guideID: nil, name: "Regional Sports Backup \(id)",
                          streamURL: URL(string: "https://example.invalid/\(id)")!, logoURL: nil, category: "Sports", streamID: id)
        }
        func milliseconds(_ body: () -> Void) -> Double {
            let start = DispatchTime.now().uptimeNanoseconds
            body()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        }
        for profile in profiles {
            let row = rows(profile).first { $0.label == (profile.isTennis ? "dated-slot" : "full-guide") }!
            let input = try input(row, profile: profile, provider: provider)
            let catalog = [input.channel] + distractors
            let index = KyroSportsChannelIndex.build(channels: catalog, providerID: provider)!
            let keys = input.guide.flatMap { index.guideKeyMap(for: $0) }
            let warm = (0..<11).map { _ in milliseconds { _ = selection(input, index: index, keys: keys) } }.sorted()
            let cold = (0..<3).map { _ in milliseconds {
                let coldIndex = KyroSportsChannelIndex.build(channels: catalog, providerID: provider)!
                _ = selection(input, index: coldIndex, keys: input.guide.flatMap { coldIndex.guideKeyMap(for: $0) })
            } }.sorted()
            print(String(format: "CORPUS timing %@ / %d ch: warm p50/p95 %.2f/%.2f ms; cold median/max %.2f/%.2f ms",
                         profile.league.rawValue, catalog.count, warm[5], warm[10], cold[1], cold[2]))
        }
        let nflProfile = profiles[0]
        let fuzzyRow = rows(nflProfile).first { $0.label == "two-typos" }!
        let fuzzyInput = try input(fuzzyRow, profile: nflProfile, provider: provider)
        let fuzzyCatalog = [fuzzyInput.channel] + distractors
        let fuzzyIndex = KyroSportsChannelIndex.build(channels: fuzzyCatalog, providerID: provider)!
        let fuzzyWarm = (0..<11).map { _ in milliseconds {
            let leads = KyroSportsStreamMatcher.advisoryFuzzyLeads(
                for: fuzzyInput.request.game, index: fuzzyIndex, excluding: [], stale: false, limit: 5)
            precondition(leads.count == 1 && !leads[0].isAutoPlayEligible)
        } }.sorted()
        print(String(format: "CORPUS timing advisory-fuzzy-fallback / %d ch: warm p50/p95 %.2f/%.2f ms",
                     fuzzyCatalog.count, fuzzyWarm[5], fuzzyWarm[10]))
    }
}
#endif
