import Foundation

// Build 14 measured a channel ID → offset index here and removed it: building it for 20,000
// channels took 1.2–5.5 ms on the main actor (Mac host p50, two implementations) against ~23 µs for one
// linear lookup; the remaining lookups run once per tune, so it never paid for itself.

/// Build 14: decoded provider sources, read from the keychain once per provider.
struct LiveTVProviderSourceCache<Source> {
    private var sources: [UUID: Source] = [:]
    private(set) var loads = 0

    mutating func source(for providerID: UUID, load: () -> Source?) -> Source? {
        if let cached = sources[providerID] { return cached }
        loads += 1
        guard let loaded = load() else { return nil }
        sources[providerID] = loaded
        return loaded
    }

    mutating func remove(_ providerID: UUID) { sources[providerID] = nil }
}

// Build 14 also measured pruning launch recents by scanning for only the wanted IDs instead of
// building a set of every catalog ID: 1.6 ms versus 0.9 ms p50 for 20,000 channels (Mac host),
// so `pruneRecentHistory` keeps the set.
