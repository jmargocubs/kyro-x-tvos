#!/bin/bash
# Verify that a local, modified AetherEngine links into the real tvOS app.
# Requires an idle Xcode build slot, XcodeGen, yq, and package network access.
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
mkdir "$scratch/app"
git archive HEAD | tar -x -C "$scratch/app"
engine=$scratch/AetherEngine
lock=$scratch/app/iosApp/Silo.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
pin=$(jq -er '.pins[] | select(.identity == "aetherengine").state.revision' "$lock")
immutable_pins() { jq -cS '[.pins[] | select(.identity != "aetherengine")] | sort_by(.identity)' "$lock"; }
before=$(immutable_pins)
git init -q "$engine"
git -C "$engine" fetch --depth 1 https://github.com/Silo-Server/AetherEngine "$pin"
git -C "$engine" checkout --detach FETCH_HEAD
test "$(git -C "$engine" rev-parse HEAD)" = "$pin"
printf '%s\n' '@_cdecl("kyro_public_relink_probe") public func kyroPublicRelinkProbe() -> Int32 { 31415 }' \
  > "$engine/Sources/AetherEngine/KyroPublicRelinkProbe.swift"
# Xcode, not the shell, expands the inherited build setting.
# shellcheck disable=SC2016
yq -i 'del(.packages.AetherEngine.revision, .packages.AetherEngine.url)
  | .packages.AetherEngine.path = "../../AetherEngine"
  | .targets.SiloTV.settings.base.OTHER_LDFLAGS = "$(inherited) -Wl,-u,_kyro_public_relink_probe"' \
  "$scratch/app/iosApp/project.yml"
KYRO_LOCAL_ENGINE=1 bash "$scratch/app/scripts/build-tvos.sh" "CONFIGURATION_BUILD_DIR=$scratch/products"
test "$before" = "$(immutable_pins)"
xcrun nm -gU "$scratch/products/SiloTV.app/SiloTV" | awk '
  $NF == "_kyro_public_relink_probe" { found=1 }
  END { exit !found }
'
echo "Verified replacement AetherEngine symbol in $scratch/products/SiloTV.app/SiloTV"
