import SwiftUI
import SwiftData
import UserNotifications

struct AmountField: View {
    @Binding var text: String
    var body: some View {
        HStack {
            Text("₹").foregroundStyle(.secondary)
            TextField("0.00", text: $text).keyboardType(.decimalPad).accessibilityLabel("Amount in rupees")
        }.font(.system(.largeTitle, design: .rounded, weight: .bold))
        if !text.isEmpty && Ledger.parse(text) == nil {
            Text("Enter a positive amount with up to 9 whole digits and 2 decimal places.").font(.caption).foregroundStyle(.red)
        }
    }
}

struct ExpenseEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let row: Expense?
    let done: (Date) -> Void
    @State private var text: String
    @State private var category: Category
    @State private var date: Date
    @State private var note: String
    @State private var error = ""
    @State private var removing = false

    init(row: Expense?, date: Date, done: @escaping (Date) -> Void) {
        self.row = row
        self.done = done
        _text = State(initialValue: row.map { Ledger.input($0.amount) } ?? "")
        _category = State(initialValue: Category(row?.category ?? "Food"))
        _date = State(initialValue: row?.date ?? date)
        _note = State(initialValue: row?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Amount · INR") { AmountField(text: $text) }
                Section {
                    Picker("Category", selection: $category) {
                        ForEach(Category.allCases) { c in Label(c.rawValue, systemImage: c.symbol).tag(c) }
                    }
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                    TextField("Note (optional)", text: $note, axis: .vertical).lineLimit(1...4)
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if row != nil {
                    Button("Delete expense", role: .destructive) { removing = true }
                }
            }
            .navigationTitle(row == nil ? "Add expense" : "Edit expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(Ledger.parse(text) == nil)
                }
            }
            .confirmationDialog("Delete this expense?", isPresented: $removing) {
                Button("Delete expense", role: .destructive) { save(delete: true) }
            }
        }
    }

    private func save(delete: Bool = false) {
        if delete, let row { context.delete(row) }
        else if let amount = Ledger.parse(text) {
            let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if let row {
                row.amount = amount
                row.date = date
                row.category = category.rawValue
                row.note = trimmed
            } else {
                context.insert(Expense(amount: amount, category: category.rawValue, note: trimmed, date: date))
            }
        } else { return }
        do { try context.save(); dismiss(); done(date) }
        catch { context.rollback(); self.error = error.localizedDescription }
    }
}

struct BudgetEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let category: Category
    let budget: Budget?
    let done: () -> Void
    @State private var text: String
    @State private var percent: Int
    @State private var alerts: Bool
    @State private var busy = false
    @State private var denied = false
    @State private var removing = false
    @State private var error = ""

    init(category: Category, budget: Budget?, done: @escaping () -> Void) {
        self.category = category
        self.budget = budget
        self.done = done
        _text = State(initialValue: budget.map { Ledger.input($0.limit) } ?? "")
        _alerts = State(initialValue: budget?.alerts ?? false)
        _percent = State(initialValue: budget?.threshold ?? 80)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Monthly limit · INR") { AmountField(text: $text) }
                Section {
                    Toggle("Local reminder", isOn: $alerts)
                    if alerts {
                        Stepper("Notify at \(percent)%", value: $percent, in: 1...100)
                        Slider(value: Binding(get: { Double(percent) }, set: { percent = Int($0) }), in: 1...100, step: 1)
                        if let limit = Ledger.parse(text) {
                            Text("Alert at \(Ledger.money((limit * Int64(percent) + 99) / 100))").font(.subheadline)
                        }
                        if denied {
                            Text("Notifications are off. Allow them in Settings or turn off this reminder to save.").foregroundStyle(.orange)
                            Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                        }
                    }
                } footer: {
                    Text("This limit repeats each month. An alert fires once per month for this setting, including when the limit is already reached.")
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if budget != nil { Button("Remove budget", role: .destructive) { removing = true } }
            }
            .disabled(busy)
            .navigationTitle("\(category.rawValue) budget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(busy || Ledger.parse(text) == nil)
                }
            }
            .task { denied = await Alerts.center.notificationSettings().authorizationStatus == .denied }
            .confirmationDialog("Remove this recurring budget?", isPresented: $removing) {
                Button("Remove budget", role: .destructive) { Task { await save(delete: true) } }
            }
        }.interactiveDismissDisabled(busy)
    }

    @MainActor private func save(delete: Bool = false) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if delete, let budget { context.delete(budget) }
            else if let limit = Ledger.parse(text) {
                if alerts {
                    guard try await Alerts.permission() else { denied = true; return }
                }
                if let budget {
                    if budget.limit != limit || budget.threshold != percent { budget.notifiedMonth = nil }
                    budget.limit = limit
                    budget.threshold = percent
                    budget.alerts = alerts
                } else {
                    context.insert(Budget(category: category.rawValue, limit: limit, threshold: percent, alerts: alerts))
                }
            } else { return }
            try context.save()
            if delete || !alerts {
                let id = Alerts.identifier(category.rawValue, Ledger.key(.now))
                Alerts.center.removeDeliveredNotifications(withIdentifiers: [id])
            }
            dismiss()
            done()
        } catch { context.rollback(); self.error = error.localizedDescription }
    }
}
