#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

@main
enum KyroSportsBroadcastRankingHostChecks {
    static func main() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let provider = UUID()
        func team(_ name: String, _ city: String, _ id: String) -> KyroGameTeam {
            KyroGameTeam(team: .init(id: id, league: .nfl, abbreviation: id, nickname: name, location: city))
        }
        let game = KyroSportsGame(id: .init(provider: "espn", league: .nfl, rawID: "1"), league: .nfl, startTime: now,
                                 status: .live, home: team("Chiefs", "Kansas City", "KC"), away: team("Broncos", "Denver", "DEN"))
        func channel(_ id: String, _ name: String) -> LiveTVChannel {
            .init(id: provider.uuidString + ":" + id, guideID: id, name: name,
                  streamURL: URL(string: "https://iptv.example.invalid/" + id)!, logoURL: nil, category: "NFL")
        }
        let channels = [channel("uhd", "NFL 01 FOX 4K home feed"), channel("fhd", "NFL 02 ESPN 1080p away feed"),
                        channel("wrong", "NFL 03 ESPN 4K"), channel("replay", "NFL 04 4K"),
                        channel("hd", "NFL 05 FOX 720p")]
        let listings = ["Denver Broncos at Kansas City Chiefs", "Denver Broncos at Kansas City Chiefs",
                        "Denver Broncos at Las Vegas Raiders", "Denver Broncos at Kansas City Chiefs (Replay)",
                        "Denver Broncos at Kansas City Chiefs"]
        let document = EPGDocument(channels: channels.map { .init(id: $0.guideID!, displayNames: [$0.name]) },
                                   programs: zip(channels, listings).map { channel, title in
            EPGProgram(channelID: channel.guideID!, start: now.addingTimeInterval(-300),
                       end: now.addingTimeInterval(7_200), title: title)
        })
        let guide = try EPGIndex(document: document, fetchedAt: now, now: now, limits: EPGLimits())
        let matches = KyroSportsStreamMatcher.matchSynchronously(request: .init(game: game, now: now),
                                                               channels: channels, guide: guide)
        let eligible = (matches.matches + matches.overflowMatches).filter {
            KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: game, now: now)
        }
        func check(_ condition: Bool, _ name: String) {
            precondition(condition, name)
            print("PASS \(name)")
        }
        func ids(_ matches: [KyroSportsStreamMatch]) -> [String] { matches.compactMap(\.channel.guideID) }
        func order(_ input: KyroSportsRankingInput, _ candidates: [KyroSportsStreamMatch]? = nil) -> [KyroSportsStreamMatch] {
            KyroSportsBroadcastRanking.order(candidates ?? eligible, game: game, context: .init(game: game), input: input, now: now)
        }
        check(Set(ids(eligible)) == Set(["uhd", "fhd", "hd"]), "same event only; wrong opponent and replay excluded")
        check(eligible.allSatisfy { !KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: game, now: now.addingTimeInterval(9_000)) },
              "expired listing is not verified")
        let shared = TVSmartStreamSelection.eligibleMatches(eligible, isGuide: { _ in true }, channelName: { $0.channel.name },
                                                           stationsOnListing: { _ in ["FOX 5 Atlanta", "FOX 7 Boston"] })
        check(shared.eligible.isEmpty, "shared affiliate guide identity fails closed")
        check(ids(order(.standard)) == ["uhd", "fhd", "hd"], "best available prefers 4K")
        check(ids(order(.init(preference: .prefer1080p))).first == "fhd", "1080p preference")
        check(ids(order(.init(preference: .lowestBandwidth))).first == "hd", "low bandwidth preference")
        check(ids(order(.init(preferredNetwork: "ESPN"))).first == "fhd", "network preference")
        check(ids(order(.init(preferredFeed: .away))).first == "fhd", "commentary preference")
        let health = TVSmartStreamSelection.sportsHealth([
            channels[0].id: [.init(date: now.addingTimeInterval(-20), started: false), .init(date: now, started: false)],
            channels[1].id: [.init(date: now, started: true, secondsToStart: 2, stable: true, height: 1080)]
        ], now: now)
        check(ids(order(.init(health: health, preferredNetwork: "FOX"))).last == "uhd", "confirmed but failing preferred feed goes last")
        check(order(.init(health: health)).first?.broadcast?.isQualityMeasured == true, "measured video reused from tvOS history")
        check(order(.standard, eligible + eligible).count == 3, "identical address deduplicated")
        func feed(_ match: KyroSportsStreamMatch) -> TVSmartStreamSelection.Feed {
            .init(id: match.channel.id, url: match.channel.streamURL, streamID: nil, name: match.channel.name, favorite: false)
        }
        let ranked = order(.standard)
        let queue = TVSmartStreamSelection.sportsQueue(ranked + ranked, feed: feed, provider: provider, limit: 2)
        check(ids(queue) == ["uhd", "fhd"], "bounded queue does not attempt duplicate feeds")
        let alternatives = TVSmartStreamSelection.sportsQueue(ranked, feed: feed, excluding: feed(ranked[0]),
                                                             provider: provider, limit: 5)
        check(ids(alternatives) == ["fhd", "hd"], "verified alternate list excludes active feed")
        check(TVSmartStreamSelection.sportsQueue(ranked, feed: feed, provider: UUID(), limit: 3).isEmpty,
              "queue cannot cross providers")
        let archive = LiveTVArchiveRequest(kind: .catchup, channelID: channels[0].id, streamID: 1,
                                          programmeID: "p1", programmeTitle: "Game",
                                          programmeStart: now.addingTimeInterval(-3600), programmeEnd: now.addingTimeInterval(-600))
        check(LiveTVArchiveContinuity.keepsArchive(presentedChannelID: channels[0].id, activeChannelID: channels[0].id,
                                                   activeArchive: archive, state: .playing),
              "re-presenting active catch-up does not retune to live")
        check(!LiveTVArchiveContinuity.keepsArchive(presentedChannelID: channels[1].id, activeChannelID: channels[0].id,
                                                    activeArchive: archive, state: .playing),
              "another channel never inherits the archive")
        check(!LiveTVPlaybackPosition.live(programmeStart: now.addingTimeInterval(-300),
                                            programmeEnd: now.addingTimeInterval(600), now: now).isSeekable,
              "ordinary live broadcast remains non-seekable")
        let current = LiveTVArchiveRequest(kind: .startOver, channelID: channels[0].id, streamID: 1,
                                           programmeID: "p2", programmeTitle: "Live",
                                           programmeStart: now.addingTimeInterval(-300),
                                           programmeEnd: now.addingTimeInterval(600))
        let position = LiveTVPlaybackPosition.archive(current, enginePosition: 120, now: now)
        check(position.clampedTarget(-1) == 0 && position.clampedTarget(900) == 270,
              "start-over seeks stay between programme start and the provider's live-edge margin")
        check(current.shifted(toProgrammeOffset: position.clampedTarget(900)).startOffset == 240,
              "starting behind live floors to an addressable minute without seeking past live")
        let decoded = try JSONDecoder().decode(XtreamLiveStreamResponse.self,
            from: Data(#"{"stream_id":1,"tv_archive":"1","tv_archive_duration":"3"}"#.utf8))
        check(decoded.archiveSupport?.retention == 3 * 86_400 &&
              LiveTVArchiveSupport.xtream(archive: 0, durationDays: 3) == nil,
              "archive duration does not enable a channel when tv_archive is disabled")
        func panelEntry(_ sinceNow: TimeInterval, _ offset: Int) -> XtreamArchiveListing {
            .init(program: EPGProgram(channelID: "panel", start: now.addingTimeInterval(sinceNow),
                                      end: now.addingTimeInterval(sinceNow + 600), title: "Listing"),
                  hasArchive: true, observedOffsetSeconds: offset)
        }
        check(XtreamArchiveListings.currentPanelOffset([panelEntry(-3_600, 0), panelEntry(-600, 0)], now: now) == 0 &&
              XtreamArchiveListings.currentPanelOffset([panelEntry(-3_600, 0), panelEntry(-600, 3_600)], now: now) == nil &&
              XtreamArchiveListings.currentPanelOffset([panelEntry(-90_000, 0), panelEntry(-600, 0)], now: now) == nil,
              "missing panel zone can use agreeing recent listings, never stale or conflicting offsets")

        // Sanitized Xtream-compatible fixtures: provider omitted retention, sends mixed
        // scalar types, and publishes an authoritative programme that disagrees with the guide.
        let enabled = try JSONDecoder().decode(XtreamLiveStreamResponse.self,
            from: Data(#"{"stream_id":"42","name":"Example Events","category_id":8,"epg_channel_id":"events.example","tv_archive":"true"}"#.utf8))
        let disabled = try JSONDecoder().decode(XtreamLiveStreamResponse.self,
            from: Data(#"{"stream_id":43,"tv_archive":"false","tv_archive_duration":"7"}"#.utf8))
        let unknown = try JSONDecoder().decode(XtreamLiveStreamResponse.self,
            from: Data(#"{"stream_id":44,"tv_archive_duration":"7"}"#.utf8))
        check(enabled.streamID == 42 && enabled.categoryID == "8" && enabled.archiveSupport?.retention == nil &&
              enabled.archiveSupport?.source == .xtream && disabled.tvArchive == 0 && unknown.tvArchive == nil,
              "mixed provider scalars preserve advertised, disabled and omitted flags independently of retention")
        func fixtureChannel(_ digit: String, streamID: Int, support: LiveTVArchiveSupport?, disabled: Bool? = nil) -> LiveTVChannel {
            .init(id: provider.uuidString + ":" + String(repeating: digit, count: 64), guideID: "events.example",
                  name: "Example Events", streamURL: URL(string: "https://iptv.example.invalid/example.ts")!,
                  logoURL: nil, category: "Events", streamID: streamID, archive: support, archiveExplicitlyDisabled: disabled)
        }
        let sample = fixtureChannel("a", streamID: 42, support: enabled.archiveSupport)
        let off = fixtureChannel("b", streamID: 43, support: nil, disabled: true)
        let cached = LiveTVChannelSnapshot(providerID: provider, channels: [sample, off])
        let encoded = try JSONEncoder().encode(cached)
        let restored = try JSONDecoder().decode(LiveTVChannelSnapshot.self, from: encoded).materialize()
        check(restored.first?.archive == sample.archive && restored.last?.archiveExplicitlyDisabled == true &&
              !String(decoding: encoded, as: UTF8.self).contains("https:"),
              "cold cache restore retains yes-without-duration and explicit no without storing addresses")
        let unspecified = fixtureChannel("c", streamID: 44, support: nil)
        check(TVReplayRules.advertises(sample, confirmedListing: false) &&
              !TVReplayRules.advertises(off, confirmedListing: true) &&
              !TVReplayRules.advertises(unspecified, confirmedListing: false) &&
              TVReplayRules.advertises(unspecified, confirmedListing: true),
              "badge reflects provider capability independently of clock or programme playability")
        let seconds = Int(now.timeIntervalSince1970)
        let feed = Data("""
        {"epg_listings":[
          {"title":"Earlier Event","start_timestamp":"\(seconds - 3900)","stop_timestamp":\(seconds - 300),"has_archive":"true"},
          {"title":"Current Event","start_timestamp":"\(seconds - 300)","stop_timestamp":\(seconds + 600),"has_archive":true}
        ]}
        """.utf8)
        let entries = try XtreamArchiveListings.parse(feed, guideID: "events.example", now: now)
        let guideOnly = EPGProgram(channelID: "events.example", start: now.addingTimeInterval(-600),
                                   end: now.addingTimeInterval(600), title: "Stale guide schedule")
        let entryFlags = Dictionary(uniqueKeysWithValues: entries.compactMap { listing in
            listing.hasArchive.map { (TVReplayRules.key(listing.program.start), $0) }
        })
        var rules = TVReplayRules(support: restored.first?.archive, panelZoneKnown: true, archived: entryFlags)
        let resolved = rules.currentProgramme(panel: entries.map(\.program), guide: [guideOnly], now: now)
        check(resolved?.title == "Current Event" && !rules.availability(guideOnly, now: now).isPlayable,
              "a matching positive provider listing enables a current event without guessing retention or a guide-only replay")
        check(TVReplayRules.uncoveredGuide([guideOnly], behind: entries.map(\.program)).isEmpty,
              "the player guide cannot hide an overlapping provider listing with a stale guide row")
        let entry = rules.entry(for: resolved!, now: now)
        let restart = LiveTVArchiveTransport.request(entry: entry, channel: sample, offset: 0, now: now, elapsedOnly: true)
        let rewind = LiveTVArchiveTransport.request(entry: entry, channel: sample, offset: 270, now: now, elapsedOnly: true)
        check(restart?.kind == .startOver && restart?.durationMinutes == 5 && restart?.requestStart == entry.start
              && rewind?.durationMinutes == 1 && rewind?.requestStart == entry.start.addingTimeInterval(240),
              "start-from-beginning and live rewind open the same channel's archive without requesting unaired minutes")
        let unevenNow = now.addingTimeInterval(31)
        let nearEdge = LiveTVArchiveTransport.request(entry: entry, channel: sample, offset: 301,
                                                       now: unevenNow, elapsedOnly: true)
        check(nearEdge.map { $0.requestStart.addingTimeInterval(Double($0.durationMinutes) * 60) <= unevenNow } == true,
              "rounding the live rewind to the provider minute does not request part of an unaired minute")
        check(LiveTVArchiveTransport.request(entry: entry, channel: off, offset: 0, now: now, elapsedOnly: true) == nil &&
              LiveTVArchiveEndAction.resolve(rewind!) == .returnToLive,
              "explicit catalog denial cannot transition into archive; an ended archive returns to live")
        rules.archived[TVReplayRules.key(entry.start)] = false
        check(rules.currentProgramme(panel: entries.map(\.program), guide: [guideOnly], now: now) == nil,
              "an explicit programme denial never falls back to an overlapping guide entry")
        let visible = TVLivePlayerAction.available(state: .playing, canRetry: false, isFavorite: false, hasPicture: true,
                                                   canStartOver: true, hasCatchUp: true)
        let archivedActions = TVLivePlayerAction.available(state: .playing, canRetry: false, isFavorite: false, hasPicture: true,
                                                           isReplay: true, hasCatchUp: true)
        check(visible.contains(.rewindLive) && visible.contains(.startOver) && !visible.contains(.returnToLive) &&
              archivedActions.contains(.returnToLive) && !archivedActions.contains(.rewindLive),
              "remote transport actions switch from live rewind and restart to replay transport and Return to Live")
        try tennisReproduction(provider: provider)
        localConfirmationChecks(provider: provider)
        try KyroTVSportsIdentityCorpus.run(provider: provider)
    }

    static func tennisReproduction(provider: UUID) throws {
        let start = ISO8601DateFormatter().date(from: "2026-12-11T15:10:00Z")!
        let now = start.addingTimeInterval(75 * 60)
        let exact = "Tennis 02: ATP Next Gen Finals: Kouame, Moise - Sakamoto, Rei @ 11 Dec 10:10 AM ET"
        func player(_ name: String, _ id: String) -> KyroGameTeam {
            .init(team: .init(id: id, league: .atp, abbreviation: id, nickname: name))
        }
        func event(home: String = "Rei Sakamoto", away: String = "Moïse Kouamé",
                   singles: Bool = true) -> KyroSportsGame {
            .init(id: .init(provider: "fixture", league: .atp, rawID: "ng"), league: .atp, startTime: start,
                  status: .live, statusDetail: "Third set", home: player(home, "one"), away: player(away, "two"),
                  tournament: "Next Gen ATP Finals", isSingles: singles)
        }
        func feed(_ title: String, _ id: Int = 42) -> LiveTVChannel {
            .init(id: provider.uuidString + ":\(id)", guideID: nil, name: title, streamURL: URL(string: "https://example.invalid/\(id)")!,
                  logoURL: nil, category: "ATP Tennis", streamID: id)
        }
        let game = event()
        let fixtures: [(String, Bool)] = [
            (exact, true),
            ("ATP Next Generation Finals: Rei Sakamoto vs M. Kouamé @ 11 December 2026 10:10 AM ET", true),
            (exact.replacingOccurrences(of: "10:10 AM ET", with: "3:10 PM UTC"), true),
            (exact.replacingOccurrences(of: "11 Dec", with: "10 Dec"), false),
            (exact.replacingOccurrences(of: "11 Dec", with: "11 Dec 2025"), false),
            (exact.replacingOccurrences(of: "10:10 AM ET", with: "10:10 AM PT"), false),
            (exact.replacingOccurrences(of: "10:10 AM ET", with: "10:10 AM"), false),
            (exact + " / 11 Dec 11:30 AM ET", false),
            (exact + " Replay", false),
            (exact.replacingOccurrences(of: "Kouame, Moise", with: "Kouame, Jean"), false),
            (exact.replacingOccurrences(of: "Kouame, Moise", with: "Diallo, Gabriel"), false),
            (exact.replacingOccurrences(of: "Kouame, Moise", with: "Kouame, M.")
                .replacingOccurrences(of: "Sakamoto, Rei", with: "Sakamoto, R."), false),
            (exact.replacingOccurrences(of: "Next Gen Finals", with: "Rome Masters"), false),
            (exact.replacingOccurrences(of: "Kouame, Moise", with: "Kouame, Moise / Diallo, Gabriel"), false),
        ]
        let channels = fixtures.enumerated().map { feed($0.element.0, $0.offset + 100) }
        let evidence = KyroSportsStreamMatcher.matchSynchronously(request: .init(game: game, now: now),
                                                                 channels: channels, guide: nil)
        let candidates = evidence.matches + evidence.overflowMatches
        precondition(candidates.contains { $0.channel.id == channels[0].id && $0.program == nil },
                     "reported feed is discovered even without an EPG row")
        precondition(!TVSmartStreamSelection.namesKickoff(exact, at: start), "old strict gate rejects the owner’s date format")
        let confirmed = candidates.filter { KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: game, now: now) }
        let health = KyroSportsRankingInput(health: TVSmartStreamSelection.sportsHealth([
            channels[9].id: [.init(date: now, started: true, secondsToStart: 1, stable: true, height: 1080)]
        ], now: now))
        let ranked = KyroSportsBroadcastRanking.order(confirmed, game: game, context: .init(game: game), input: health, now: now)
        let queue = TVSmartStreamSelection.sportsQueue(ranked, feed: {
            .init(id: $0.channel.id, url: $0.channel.streamURL, streamID: $0.channel.streamID, name: $0.channel.name, favorite: false)
        }, provider: provider, limit: 3)
        let expected = Set(zip(channels, fixtures).filter { $0.1.1 }.map { $0.0.id })
        precondition(Set(queue.map(\.channel.id)) == expected, "direct tap must enqueue exactly the three labeled verified feeds")
        precondition(KyroSportsStreamMatcher.tennisTVIdentity(feed(exact), game: game, now: start.addingTimeInterval(86_400))
                     == .outsideLiveWindow)
        precondition(KyroSportsStreamMatcher.tennisTVIdentity(feed(exact), game: event(singles: false), now: now)
                     == .outsideLiveWindow)
        let sameSurname = event(home: "Rei Sakamoto", away: "Riku Sakamoto")
        let sameTitle = exact.replacingOccurrences(of: "Kouame, Moise", with: "Sakamoto, Riku")
        precondition(KyroSportsStreamMatcher.tennisTVIdentity(feed(sameTitle), game: sameSurname, now: now) == .confirmed)
        precondition(KyroSportsStreamMatcher.tennisTVIdentity(feed(sameTitle.replacingOccurrences(of: "Sakamoto, Riku", with: "Sakamoto, R.")),
                                                            game: sameSurname, now: now) == .ambiguousPlayers)
        func guideMatch(_ title: String) -> KyroSportsStreamMatch {
            .init(id: "guide-case", channel: feed(sameTitle),
                  program: .init(channelID: "event-only", start: start, end: now.addingTimeInterval(1200), title: title),
                  confidence: .high, score: 100, reasons: [], isStale: false, isAutoPlayEligible: true)
        }
        precondition(!KyroSportsStreamMatcher.hasStrictTVEventIdentity(guideMatch("Sakamoto vs Sakamoto"),
                                                                     game: sameSurname, now: now))
        precondition(KyroSportsStreamMatcher.hasStrictTVEventIdentity(guideMatch("Rei Sakamoto vs Sakamoto, Riku"),
                                                                    game: sameSurname, now: now))
        var guided = feed(exact)
        guided = .init(id: guided.id, guideID: "event-only", name: guided.name, streamURL: guided.streamURL,
                       logoURL: nil, category: guided.category, streamID: guided.streamID)
        let wrongGuide = EPGDocument(channels: [.init(id: "event-only", displayNames: [guided.name])],
            programs: [.init(channelID: "event-only", start: start, end: now.addingTimeInterval(3600),
                             title: "Rei Sakamoto vs Gabriel Diallo")])
        let wrongIndex = try EPGIndex(document: wrongGuide, fetchedAt: now, now: now, limits: EPGLimits())
        let conflicting = KyroSportsStreamMatcher.matchSynchronously(request: .init(game: game, now: now),
                                                                     channels: [guided], guide: wrongIndex)
        precondition(conflicting.matches.isEmpty && conflicting.diagnostics.tennisCatalogVetoes["conflictingCurrentGuide"] == 1)
        print("PASS tennis no-EPG direct queue: 3/3 positives, 0/11 false autoplay; shared surnames and doubles checked separately")
        print("PASS tennis: a unique, fresh, conflicting current guide vetoes a dedicated slot")

        let catalog = channels + (0..<5_000).map { feed("Sports backup slot \($0)", 1_000 + $0) }
        let index = KyroSportsChannelIndex.build(channels: catalog, providerID: provider)!
        let request = KyroSportsStreamMatchRequest(game: game, now: now)
        let samples = (0..<21).map { _ -> Double in
            let started = ProcessInfo.processInfo.systemUptime
            let found = KyroSportsStreamMatcher.match(request: request, index: index, guide: nil, guideKeys: nil)
            let verified = (found.matches + found.overflowMatches)
                .filter { KyroSportsStreamMatcher.hasStrictTVEventIdentity($0, game: game, now: now) }
            precondition(Set(verified.map(\.channel.id)) == expected)
            return (ProcessInfo.processInfo.systemUptime - started) * 1_000
        }.sorted()
        print(String(format: "Tennis warm candidate retrieval + identity, %d channels / %d samples: p50 %.2f ms, p95 %.2f ms",
                     catalog.count, samples.count, samples[10], samples[19]))
    }

    static func localConfirmationChecks(provider: UUID) {
        let suiteName = "kyro.localMatchConfirmation.hostCheck.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = TVLocalMatchConfirmationStore(defaults: defaults)
        let otherProvider = UUID()
        let start = Date(timeIntervalSince1970: 1_797_001_800)
        let now = start.addingTimeInterval(3_600)
        let channelID = "\(provider.uuidString):42"
        let eventID = "espn|atp|match-42"

        // Manual playback observation alone is never confirmation.
        var obs = TVSmartStreamObservation(channelID: channelID, requestedAt: 0)
        _ = obs.firstPicture(at: 1.0, measurement: .init(height: 1080, frameRate: 59.94), day: start)
        precondition(!store.isConfirmed(channelID: channelID, providerID: provider, eventID: eventID,
                                        catalogRevision: 7, now: now),
                     "manual playback measurement must never count as event confirmation")

        // Explicit confirmation applies only to matching provider, event, catalog revision, and before expiry.
        store.confirm(channelID: channelID, providerID: provider, eventID: eventID,
                      catalogRevision: 7, eventStart: start, now: now)
        precondition(store.isConfirmed(channelID: channelID, providerID: provider, eventID: eventID,
                                       catalogRevision: 7, now: now),
                     "explicit confirmation should be active for the exact scoped live event")
        precondition(!store.isConfirmed(channelID: channelID, providerID: otherProvider, eventID: eventID,
                                        catalogRevision: 7, now: now),
                     "confirmation must not cross providers")
        precondition(!store.isConfirmed(channelID: channelID, providerID: provider, eventID: "espn|atp|other",
                                        catalogRevision: 7, now: now),
                     "confirmation must not cross events")

        // Verify persisted payload uses salted digests and contains no raw channel or event identifiers.
        let rawData = defaults.data(forKey: "kyro.tv.localMatchConfirmation.v1")!
        let rawString = String(data: rawData, encoding: .utf8)!
        precondition(!rawString.contains(channelID) && !rawString.contains(eventID),
                     "persisted confirmation store must not leak raw channel or event IDs")

        // Reversible: revoke removes confirmation immediately.
        store.revoke(channelID: channelID, providerID: provider, eventID: eventID)
        precondition(!store.isConfirmed(channelID: channelID, providerID: provider, eventID: eventID,
                                        catalogRevision: 7, now: now),
                     "revoking confirmation must immediately revert to unverified")

        // Re-confirm, then verify catalog revision bump invalidates it.
        store.confirm(channelID: channelID, providerID: provider, eventID: eventID,
                      catalogRevision: 7, eventStart: start, now: now)
        precondition(!store.isConfirmed(channelID: channelID, providerID: provider, eventID: eventID,
                                        catalogRevision: 8, now: now),
                     "catalog revision change must invalidate local confirmation")

        // Re-confirm, then verify expiry invalidates it.
        store.confirm(channelID: channelID, providerID: provider, eventID: eventID,
                      catalogRevision: 8, eventStart: start, now: now)
        precondition(!store.isConfirmed(channelID: channelID, providerID: provider, eventID: eventID,
                                        catalogRevision: 8, now: start.addingTimeInterval(7 * 3_600)),
                     "confirmation must expire with the event")
        print("PASS local match confirmation: explicit, reversible, provider/event/catalog scoped, expiring, salted")
    }
}
#endif
