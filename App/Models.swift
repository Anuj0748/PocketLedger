import Foundation
import SwiftData

@Model final class Expense {
    var amount: Int64
    var category: String
    var note: String
    var date: Date
    init(amount: Int64, category: String, note: String, date: Date) {
        self.amount = amount
        self.category = category
        self.note = note
        self.date = date
    }
}

@Model final class Budget {
    @Attribute(.unique) var category: String
    var limit: Int64
    var threshold: Int
    var alerts: Bool
    var notifiedMonth: String?
    init(category: String, limit: Int64, threshold: Int, alerts: Bool) {
        self.category = category
        self.limit = limit
        self.threshold = threshold
        self.alerts = alerts
    }
}
