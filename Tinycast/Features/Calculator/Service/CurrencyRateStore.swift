import Foundation

/// The cacheless exchange-rate fetcher. See docs/features/calculator.md#exchange-rates.
@MainActor
@Observable
final class CurrencyRateStore {
    private nonisolated static let endpoint = URL(
        string: "https://api.frankfurter.dev/v2/rates?base=\(CurrencyFeed.base)")!
    /// Daily, measured from `fetchedAt`, so relaunching never re-fetches a snapshot still fresh.
    private static let refreshInterval: TimeInterval = 24 * 3600
    /// Shorter retry, so a machine offline at launch picks rates up soon after it reconnects.
    private static let retryInterval: TimeInterval = 30 * 60

    /// The newest snapshot, nil until the first one lands.
    private(set) var rates: CurrencyRates?

    private let fileURL: URL
    @ObservationIgnored private var pump: Task<Void, Never>?

    init() {
        fileURL = AppPaths.caches().appendingPathComponent("currency-rates.json")
        guard let data = try? Data(contentsOf: fileURL),
            let cached = try? JSONDecoder().decode(CurrencyRates.self, from: data)
        else { return }
        rates = cached
    }

    func start() {
        // Replace rather than bail: an exited loop leaves a non-nil task that would block restart.
        pump?.cancel()
        pump = Task { [weak self] in
            while !Task.isCancelled, let self {
                // Clamped, so a future-stamped snapshot can't park the loop past one interval.
                let age = max(0, self.rates.map { Date().timeIntervalSince($0.fetchedAt) } ?? .infinity)
                guard age >= Self.refreshInterval else {
                    try? await Task.sleep(for: .seconds(Self.refreshInterval - age))
                    continue
                }
                let ok = await self.fetchAndStore()
                try? await Task.sleep(for: .seconds(ok ? Self.refreshInterval : Self.retryInterval))
            }
        }
    }

    private func fetchAndStore() async -> Bool {
        guard let snapshot = await Self.fetch() else { return false }
        rates = snapshot
        try? JSONEncoder().encode(snapshot).write(to: fileURL, options: .atomic)
        return true
    }

    /// Cacheless, never `URLSession.shared`, so the snapshot on disk stays the only copy.
    private nonisolated static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpShouldSetCookies = false
        // The defaults name the app, the OS build and the user's languages.
        config.httpAdditionalHeaders = ["User-Agent": "CurrencyRates", "Accept-Language": "en"]
        return URLSession(configuration: config)
    }()

    /// Off-main via `URLSession`; only the plain-value `CurrencyRates` crosses back.
    private nonisolated static func fetch() async -> CurrencyRates? {
        let request = URLRequest(url: endpoint, timeoutInterval: 20)
        guard let (data, response) = try? await session.data(for: request),
            let http = response as? HTTPURLResponse, http.statusCode == 200
        else { return nil }
        return try? CurrencyFeed.snapshot(from: data, now: Date())
    }
}
