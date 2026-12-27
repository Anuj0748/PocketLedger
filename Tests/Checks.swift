import Foundation
import SwiftData

// URLProtocol keeps all exchange tests deterministic and offline.
final class Stub: URLProtocol {
    static var code = 200
    static var payload = Data()
    static var requests = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests += 1
        if Self.code == -1 {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.payload)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main struct Checks {
    @MainActor static func main() async throws {
        for input in ["", "0", "0.00", "-1", "1e3", "2.125", "1,2,3", "9999999999"] {
            precondition(Ledger.parse(input) == nil)
        }
        for value: Int64 in [1, 9, 10, 99, 100, 12345, 99999999999] {
            precondition(Ledger.parse(Ledger.input(value)) == value)
        }
        print("PASS  Amount validation and paise round trips")
        let cal = Ledger.calendar
        let start = cal.date(from: DateComponents(year: 2024, month: 2, day: 1))!
        let end = cal.date(byAdding: .month, value: 1, to: start)!
        let sample = [start.addingTimeInterval(-1), start, end.addingTimeInterval(-1), end].map {
            Expense(amount: 250, category: "Food", note: "Snack", date: $0)
        }
        let included = Ledger.entries(sample, in: start)
        precondition(included.count == 2 && Ledger.totals(included)["Food"] == 500)
        precondition(Ledger.key(start) != Ledger.key(end))
        let budget = Budget(category: "Food", limit: 100001, threshold: 80, alerts: true)
        precondition(!Ledger.reached(80000, budget) && Ledger.reached(80001, budget))
        print("PASS  Leap-month boundaries, totals and threshold rounding")

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = ModelConfiguration(url: directory.appendingPathComponent("check.store"), cloudKitDatabase: .none)
        do {
            let db = try ModelContainer(for: Expense.self, Budget.self, configurations: config)
            let ctx = db.mainContext
            budget.notifiedMonth = Ledger.key(start)
            precondition(!Ledger.shouldNotify(budget, spending: 91000, month: Ledger.key(start)))
            precondition(Ledger.shouldNotify(budget, spending: 91000, month: Ledger.key(end)))
            budget.alerts = false
            precondition(!Ledger.shouldNotify(budget, spending: 91000, month: Ledger.key(end)))
            budget.alerts = true
            print("PASS  Reminder suppression, monthly reset and disabled reminders")
            ctx.insert(budget)
            ctx.insert(sample[1])
            try ctx.save()
        }
        do {
            let db = try ModelContainer(for: Expense.self, Budget.self, configurations: config)
            let ctx = db.mainContext
            let budgets = try ctx.fetch(FetchDescriptor<Budget>())
            let rows = try ctx.fetch(FetchDescriptor<Expense>())
            precondition(budgets.count == 1 && budgets[0].notifiedMonth == Ledger.key(start))
            precondition(rows.count == 1 && rows[0].amount == 250)
            rows[0].amount = 510
            try ctx.save()
            ctx.delete(rows[0])
            try ctx.save()
            let count = try ctx.fetchCount(FetchDescriptor<Expense>())
            precondition(count == 0)
        }
        print("PASS  SwiftData disk round trip, edit, deletion and alert history")
        let name = "check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Stub.self]
        let service = Exchange(defaults: defaults, session: URLSession(configuration: configuration))
        let now = Date(timeIntervalSince1970: 1700000000)
        Stub.code = -1
        do { _ = try await service.fetch(now: now); fatalError("First launch should be offline") }
        catch { precondition(service.cached == nil) }
        print("PASS  First launch offline with no cached rates")
        Stub.code = 200
        Stub.requests = 0
        Stub.payload = Data(#"{"result":"success","base_code":"INR","time_last_update_unix":1699999900,"time_next_update_unix":1700086400,"rates":{"USD":0.0125,"INR":1,"EUR":0.01}}"#.utf8)
        let first = try await service.fetch(now: now)
        precondition(first.table.quote(from:"USD", to:"INR") == 80)
        _ = try await service.fetch(now: now.addingTimeInterval(7200))
        precondition(Stub.requests == 1)
        let tomorrow = now.addingTimeInterval(86401)
        for code in [-1, 500, 200, 429] {
            Stub.code = code
            Stub.payload = Data("{}".utf8)
            do { _ = try await service.fetch(now: tomorrow); fatalError("Unexpected success") }
            catch { precondition(service.cached?.saved == now) }
        }
        let count = Stub.requests
        do { _ = try await service.fetch(now: tomorrow.addingTimeInterval(600)); fatalError("Cooldown ignored") }
        catch ExchangeError.limited(let until) { precondition(until == tomorrow.addingTimeInterval(1200)) }
        precondition(Stub.requests == count && service.cached?.table.updated == now.addingTimeInterval(-100))
        print("PASS  Cached quotes, daily reuse, offline, HTTP 500, malformed JSON and 429 cooldown")
    }
}
