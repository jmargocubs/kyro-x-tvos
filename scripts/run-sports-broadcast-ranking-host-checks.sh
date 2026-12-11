#!/bin/bash
# Sports Hub broadcast ranking: event accuracy, listed vs measured quality, preferences and duplicates.
# Exercises the real tvOS identity gate and the ported ranking, without a simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-sports-ranking.XXXXXX)"
trap 'rm -f "$OUTPUT/LiveTVModels.swift" "$OUTPUT/ArchivePolicy.swift" "$OUTPUT/TransportControl.swift" "$OUTPUT/ranking"; rmdir "$OUTPUT"' EXIT
LIVE=iosApp/iosApp/LiveTV
SPORTS=iosApp/iosApp/Kyro/Sports
# LiveTVModels.swift without the AetherEngine-bound playback controller and session.
awk '
  /^\/\/\/ Live TV playback policy over AetherEngine/ { skip = 1; found++ }
  /^\/\/\/ Auto-hiding player controls\./ { skip = 0; found++ }
  !skip { print }
  END { if (found != 2) { print "trim markers missing" > "/dev/stderr"; exit 1 } }
' "$LIVE/LiveTVModels.swift" > "$OUTPUT/LiveTVModels.swift"
awk '/^\/\/ MARK: Service orchestration/ { exit } { print }' "$LIVE/Archive/LiveTVArchivePlayback.swift" > "$OUTPUT/ArchivePolicy.swift"
awk '/^enum LiveTVTransportControl/ { keep = 1 } keep { print } keep && /^}/ { exit }' \
  "$LIVE/LiveTVInlinePlayerChrome.swift" > "$OUTPUT/TransportControl.swift"
EXTRA=()
for file in "$LIVE"/Archive/LiveTV{ArchiveModels,ProgrammeTimeline}.swift "$LIVE"/LiveTVEventChannel.swift \
            iosApp/iosApp/Shared/{AppEdition,AetherAudioSessionOwnership,KyroLifecycleJournal}.swift; do
  [[ -f $file ]] && EXTRA+=("$file")
done
xcrun swiftc -D KYRO_SMART_STREAM_HOST_CHECKS -D KYRO_STANDALONE_TESTS -D KYRO_SPORTS_RANKING_HOST_TESTS -D KYRO_CHANNEL_HOST_TESTS \
  -parse-as-library -Onone -o "$OUTPUT/ranking" \
  iosApp/Tests/KyroSportsBroadcastRankingHostChecks.swift \
  iosApp/Tests/KyroTVSportsIdentityCorpus.swift \
  "$OUTPUT/LiveTVModels.swift" "$OUTPUT/ArchivePolicy.swift" "$OUTPUT/TransportControl.swift" "${EXTRA[@]}" \
  "$LIVE"/EPG/*.swift "$LIVE"/LiveTVChannelSnapshot.swift \
  iosApp/iosApp/tvOS/LiveTV/{TVSmartStreamSelection,TVChannelSurf}.swift \
  iosApp/iosApp/tvOS/Sports/{TVSportsIntelligenceEngine,TVSportsExtendedSchedule}.swift \
  "$SPORTS"/Playback/KyroSports{PlaybackCoordinator,StreamPresentation}.swift \
  "$SPORTS"/Matching/KyroSports{StreamMatcher,ChannelIndex,BroadcastRanking}.swift \
  "$SPORTS"/Models/KyroSports{Models,DateBrowsing}.swift \
  "$SPORTS"/Providers/KyroSportsProvider.swift "$SPORTS"/LiveNow/KyroSportsLiveNow.swift
"$OUTPUT/ranking"
