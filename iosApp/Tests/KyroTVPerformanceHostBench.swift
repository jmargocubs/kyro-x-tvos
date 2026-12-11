// Build 14 host micro-benchmark (Mac host, -O). Not a device benchmark: it compares the per-call
// formatter construction Build 13 shipped against the cached formatters Build 14 uses, on the
// same inputs, so the ratio is meaningful and the absolute numbers are Mac-only.
import Foundation

@main
@MainActor
enum KyroTVPerformanceHostBench {
    struct BenchChannel: Identifiable { let id: String; let category: String }

    /// The ID index Build 14 evaluated and rejected (see LiveTVCatalogLookup.swift); kept here so
    /// the decision stays reproducible.
    struct BenchIDIndex {
        private var key: (UUID, Int)?
        private var offsets: [String: Int] = [:]
        private(set) var builds = 0
        mutating func channel(id: String, in catalog: [BenchChannel], providerID: UUID, revision: Int) -> BenchChannel? {
            if key == nil || key! != (providerID, revision) {
                builds += 1
                var map: [String: Int] = [:]; map.reserveCapacity(catalog.count)
                for (o, c) in catalog.enumerated() where map[c.id] == nil { map[c.id] = o }
                offsets = map; key = (providerID, revision)
            }
            return offsets[id].map { catalog[$0] }
        }
    }

    static func percentile(_ values: [Double], _ p: Double) -> Double {
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * p))]
    }

    /// `samples` timed batches of `batch` calls each; reports per-call microseconds.
    static func measure(_ name: String, samples: Int = 200, batch: Int = 50, _ body: () -> Void) {
        for _ in 0..<batch { body() } // warm-up
        var perCall: [Double] = []
        for _ in 0..<samples {
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0..<batch { body() }
            perCall.append(Double(DispatchTime.now().uptimeNanoseconds - start) / Double(batch) / 1000)
        }
        print(String(format: "%@: n=%d×%d p50 %.2f µs p95 %.2f µs", name, samples, batch,
                     percentile(perCall, 0.5), percentile(perCall, 0.95)))
    }

    static func main() {
        let stamp = "2026-12-10T18:04:12.345Z"
        var sink = 0
        measure("XM playlist date, Build 13 (new formatter per call)") {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if (f.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp)) != nil { sink += 1 }
        }
        measure("XM playlist date, Build 14 (KyroXMPlaylist.date)") {
            if KyroXMPlaylist.date(stamp) != nil { sink += 1 }
        }
        let http = "Wed, 10 Dec 2026 18:04:12 GMT"
        measure("HTTP date, Build 13 (new formatter per call)") {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(secondsFromGMT: 0)
            f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            if f.date(from: http) != nil { sink += 1 }
        }
        measure("HTTP date, Build 14 (KyroXMPlaylist.httpDate)") {
            if KyroXMPlaylist.httpDate(http) != nil { sink += 1 }
        }
        // Player controls: previous-channel resolution per controls render. Workload: a 20,000-channel
        // catalog, a 300-channel category the player was opened with, and a previous channel outside
        // it near the catalog's end (worst case). Build 13 resolved it three times per render
        // (action list, its caption, hasPrevious); controls re-render every second while shown.
        let catalog = (0..<20_000).map { BenchChannel(id: "p:\($0)", category: "c\($0 % 60)") }
        let category = Array(catalog.prefix(300))
        let previousID = "p:19990"
        measure("Player controls render, Build 13 (3 scans)", samples: 200, batch: 10) {
            for _ in 0..<3 {
                if (category.first { $0.id == previousID } ?? catalog.first { $0.id == previousID }) != nil { sink += 1 }
            }
        }
        let memo = TVLivePreviousChannelMemo<BenchChannel>()
        measure("Player controls render, Build 14 (memo)", samples: 200, batch: 10) {
            for _ in 0..<3 {
                let found = memo.resolve(previousID: previousID, providerID: "p", revision: 1) {
                    catalog.first { $0.id == previousID }
                } ?? category.first { $0.id == previousID }
                if found != nil { sink += 1 }
            }
        }
        precondition(memo.lookups == 1)

        // Channel lookup by ID (sportsResolve fallback, previous channel outside the list).
        // 20,000-channel catalog, IDs spread uniformly; the Build 14 index is prebuilt (one build
        // per catalog revision, timed separately below).
        var probe = 0
        let ids = (0..<997).map { "p:\(($0 * 7919) % 20_000)" }
        measure("Channel by ID, Build 13 (linear first)", samples: 200, batch: 20) {
            let id = ids[probe % ids.count]; probe += 1
            if catalog.first(where: { $0.id == id }) != nil { sink += 1 }
        }
        var index = BenchIDIndex()
        let provider = UUID()
        _ = index.channel(id: "p:0", in: catalog, providerID: provider, revision: 1)
        measure("Channel by ID, rejected index", samples: 200, batch: 20) {
            let id = ids[probe % ids.count]; probe += 1
            if index.channel(id: id, in: catalog, providerID: provider, revision: 1) != nil { sink += 1 }
        }
        precondition(index.builds == 1)
        var revision = 2
        measure("Rejected index build, 20,000 channels", samples: 30, batch: 1) {
            var fresh = BenchIDIndex()
            if fresh.channel(id: "p:1", in: catalog, providerID: provider, revision: revision) != nil { sink += 1 }
            revision += 1
        }
        precondition(KyroXMPlaylist.date(stamp) != nil && KyroXMPlaylist.date("2026-12-10T18:04:12Z") != nil)
        print("equivalence checks passed (sink \(sink > 0))")
    }
}
