import Foundation

struct RateTable: Codable {
    let result: String
    let base_code: String
    let time_last_update_unix: TimeInterval
    let time_next_update_unix: TimeInterval
    let rates: [String: Double]
    var updated: Date { Date(timeIntervalSince1970: time_last_update_unix) }
    var next: Date { Date(timeIntervalSince1970: time_next_update_unix) }
    var valid: Bool {
        result == "success" && base_code == "INR" && time_last_update_unix > 0 &&
        next > updated && rates["INR"] == 1 && (rates["USD"] ?? 0) > 0 &&
        rates.values.allSatisfy { $0.isFinite && $0 > 0 }
    }
    func quote(from: String, to: String) -> Double? {
        guard let source = rates[from], let target = rates[to], source > 0 else { return nil }
        return target / source
    }
}

struct RateSnapshot: Codable {
    let table: RateTable
    let saved: Date
}

enum ExchangeError: Error { case limited(Date), invalid }

struct Exchange {
    let defaults: UserDefaults
    let session: URLSession
    init(defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.defaults = defaults
        self.session = session
    }
    var cached: RateSnapshot? {
        guard let data = defaults.data(forKey: "rates.v1"),
              let item = try? JSONDecoder().decode(RateSnapshot.self, from: data),
              item.table.valid else { return nil }
        return item
    }
    func fetch(now: Date = Date()) async throws -> RateSnapshot {
        if let retry = defaults.object(forKey: "retry") as? Date, retry > now {
            throw ExchangeError.limited(retry)
        }
        if let saved = cached, now < saved.table.next || now.timeIntervalSince(saved.saved) < 3600 { return saved }
        let url = URL(string: "https://open.er-api.com/v6/latest/INR")!
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ExchangeError.invalid }
        if http.statusCode == 429 {
            let wait = TimeInterval(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 1200
            let retry = now.addingTimeInterval(max(1200, wait))
            defaults.set(retry, forKey: "retry")
            throw ExchangeError.limited(retry)
        }
        guard http.statusCode == 200 else { throw ExchangeError.invalid }
        let table = try JSONDecoder().decode(RateTable.self, from: data)
        guard table.valid, table.updated >= (cached?.table.updated ?? .distantPast) else { throw ExchangeError.invalid }
        let snapshot = RateSnapshot(table: table, saved: now)
        defaults.set(try JSONEncoder().encode(snapshot), forKey: "rates.v1")
        defaults.removeObject(forKey: "retry")
        return snapshot
    }
}
