import SwiftUI
import SwiftData
import Charts

extension Color {
    static let pine = Color(red: 0.04, green: 0.48, blue: 0.38)
    static let forest = Color(red: 0.03, green: 0.23, blue: 0.21)
    static let zest = Color(red: 0.80, green: 0.97, blue: 0.53)
}

extension Category {
    var color: Color {
        switch self {
        case .food: .orange
        case .travel: .blue
        case .home: .pine
        case .shopping: .pink
        case .bills: .indigo
        case .fun: .purple
        case .health: .red
        case .other: .secondary
        }
    }
    init(_ name: String) { self = Category(rawValue: name) ?? .other }
}

struct CategoryIcon: View {
    let item: Category
    var body: some View {
        Image(systemName: item.symbol).font(.headline).foregroundStyle(item.color)
            .frame(width: 42, height: 42).background(item.color.opacity(0.12), in: Circle())
    }
}

extension View {
    func panel() -> some View {
        padding(17).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 21))
    }
}

enum Editor: Identifiable {
    case expense(Expense?), budget(Category)
    var id: String {
        switch self {
        case .expense: "expense"
        case .budget(let category): category.rawValue
        }
    }
}

struct Dashboard: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @Query(sort: \Expense.date, order: .reverse) private var expenses: [Expense]
    @Query private var budgets: [Budget]
    @State private var month = Ledger.month(.now)
    @State private var page = 0
    @State private var editor: Editor?
    @State private var message: String?
    @State private var filter: Category?
    @State private var search = ""

    private var rows: [Expense] { Ledger.entries(expenses, in: month) }
    private var totals: [String: Int64] { Ledger.totals(rows) }
    private var visible: [Expense] {
        rows.filter { row in
            (filter == nil || row.category == filter?.rawValue) &&
            (search.isEmpty || "\(row.category) \(row.note)".localizedCaseInsensitiveContains(search))
        }
    }
    private var currentMonth: Bool { month >= Ledger.month(.now) }
    var body: some View {
        TabView(selection: $page) {
            section("Overview") { overview }
                .tabItem { Label("Overview", systemImage: "chart.pie.fill") }.tag(0)
            section("Expenses") { transactions }
                .tabItem { Label("Expenses", systemImage: "list.bullet.rectangle") }.tag(1)
            section("Budgets") { budgetsView }
                .tabItem { Label("Budgets", systemImage: "target") }.tag(2)
            RatesView().tabItem { Label("Rates", systemImage: "arrow.left.arrow.right") }.tag(3)
        }
        .sheet(item: $editor) { item in
            switch item {
            case .expense(let row):
                ExpenseEditor(row: row, date: currentMonth ? .now : month) { date in
                    month = Ledger.month(date)
                    filter = nil
                    search = ""
                    check()
                }
            case .budget(let category):
                BudgetEditor(category: category, budget: budgets.first(where: { $0.category == category.rawValue })) {
                    check()
                }
            }
        }
        .onChange(of: phase) { _, value in if value == .active { check() } }
        .task { check() }
        .alert("Budget alerts", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
    }

    private func check() {
        Task {
            do { try await Alerts.check(context) }
            catch { message = "Could not process your reminders. \(error.localizedDescription)" }
        }
    }

    private func section<Body: View>(_ title: String, @ViewBuilder content: () -> Body) -> some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(title).font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Spacer()
                        Button { editor = .expense(nil) } label: {
                            Image(systemName: "plus").bold().foregroundStyle(.white).frame(width: 44, height: 44).background(Color.pine, in: Circle())
                        }.accessibilityLabel("Add expense")
                    }
                    HStack {
                        Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 40) }
                            .accessibilityLabel("Previous month")
                        Spacer()
                        Button { month = Ledger.month(.now) } label: {
                            Text(month.formatted(.dateTime.month(.wide).year())).font(.headline).foregroundStyle(.primary)
                        }.accessibilityHint("Return to this month")
                        Spacer()
                        Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 40) }
                            .disabled(currentMonth).accessibilityLabel("Next month")
                    }.background(.background, in: Capsule())
                    content()
                }.padding(.horizontal, 18).padding(.vertical, 12)
            }.background(Color(uiColor: .systemGroupedBackground)).scrollDismissesKeyboard(.interactively)
        }
    }

    private func shift(_ amount: Int) {
        if let date = Ledger.calendar.date(byAdding: .month, value: amount, to: month) { month = date }
    }

    private var overview: some View {
        Group {
            VStack(alignment: .leading, spacing: 13) {
                Label("Total spent", systemImage: "wallet.bifold.fill").font(.subheadline.bold()).foregroundStyle(Color.zest)
                Text(Ledger.money(rows.reduce(0) { $0 + $1.amount }))
                    .font(.system(size: 41, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
                Text("\(rows.count) \(rows.count == 1 ? "expense" : "expenses")  ·  \(totals.count) categories").font(.subheadline)
                Button { editor = .expense(nil) } label: {
                    Label("Add expense", systemImage: "plus").bold().frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Color.zest, in: Capsule()).foregroundStyle(Color.forest)
                }.padding(.top, 6)
            }.foregroundStyle(.white).padding(22).background(Color.forest, in: RoundedRectangle(cornerRadius: 25))
            if rows.isEmpty {
                ContentUnavailableView("No spending recorded", systemImage: "chart.bar",
                    description: Text("Add an expense to see daily totals and spending by category."))
            } else {
                SpendingChart(rows: rows, month: month, totals: totals)
                HStack {
                    Text("Recent expenses").font(.headline)
                    Spacer()
                    Button("See all") { filter = nil; search = ""; page = 1 }
                }
                list(Array(rows.prefix(4)))
            }
        }
    }

    private var transactions: some View {
        Group {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search notes or categories", text: $search)
                if !search.isEmpty { Button("Clear") { search = "" } }
            }.panel()
            HStack {
                Menu {
                    Button("All categories") { filter = nil }
                    ForEach(Category.allCases) { item in Button(item.rawValue) { filter = item } }
                } label: { Label(filter?.rawValue ?? "All categories", systemImage: "line.3.horizontal.decrease.circle") }
                Spacer()
                Text(Ledger.money(visible.reduce(0) { $0 + $1.amount })).bold()
            }
            if visible.isEmpty {
                ContentUnavailableView("No matching expenses", systemImage: "tray", description: Text("Try another month or category."))
            } else { list(visible) }
        }
    }

    private func list(_ items: [Expense]) -> some View {
        ForEach(items) { row in
            Button { editor = .expense(row) } label: {
                HStack(spacing: 12) {
                    CategoryIcon(item: Category(row.category))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.note.isEmpty ? row.category : row.note).font(.headline).lineLimit(1)
                        Text("\(row.category) · \(row.date.formatted(.dateTime.day().month(.abbreviated)))").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Ledger.money(row.amount)).font(.subheadline.bold()).monospacedDigit()
                }.panel()
            }.buttonStyle(.plain)
        }
    }

    private var budgetsView: some View {
        let amounts = totals
        return Group {
            Text("Tap a category to set a recurring monthly limit. Reminders apply to the current month.")
                .font(.subheadline).foregroundStyle(.secondary)
            ForEach(Category.allCases) { category in
                let budget = budgets.first { $0.category == category.rawValue }
                let spent = amounts[category.rawValue, default: 0]
                Button { editor = .budget(category) } label: {
                    VStack(spacing: 12) {
                        HStack {
                            CategoryIcon(item: category)
                            Text(category.rawValue).bold()
                            Spacer()
                            if let b = budget {
                                if b.alerts { Label("\(b.threshold)%", systemImage: "bell.fill").font(.caption) }
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            } else { Text("Set limit").foregroundStyle(Color.pine) }
                        }
                        if let b = budget {
                            ProgressView(value: min(1, Double(spent) / Double(b.limit)))
                                .tint(spent > b.limit ? .red : Ledger.reached(spent, b) ? .orange : .pine)
                            HStack {
                                Text("\(Ledger.money(spent)) of \(Ledger.money(b.limit))")
                                Spacer()
                                Text("\(Ledger.money(abs(b.limit - spent))) \(spent > b.limit ? "over" : "left")")
                                    .foregroundStyle(spent > b.limit ? Color.red : .secondary)
                            }.font(.caption.bold())
                        } else if spent > 0 {
                            Text("\(Ledger.money(spent)) spent").font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.panel()
                }.buttonStyle(.plain)
            }
        }
    }
}

struct SpendingChart: View {
    let rows: [Expense]
    let month: Date
    let totals: [String: Int64]
    @State private var breakdown = true
    @State private var selectedDay: Int?
    private var categories: [Category] {
        Category.allCases.filter { totals[$0.rawValue] != nil }.sorted { totals[$0.rawValue]! > totals[$1.rawValue]! }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Breakdown", selection: $breakdown) {
                Text("By category").tag(true)
                Text("By day").tag(false)
            }.pickerStyle(.segmented)
            if breakdown {
                Chart(categories) { category in
                    SectorMark(angle: .value("Spent", Double(totals[category.rawValue] ?? 0) / 100),
                               innerRadius: .ratio(0.68), angularInset: 1.6)
                    .cornerRadius(5).foregroundStyle(category.color)
                    .accessibilityLabel(category.rawValue)
                    .accessibilityValue(Ledger.money(totals[category.rawValue] ?? 0))
                }.frame(height: 170)
                ForEach(categories) { category in
                    HStack {
                        Circle().fill(category.color).frame(width: 10, height: 10)
                        Text(category.rawValue)
                        Spacer()
                        Text(Ledger.money(totals[category.rawValue] ?? 0)).monospacedDigit().bold()
                    }.font(.subheadline)
                }
            } else {
                let days = Ledger.calendar.range(of: .day, in: .month, for: month) ?? 1..<32
                let sums = rows.reduce(into: [Int: Int64]()) { $0[Ledger.calendar.component(.day, from: $1.date), default: 0] += $1.amount }
                Chart(Array(days), id: \.self) { day in
                    BarMark(x: .value("Day", day), y: .value("INR", Double(sums[day, default: 0]) / 100))
                        .cornerRadius(3).foregroundStyle(Color.pine)
                    if day == selectedDay {
                        RuleMark(x: .value("Day", day)).foregroundStyle(.secondary)
                    }
                }.frame(height: 185).chartXSelection(value: $selectedDay)
                if let day = selectedDay, days.contains(day) {
                    Text("Day \(day) · \(Ledger.money(sums[day, default: 0]))").bold()
                } else { Text("Touch a bar to see that day’s spending.").font(.caption).foregroundStyle(.secondary) }
            }
        }.panel()
    }
}
