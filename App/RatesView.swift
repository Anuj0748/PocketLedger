import SwiftUI

struct RatesView: View {
    private let service = Exchange()
    @State private var saved = Exchange().cached
    @State private var amount = "1"
    @AppStorage("fromCurrency") private var source = "USD"
    @AppStorage("toCurrency") private var target = "INR"
    @State private var loading = false
    @State private var status = ""
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text("Rates").font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Spacer()
                        if loading { ProgressView() }
                        else {
                            Button { Task { await refresh() } } label: {
                                Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
                            }.accessibilityLabel("Check for updates")
                        }
                    }
                    if let saved {
                        converter(saved.table)
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Last saved rate", systemImage: "internaldrive").font(.headline)
                            Text("Provider update · \(saved.table.updated.formatted(date: .abbreviated, time: .shortened))")
                            Text("Saved on device · \(saved.saved.formatted(date: .abbreviated, time: .shortened))")
                            Text("The provider publishes daily rates. You can convert offline with this saved table.").foregroundStyle(.secondary)
                        }.font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).panel()
                    } else if !loading {
                        ContentUnavailableView("No saved rates", systemImage: "wifi.slash",
                            description: Text("Connect once to download rates. Expense tracking works offline."))
                    }
                    if !status.isEmpty { Text(status).font(.subheadline).foregroundStyle(.secondary) }
                    Link("Rates By Exchange Rate API", destination: URL(string: "https://www.exchangerate-api.com")!)
                        .font(.subheadline.bold())
                }.padding(18)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await refresh() }
            .task { await refresh() }
            .onChange(of: phase) { _, state in if state == .active { Task { await refresh() } } }
        }
    }

    private func converter(_ table: RateTable) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                picker("From", $source, table)
                Spacer()
                Button {
                    let old = source
                    source = target
                    target = old
                } label: { Image(systemName: "arrow.left.arrow.right").padding(12) }
                    .accessibilityLabel("Swap currencies")
                Spacer()
                picker("To", $target, table)
            }.tint(Color.zest)
            TextField("Amount", text: $amount).keyboardType(.decimalPad).font(.title.bold())
                .foregroundStyle(.primary).padding(14).background(.background, in: RoundedRectangle(cornerRadius: 14))
                .environment(\.colorScheme, .light).accessibilityLabel("Amount in \(source)")
            if let rate = table.quote(from: source, to: target) {
                if let minor = Ledger.parse(amount) {
                    Text((Double(minor) / 100 * rate).formatted(.currency(code: target)))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Color.zest)
                } else { Text("Enter a positive amount with up to two decimals.").foregroundStyle(.white) }
                Text("1 \(source) = \(rate.formatted(.number.precision(.significantDigits(1...7)))) \(target)")
                    .foregroundStyle(.white).font(.subheadline)
            } else { Text("Select an available currency.").foregroundStyle(.white) }
        }.padding(20).background(Color.forest, in: RoundedRectangle(cornerRadius: 24))
    }

    private func picker(_ label: String, _ selection: Binding<String>, _ table: RateTable) -> some View {
        VStack(alignment: .leading) {
            Text(label).foregroundStyle(.white).font(.caption)
            Picker(label, selection: selection) {
                ForEach(table.rates.keys.sorted(), id: \.self) { code in Text(code).tag(code) }
            }.labelsHidden().pickerStyle(.menu)
        }
    }

    @MainActor private func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let result = try await service.fetch()
            status = result.saved == saved?.saved ? "Using the saved daily rates." : "Rates saved for offline use."
            saved = result
        } catch ExchangeError.limited(let retry) {
            status = "Rate limit reached. Try again after \(retry.formatted(date: .abbreviated, time: .shortened))."
        } catch {
            status = saved == nil ? "Unable to download rates. Pull down to retry." : "Refresh unavailable. Showing the last saved rates."
        }
    }
}
