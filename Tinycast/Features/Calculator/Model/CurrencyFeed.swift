import Foundation

/// Decodes the rate feed into a snapshot. Pure, so the harness covers it; the store does the IO.
enum CurrencyFeed {
    /// The feed answers in euros unless asked, so the request and the decoding share this.
    static let base = "USD"

    /// One `base` costs this much of `quote`, coins and metals included.
    private struct Row: Decodable {
        let base: String
        let quote: String
        let rate: Double
    }

    static func snapshot(from data: Data, now: Date) throws -> CurrencyRates {
        var rates: [String: Double] = [:]
        for row in try JSONDecoder().decode([Row].self, from: data)
        where row.base == base && row.rate > 0 && row.rate.isFinite {
            rates[row.quote] = row.rate
        }
        rates[base] = 1
        // Throwing keeps the last snapshot in use; a table pricing only its own base is no table.
        guard rates.count > 1 else { throw URLError(.cannotParseResponse) }
        return CurrencyRates(base: base, rates: rates, fetchedAt: now)
    }
}
