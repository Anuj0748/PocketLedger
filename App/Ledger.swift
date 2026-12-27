import Foundation
import SwiftData

enum Category: String, CaseIterable, Identifiable {
    case food = "Food", travel = "Travel", home = "Home", shopping = "Shopping"
    case bills = "Bills", fun = "Leisure", health = "Health", other = "Other"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .food: "fork.knife"
        case .travel: "tram.fill"
        case .home: "house.fill"
        case .shopping: "bag.fill"
        case .bills: "bolt.fill"
        case .fun: "ticket.fill"
        case .health: "heart.fill"
        case .other: "square.grid.2x2.fill"
        }
    }
}

enum Ledger {
    static var calendar: Calendar { Calendar(identifier: .gregorian) }
    static func month(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)!.start
    }
    static func key(_ date: Date) -> String {
        "\(calendar.component(.year, from: date))-\(calendar.component(.month, from: date))"
    }
    static func entries(_ rows: [Expense], in date: Date) -> [Expense] {
        let range = calendar.dateInterval(of: .month, for: date)!
        return rows.filter { $0.date >= range.start && $0.date < range.end }
    }
    static func parse(_ text: String) -> Int64? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if Locale.current.decimalSeparator == "," { value = value.replacingOccurrences(of: ",", with: ".") }
        guard value.range(of: #"^[0-9]{1,9}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil else { return nil }
        let parts = value.split(separator: ".")
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        let amount = Int64(parts[0])! * 100 + Int64((fraction + "00").prefix(2))!
        return amount > 0 ? amount : nil
    }
    static func input(_ amount: Int64) -> String {
        let cents = amount % 100
        return cents == 0 ? String(amount / 100) : String(format: "%lld.%02lld", amount / 100, cents)
    }
    static func money(_ paise: Int64) -> String {
        let digits = paise % 100 == 0 ? 0 : 2
        return (Decimal(paise)/100).formatted(.currency(code: "INR").locale(Locale(identifier: "en_IN")).precision(.fractionLength(digits)))
    }
    static func totals(_ rows: [Expense]) -> [String: Int64] {
        rows.reduce(into: [:]) { $0[$1.category, default: 0] += $1.amount }
    }
    static func shouldNotify(_ budget: Budget, spending: Int64, month: String) -> Bool {
        budget.alerts && budget.notifiedMonth != month && reached(spending, budget)
    }
    static func reached(_ spending: Int64, _ budget: Budget) -> Bool {
        spending >= (budget.limit * Int64(budget.threshold) + 99) / 100
    }
}

enum Storage {
    static func open(inMemory: Bool = false) throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: Expense.self, Budget.self, configurations: config)
    }
}
