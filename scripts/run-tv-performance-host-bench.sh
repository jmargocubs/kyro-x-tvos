#!/bin/bash
# Build 14 host micro-benchmark for tvOS formatter hot paths. Mac host only; no simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-tv-perf.XXXXXX)"
APP=iosApp/iosApp
xcrun swiftc -D KYRO_STANDALONE_TESTS -D KYRO_TV_GUIDE_HOST_CHECKS -parse-as-library -O -o "$OUTPUT/bench" \
  iosApp/Tests/KyroTVPerformanceHostBench.swift "$APP"/Kyro/Radio/*.swift "$APP"/tvOS/LiveTV/TVLiveGuideLogic.swift "$APP"/LiveTV/LiveTVCatalogLookup.swift
"$OUTPUT/bench"
