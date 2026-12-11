#if os(tvOS)
import AetherEngine
import SwiftUI

/// The Apple TV live player. One full-screen control owns the remote for the whole time a channel
/// plays, and the overlays are drawn from state, so focus cannot be lost while they come and go.
///
/// Up or Down opens the channel guide over the picture. Moving only reads guide data; the stream
/// changes when Select is pressed. Back closes an open overlay first, then the player. Player
/// settings and one channel's earlier programs are covers with focus of their own.
struct TVLivePlayerView: View {
    let availableChannels: [LiveTVChannel]
    let session: LiveTVPlayerSession
    let service: LiveTVService

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var channel: LiveTVChannel
    @State private var presentedEpoch: Int?
    @State private var layer: TVLivePlayerLayer = .banner
    @State private var surf: TVChannelSurf?
    @State private var channels: [LiveTVChannel] = []
    @State private var replays = TVReplayListings()
    @State private var action: TVLivePlayerAction = .guide
    @State private var panel: Panel?
    /// Where a run of skips will land. The replay moves once, after the remote rests.
    @State private var pendingSeek: TimeInterval?
    /// Why the last replay request could not start.
    @State private var notice: String?
    /// Restarts the timer that hides the banner and the controls.
    @State private var interaction = 0
    /// Mute changes only the engine's output volume: the stream and its connection keep running.
    @State private var mute = TVLiveMuteState()
    @FocusState private var ownsRemote: Bool

    init(channel: LiveTVChannel, channels: [LiveTVChannel], session: LiveTVPlayerSession, service: LiveTVService) {
        _channel = State(initialValue: channel)
        availableChannels = channels
        self.session = session
        self.service = service
    }

    private enum Panel: String, Identifiable {
        case settings, earlier, channelBrowser, alternateFeeds
        var id: String { rawValue }
    }

    private var isReplay: Bool { session.activeArchive != nil }
    @State private var previousMemo = TVLivePreviousChannelMemo<LiveTVChannel>()

    private var aetherEngine: AetherEngine? { (session.engine as? AetherLiveTVEngine)?.engine }

    /// The last distinct channel that reached playing. Live TV records a channel only once it plays,
    /// so a channel that failed to start never becomes "previous"; pressing it again toggles back.
    private var previousChannel: LiveTVChannel? {
        let recent = service.recentlyWatchedRecords.map(\.channelID)
        let id = TVLiveChannelHistory.previous(current: channel.id, recent: recent)
        // The catalog, memoized per provider and catalog revision. Tuning re-resolves through
        // `sportsResolve` against the same catalog, so this is the channel that would play. The
        // player's own list is only an uncached fallback for a channel the catalog lacks.
        let cataloged = previousMemo.resolve(previousID: id, providerID: service.selectedProviderID?.uuidString,
                                             revision: service.channelCatalogRevision) {
            service.channels.first { $0.id == id }
        }
        guard cataloged == nil, let id else { return cataloged }
        return availableChannels.first { $0.id == id }
    }

    var body: some View {
        ZStack {
            Color.black
            if let aether = (session.engine as? AetherLiveTVEngine)?.engine {
                ZStack {
                    AetherPlayerSurface(engine: aether)
                        .task { service.presentation.playerDidAppear(channel) }
                    LiveTVSubtitleLayer(engine: aether)
                }
            }
            remoteOwner
            overlays.allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .foregroundStyle(.white)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: layer)
        .defaultFocus($ownsRemote, true)
        .onPlayPauseCommand {
            session.togglePlayback()
            if layer != .guide { show(.banner) }
        }
        .onExitCommand(perform: back)
        .task {
            guard service.presentation.activeChannel?.id == channel.id else { return }
            service.playPresentedChannel(channel)
        }
        .task(id: channel.id) {
            if service.archive.canCheckTVListings(for: channel) { loadReplays(for: channel) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { pendingSeek = nil }
            if phase == .active, panel == nil { ownsRemote = true }
        }
        .onAppear {
            if presentedEpoch == nil { presentedEpoch = service.presentation.presentationEpoch }
            ownsRemote = true
        }
        .task(id: interaction) {
            guard layer == .banner || layer == .controls else { return }
            try? await Task.sleep(for: .seconds(layer == .banner ? 5 : 8))
            // A failed or paused channel keeps its controls; there is nothing to hide them from.
            guard !Task.isCancelled, session.state == .playing, panel == nil,
                  layer == .banner || layer == .controls else { return }
            layer = .none
            notice = nil
        }
        .task(id: pendingSeek) {
            guard let target = pendingSeek else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await service.seekArchive(toProgrammeOffset: target)
            if !Task.isCancelled { pendingSeek = nil }
        }
        .onChange(of: session.state) { _, state in
            // A retune or reload can bring a fresh audio route; keep the viewer's mute.
            if state == .playing, mute.isMuted, let aether = aetherEngine, aether.volume != 0 { aether.volume = 0 }
            if state == .failed, layer != .guide {
                action = actions.first ?? .guide
                show(.controls)
            } else {
                keepValidAction()
                interaction += 1
            }
        }
        .onChange(of: session.activeArchive) { _, archive in
            pendingSeek = nil
            keepValidAction()
            // A replay that ended, or Return to Live, says so.
            if archive == nil, layer != .guide, session.state != .stopped { show(.banner) }
        }
        .onChange(of: service.channelCatalogRevision) { _, _ in
            // A cached row may predate archive flags. Adopt the refreshed credentials-free
            // capability fields without reopening playback or resetting remote focus.
            guard let latest = service.sportsResolve(channel), latest != channel else { return }
            channel = latest
            if service.archive.canCheckTVListings(for: latest) { loadReplays(for: latest) }
        }
        // The cover stays up across a retune made elsewhere, such as the Sports Hub.
        .onChange(of: service.presentation.activeChannel?.id) { _, _ in
            guard let active = service.presentation.activeChannel, active.id != channel.id,
                  case .presented = service.presentation.phase else { return }
            pendingSeek = nil
            channel = active
            if layer != .guide { show(.banner) }
        }
        .onDisappear {
            // A panel covers the player without closing it.
            if panel != nil, case .presented = service.presentation.phase { return }
            // Scene suspension is owned by the shell, not by a transient cover rebuild.
            if scenePhase != .active, case .presented = service.presentation.phase { return }
            guard let presentedEpoch,
                  service.presentation.shouldStopWhenPlayerDisappears(presentedAt: presentedEpoch) else { return }
            session.stop()
        }
        .fullScreenCover(item: $panel, onDismiss: panelClosed) { panel in
            switch panel {
            case .settings: settings.presentationBackground(.clear)
            case .earlier:
                TVArchiveBrowser(channel: channel, service: service, isReplay: isReplay,
                                 onPlay: { playReplay($0, on: channel) }, onReturnToLive: { service.returnToLive() })
                    .presentationBackground(.clear)
            case .channelBrowser:
                TVPlayerChannelBrowser(current: channel, channels: availableChannels, service: service,
                                       favoriteIDs: Set(service.favoriteChannels.map(\.id))) {
                    tuneFromBrowser($0, alternate: false)
                }
                .presentationBackground(.clear)
            case .alternateFeeds:
                TVPlayerAlternateFeeds(current: channel, channels: availableChannels, service: service) {
                    tuneFromBrowser($0, alternate: true)
                }
                .presentationBackground(.clear)
            }
        }
    }

    @ViewBuilder
    private var settings: some View {
        if let aether = (session.engine as? AetherLiveTVEngine)?.engine {
            TVLivePlayerSettings(channelName: channel.name, engine: aether, failureDetail: session.failureDetail,
                                 isReplay: isReplay, onReload: applyPlaybackOptions)
        }
    }

    private func applyPlaybackOptions() {
        if session.state == .failed { session.retry() } else { session.reloadForNewOptions() }
    }

    private func panelClosed() {
        ownsRemote = true
        interaction += 1
    }

    private func tuneFromBrowser(_ selected: LiveTVChannel, alternate: Bool) -> Bool {
        if selected.id == channel.id, !isReplay { return true }
        let interval = KyroPerformanceDiagnostics.begin("Channel tune", .channelTune)
        defer { KyroPerformanceDiagnostics.end(interval) }
        guard let resolved = service.sportsResolve(selected) else { return false }
        if alternate {
            let now = Date.now
            if let context = service.sportsPlayback.context, let primary = context.match(for: channel.id),
               let match = context.match(for: selected.id),
               KyroSportsStreamMatcher.hasStrictTVEventIdentity(primary, game: context.game, now: now),
               KyroSportsStreamMatcher.hasStrictTVEventIdentity(match, game: context.game, now: now),
               service.sportsPlayback.switchTo(match) {
                channel = resolved
                show(.banner)
                return true
            }
        }
        guard service.playFromPlayerPicker(resolved) else { return false }
        service.sportsPlayback.ordinaryPlaybackStarted()
        channel = resolved
        show(.banner)
        return true
    }

    // MARK: Remote

    private var remoteOwner: some View {
        Button(action: select) {
            Color.clear.contentShape(Rectangle())
        }
        .buttonStyle(TVLivePlayerSurfaceStyle())
        .focused($ownsRemote)
        .focusEffectDisabled()
        .onMoveCommand(perform: move)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint(layer == .guide ? "Select to watch" : "Up or down for channels, select for controls")
        .accessibilityIdentifier("tvLivePlayer")
    }

    private func move(_ direction: MoveCommandDirection) {
        interaction += 1
        switch layer {
        case .none, .banner:
            switch direction {
            case .left where isReplay: skip(-TVLivePlayerAction.skipBackSeconds)
            case .right where isReplay: skip(TVLivePlayerAction.skipForwardSeconds)
            case .left where startOverProgram != nil: rewindFromLive()
            case .left where service.archive.offersTVCatchUp(for: channel):
                action = actions.first { $0 == .pause || $0 == .resume } ?? actions.first ?? .guide
                show(.controls)
            default: openGuide()
            }
        case .controls:
            switch direction {
            case .left: stepAction(-1)
            case .right: stepAction(1)
            default: openGuide()
            }
        case .guide:
            guard var next = surf else { return }
            notice = nil
            switch direction {
            case .up: next.moveRow(by: -1)
            case .down: next.moveRow(by: 1)
            case .left: moveEarlier(&next)
            case .right: next.moveLater(in: listings(at: next.row))
            @unknown default: return
            }
            surf = next
        }
    }

    private func select() {
        switch layer {
        case .none, .banner:
            if service.archive.canCheckTVListings(for: channel) { loadReplays(for: channel) }
            action = actions.first { $0 == .pause || $0 == .resume || $0 == .retry } ?? actions.first ?? .guide
            show(.controls)
        case .controls:
            perform(action)
        case .guide:
            selectInGuide()
        }
    }

    /// The only place the guide changes what is playing.
    private func selectInGuide() {
        guard let surf, channels.indices.contains(surf.row) else { return }
        let selected = channels[surf.row]
        if surf.isInPast {
            guard let program = surf.selected(in: listings(at: surf.row)) else { return }
            playReplay(program, on: selected)
        } else if selected.id != channel.id {
            _ = tuneFromBrowser(selected, alternate: false)
        } else {
            if isReplay { service.returnToLive() }
            show(.banner)
        }
    }

    private func back() {
        if layer.closesOnBack {
            layer = .none
            notice = nil
        } else {
            restoreVolume()
            // Opened from the Guide page's preview: close back into it, still playing.
            if service.presentation.returnToPreview() { return }
            session.stop()
            dismiss()
        }
    }

    /// Mute belongs to this player. Closing it gives the engine its sound back, so the next channel
    /// opened anywhere is not silent.
    private func restoreVolume() {
        guard mute.isMuted, let aether = aetherEngine else { return }
        aether.volume = mute.toggle(currentVolume: aether.volume)
    }

    private func toggleMute() {
        guard let aether = aetherEngine else { return }
        aether.volume = mute.toggle(currentVolume: aether.volume)
        action = mute.isMuted ? .unmute : .mute
        KyroLifecycleJournal.record("livetv", "player_mute", mute.isMuted ? "on" : "off")
    }

    private func playPreviousChannel() {
        guard let previous = previousChannel else {
            notice = "No previous channel yet."
            return
        }
        if tuneFromBrowser(previous, alternate: false) {
            action = .previousChannel
            show(.controls)
        } else {
            notice = "\(previous.name) is no longer available."
        }
    }

    private func show(_ next: TVLivePlayerLayer) {
        layer = next
        interaction += 1
    }

    private func openGuide() {
        let category = availableChannels.filter { $0.category == channel.category }
        channels = category.isEmpty ? availableChannels : category
        guard !channels.isEmpty else { return }
        surf = TVChannelSurf(channelCount: channels.count,
                             row: channels.firstIndex { $0.id == channel.id } ?? 0, now: .now)
        notice = nil
        show(.guide)
    }

    // MARK: Catch-up

    private func replayRules(for channel: LiveTVChannel) -> TVReplayRules {
        TVReplayRules(support: service.archive.tvArchiveSupport(for: channel),
                      panelZoneKnown: service.archive.panelZone(for: channel) != nil,
                      archived: service.archive.tvArchiveFlags(for: channel))
    }

    /// The program on now, when its channel can play it from the start.
    private var startOverProgram: EPGProgram? {
        let now = Date.now
        let rules = replayRules(for: channel)
        guard !isReplay, rules.isOffered else { return nil }
        return rules.currentProgramme(panel: replays.programs[channel.id] ?? [], guide: currentTVGuide(at: now), now: now)
    }

    private func currentTVGuide(at now: Date) -> [EPGProgram] {
        // Do not let a stale full guide hide the short panel guide that the banner already uses.
        service.programPair(for: channel, at: now).current.map {
            [EPGProgram(channelID: $0.channelID, start: $0.startsAt, end: $0.endsAt,
                        title: $0.title, summary: $0.summary)]
        } ?? []
    }

    private var catchUpNotice: String? {
        guard layer == .controls, !isReplay, startOverProgram == nil else { return nil }
        if replays.loading.contains(channel.id) { return "Checking provider catch-up…" }
        guard service.archive.canCheckTVListings(for: channel) else {
            return channel.archive?.source == .m3u ? "Catch-up for this playlist isn’t supported." : nil
        }
        if replays.failed.contains(channel.id) { return "The provider’s catch-up listings aren’t available." }
        guard service.archive.offersTVCatchUp(for: channel) else { return "The provider hasn’t listed catch-up for this channel." }
        if service.archive.panelZone(for: channel) == nil { return "Catch-up unavailable: provider time zone unknown." }
        let now = Date.now
        let program = ((replays.programs[channel.id] ?? []) + currentTVGuide(at: now))
            .first { $0.start <= now && now < $0.end }
        guard let program else { return "Catch-up unavailable: no current program in the guide." }
        return replayRules(for: channel).availability(program, now: now).reason
            ?? "Start from Beginning isn’t available yet."
    }

    private func rewindFromLive() {
        let now = Date.now
        guard actions.contains(.rewindLive), let programme = startOverProgram else { return }
        let target = max(0, now.timeIntervalSince(programme.start) - TVLivePlayerAction.skipForwardSeconds)
        notice = playReplay(replayRules(for: channel).entry(for: programme, now: now), on: channel, startingAt: target)
    }

    /// The panel's own listings reach further back than the guide, so they load the first time the
    /// viewer looks back on a channel.
    private func moveEarlier(_ next: inout TVChannelSurf) {
        let selected = channels[next.row]
        let earliest = replayRules(for: selected).earliest(now: next.openedAt)
        if service.archive.canCheckTVListings(for: selected) { loadReplays(for: selected) }
        next.moveEarlier(in: listings(at: next.row), earliest: earliest)
    }

    private func loadReplays(for channel: LiveTVChannel) {
        guard replays.isStale(channel.id, now: .now), replays.loading.insert(channel.id).inserted else { return }
        Task {
            let result = await service.archive.listings(for: channel, support: channel.archive)
            replays.store(result, for: channel.id)
        }
    }

    private func playReplay(_ program: EPGProgram, on selected: LiveTVChannel) {
        notice = playReplay(replayRules(for: selected).entry(for: program, now: .now), on: selected)
    }

    /// Why the program could not start, or nil once it has.
    private func playReplay(_ entry: LiveTVProgrammeTimeline.Entry, on selected: LiveTVChannel,
                            startingAt offset: TimeInterval = 0) -> String? {
        guard entry.isPlayable else { return entry.availability.reason ?? "This program can’t be replayed." }
        guard service.playFromArchive(entry, on: selected, startingAt: offset) else {
            return "Your provider isn’t answering replay requests right now."
        }
        channel = selected
        notice = nil
        show(.banner)
        return nil
    }

    /// Several presses become one move, so the provider gets one request.
    private func skip(_ seconds: TimeInterval) {
        guard let position = replayPosition(at: .now) else { return }
        pendingSeek = position.clampedTarget((pendingSeek ?? position.programmeOffset) + seconds)
        if layer == .none { show(.banner) }
    }

    private func replayPosition(at now: Date) -> LiveTVPlaybackPosition? {
        session.activeArchive.map { .archive($0, enginePosition: session.playbackPosition, now: now) }
    }

    // MARK: Controls

    private var actions: [TVLivePlayerAction] {
        let hasPicture = session.state == .playing || session.state == .paused || session.state == .buffering
        return TVLivePlayerAction.available(
            state: session.state, canRetry: session.canRetry, isFavorite: service.isFavorite(channel),
            hasPicture: hasPicture, isReplay: isReplay, canStartOver: startOverProgram != nil,
            hasCatchUp: service.archive.offersTVCatchUp(for: channel), hasFeedBrowser: true,
            hasPrevious: previousChannel != nil, isMuted: mute.isMuted)
    }

    private func keepValidAction() {
        let actions = actions
        if !actions.contains(action) { action = actions.first ?? .guide }
    }

    private func stepAction(_ offset: Int) {
        let actions = actions
        let index = actions.firstIndex(of: action) ?? 0
        action = actions[min(max(index + offset, 0), actions.count - 1)]
    }

    private func perform(_ action: TVLivePlayerAction) {
        interaction += 1
        switch action {
        case .retry: session.retry()
        case .pause, .resume: session.togglePlayback()
        case .rewindLive: rewindFromLive()
        case .skipBack: skip(-TVLivePlayerAction.skipBackSeconds)
        case .skipForward: skip(TVLivePlayerAction.skipForwardSeconds)
        case .returnToLive: pendingSeek = nil; service.returnToLive()
        case .startOver: if let program = startOverProgram { playReplay(program, on: channel) }
        case .earlier: panel = .earlier
        case .guide: openGuide()
        case .channelBrowser: panel = .channelBrowser
        case .alternateFeeds: panel = .alternateFeeds
        case .previousChannel: playPreviousChannel()
        case .mute, .unmute: toggleMute()
        case .favorite, .unfavorite:
            service.toggleFavorite(channel)
            self.action = service.isFavorite(channel) ? .unfavorite : .favorite
        case .options: if session.engine is AetherLiveTVEngine { panel = .settings }
        }
    }

    private var spokenLabel: String {
        switch layer {
        case .controls: return caption(for: action)
        case .guide:
            guard let surf, channels.indices.contains(surf.row) else { return channel.name }
            let program = surf.selected(in: listings(at: surf.row))
            return [channels[surf.row].name, program?.title].compactMap(\.self).joined(separator: ", ")
        case .none, .banner: return session.activeArchive?.programmeTitle ?? channel.name
        }
    }

    /// Earlier programs come from the panel's archive listing once it has loaded, and otherwise from
    /// the guide. Channels without catch-up list nothing before now.
    private func listings(at row: Int) -> [EPGProgram] {
        guard let surf, channels.indices.contains(row) else { return [] }
        let channel = channels[row]
        let end = surf.openedAt.addingTimeInterval(TVChannelSurf.horizon)
        guard let earliest = replayRules(for: channel).earliest(now: surf.openedAt) else {
            return service.guidePrograms(for: channel, overlapping: DateInterval(start: surf.openedAt, end: end))
        }
        let guide = service.guidePrograms(for: channel, overlapping: DateInterval(start: earliest, end: end))
        guard let archived = replays.programs[channel.id], !archived.isEmpty else { return guide }
        let visible = archived.filter { $0.end > earliest && $0.start < end }
        return (TVReplayRules.uncoveredGuide(guide, behind: visible) + visible).sorted { $0.start < $1.start }
    }

    // MARK: Overlays

    /// The frame is what keeps the banner at the bottom: without it the stack is only as tall as the
    /// banner and is centered on the picture.
    private var overlays: some View {
        ZStack(alignment: .bottom) {
            status.opacity(layer == .guide ? 0 : 1).frame(maxWidth: .infinity, maxHeight: .infinity)
            switch layer {
            case .none:
                EmptyView()
            case .banner, .controls:
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    TVLivePlayerChrome(channel: channel, program: service.programPair(for: channel),
                                       archive: session.activeArchive, position: replayPosition(at: context.date),
                                       pendingSeek: pendingSeek, notice: notice ?? catchUpNotice,
                                       actions: layer == .controls ? actions : [], selected: action,
                                       hasCatchUp: service.archive.offersTVCatchUp(for: channel),
                                       chips: layer == .controls ? streamChips : [],
                                       score: layer == .controls ? streamScore : nil, caption: caption(for:))
                }
                .transition(.opacity)
            case .guide:
                if let surf {
                    TVChannelGuideOverlay(surf: surf, channels: channels, playingID: channel.id,
                                         isReplaying: isReplay, notice: notice, service: service,
                                         listings: listings(at:), rules: replayRules(for:),
                                         isLoadingReplays: { replays.loading.contains($0) })
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    /// Experimental 9: the playing stream's score from the same local summary as Sports and
    /// Alternate Feeds. Re-read when a play's measurement lands (`smartStreamRevision`). A replay
    /// is never sampled, so it shows no score.
    private var streamScore: TVSmartStreamSelection.Summary? {
        _ = service.smartStreamRevision
        guard !isReplay else { return nil }
        return service.tvStreamSummaries(for: [channel])[channel.id]
    }

    /// Facts the engine reports for this stream, never estimates.
    private var streamChips: [String] {
        guard let aether = aetherEngine, session.state == .playing || session.state == .paused else { return [] }
        return TVLiveStreamFacts(engine: aether, route: TVLiveStreamFacts.route(of: aether), telemetry: nil).chips
    }

    private func caption(for action: TVLivePlayerAction) -> String {
        action == .previousChannel ? TVLiveChannelHistory.label(previousName: previousChannel?.name) : action.title
    }

    @ViewBuilder
    private var status: some View {
        switch session.state {
        case .connecting, .buffering:
            ProgressView().controlSize(.large).tint(.white)
                .accessibilityLabel(session.state == .connecting ? "Connecting" : "Buffering")
        case .failed:
            TVLivePlayerFailureCard(
                title: session.activeArchive.map { "\($0.programmeTitle) can’t be replayed" }
                    ?? "\(channel.name) isn’t playing",
                message: isReplay ? "The provider lists this program, but its recording didn’t start."
                    : session.errorMessage ?? LiveTVPlaybackFailure.unknown.message)
        case .playing, .paused, .stopped:
            EmptyView()
        }
    }
}

/// Earlier programs the provider listed, per channel, kept while the player is open.
@MainActor private struct TVReplayListings {
    var programs: [String: [EPGProgram]] = [:]
    var loading = Set<String>()
    var failed = Set<String>()
    var nextLoad: [String: Date] = [:]

    func isStale(_ channelID: String, now: Date) -> Bool { (nextLoad[channelID] ?? .distantPast) <= now }

    mutating func store(_ result: LiveTVArchiveCenter.ListingResult?, for channelID: String) {
        loading.remove(channelID)
        // A failed request may be repeated on the next press; the center spaces the retries.
        guard let result else { return }
        nextLoad[channelID] = result.fetchedAt.addingTimeInterval(
            result.failed ? LiveTVArchiveCenter.failedListingFreshness : LiveTVArchiveCenter.listingFreshness)
        if result.failed { failed.insert(channelID); return }
        failed.remove(channelID)
        programs[channelID] = result.listings.map(\.program)
    }
}

/// Draws nothing: the overlays show what the remote is on.
private struct TVLivePlayerSurfaceStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}
#endif
