# Kyro X for Apple TV

Kyro X is a tvOS client derived from [Silo Apple](https://github.com/Silo-Server/silo-apple). It includes Silo library playback, Live TV and catch-up where providers support it, Sports Hub, Radio, and Top Shelf. It does not include content or provider accounts.

This is the public **tvOS** source repository. Shared Apple code remains where the tvOS target needs it; the Xcode project exposes only Apple TV targets. [SOURCE.json](SOURCE.json) identifies the reviewed revision and binary release behind each snapshot. Release snapshots are new public commits, not imports of private development history.

## Build

Install Xcode with the tvOS SDK and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Build 14 baseline used Xcode 27.1. From a clone:

```sh
bash scripts/build-tvos.sh
bash scripts/run-marquee-radio-social-host-checks.sh
bash scripts/run-sports-broadcast-ranking-host-checks.sh
```

This builds an unsigned arm64 app, not an installable IPA. A clean clone can build without credentials or a Silo server. To use the app with your server and provider, supply your own configuration on Apple TV.

## Releases and corresponding source

[Nullsign source](https://jmargocubs.github.io/feather-apps/source.json) is the preferred installation channel. [Kyro X releases](https://github.com/jmargocubs/Kyro/releases) also provide direct IPAs and exact-build source archives; choose the tvOS release. This source repository does not republish IPAs.

To prepare a rebuild bundle from this public snapshot with the pinned packages, native subtitle sources and rebuild instructions:

```sh
python3.12 scripts/ci/package-release-source.py dist
```

See [Rebuild and relink](scripts/ci/REBUILD-SOURCE.md) for replacement dependencies, and use the linked release archive when you need the exact source conveyed with a specific IPA. Public snapshot validation runs without any private-repository connection or signing credentials.

To test replacement-library linking, run `bash scripts/check-tvos-relink.sh` with `yq` installed. This builds from a temporary copy against a modified local AetherEngine, then checks for the replacement symbol in the linked arm64 app. The native subtitle-library rebuild is a separate recipe in the linked guide.

The maintained tvOS package pins are in the checked-in `Package.resolved`. The current tvOS AetherEngine pin is [`c74ec2f`](https://github.com/Silo-Server/AetherEngine/tree/c74ec2f224f0e6a356b1f9ea4b74f1da5063e83d). Where the inherited shared notices describe a different Silo engine revision, the tvOS package lock and release archive's revisions manifest take precedence for exact-build provenance.

## Licenses and attribution

Kyro X retains [Silo's AGPL-3.0 license](LICENSE) and [App Store exception](APPSTORE-EXCEPTION.md). See [third-party notices](THIRD_PARTY_NOTICES.md), [license texts](iosApp/Resources/OpenSourceLicenses/), [brand provenance](iosApp/iosApp/ThirdPartyLogos.xcassets/README.md), and [trademark notices](TRADEMARK.md). Third-party marks are not licensed under the AGPL.

See the [roadmap](ROADMAP.md) for current work and limits. Sanitize any issue reports or logs before sharing them.
