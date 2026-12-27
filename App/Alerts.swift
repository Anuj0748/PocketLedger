import Foundation
import SwiftData
import UserNotifications

final class AlertPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AlertPresenter()
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

@MainActor enum Alerts {
    static let center = UNUserNotificationCenter.current()
    private static var inFlight = Set<String>()

    static func permission() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    static func identifier(_ category: String, _ month: String) -> String {
        "budget.\(category).\(month)"
    }

    static func check(_ context: ModelContext) async throws {
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        let now = Date()
        let key = Ledger.key(now)
        let expenses = try context.fetch(FetchDescriptor<Expense>())
        let totals = Ledger.totals(Ledger.entries(expenses, in: now))
        for budget in try context.fetch(FetchDescriptor<Budget>()) {
            let id = identifier(budget.category, key)
            guard Ledger.shouldNotify(budget, spending: totals[budget.category, default: 0], month: key),
                  inFlight.insert(id).inserted else { continue }
            defer { inFlight.remove(id) }
            let content = UNMutableNotificationContent()
            content.title = "\(budget.category) budget"
            content.body = "You’ve reached \(budget.threshold)% of your monthly limit."
            content.sound = .default
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
            if budget.modelContext != nil {
                budget.notifiedMonth = key
                try context.save()
            }
        }
    }
}
