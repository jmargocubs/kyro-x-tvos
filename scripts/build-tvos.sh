#!/bin/bash
# Build the Apple TV app and Top Shelf from a clean checkout. No signing or simulator.
set -euo pipefail
cd "$(dirname "$0")/../iosApp"
xcodegen generate
command=(xcodebuild build -project Silo.xcodeproj -scheme SiloTV -configuration Release)
if [[ ${KYRO_LOCAL_ENGINE:-0} != 1 ]]; then
  command+=(-onlyUsePackageVersionsFromResolvedFile)
fi
"${command[@]}" -destination 'generic/platform=tvOS' -jobs 2 \
  ARCHS=arm64 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= \
  SILO_TV_BUNDLE_ID=com.cubbiestream.kyro.tvos.marquee \
  SILO_TOPSHELF_BUNDLE_ID=com.cubbiestream.kyro.tvos.marquee.topshelf \
  'SILO_TV_DISPLAY_NAME=Kyro X' KYRO_TV_EDITION=marquee-tv SILO_TV_URL_SCHEME=kyro-marquee-tv \
  SILO_TV_KEYCHAIN_GROUP=com.cubbiestream.kyro.tvos.marquee.shared \
  "SILO_TV_ENTITLEMENTS=$PWD/Signing/MarqueeTV.entitlements" \
  "SILO_TOPSHELF_ENTITLEMENTS=$PWD/Signing/MarqueeTV.entitlements" \
  SILO_USER_INDEPENDENT_KEYCHAIN=NO "$@"
