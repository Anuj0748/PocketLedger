import SwiftUI
import SwiftData
import UserNotifications

@main
struct PocketLedgerApp: App {
    private let store: Result<ModelContainer, Error>
    init() {
        store = Result { try Storage.open() }
        UNUserNotificationCenter.current().delegate = AlertPresenter.shared
    }
    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                Dashboard().modelContainer(container).tint(.pine)
            case .failure:
                ContentUnavailableView("Ledger unavailable", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("Check your device storage and reopen PocketLedger. Your ledger has not been reset."))
            }
        }
    }
}
