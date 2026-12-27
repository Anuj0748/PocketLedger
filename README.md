# PocketLedger

[![PocketLedger checks](https://github.com/Anuj0748/PocketLedger/actions/workflows/verify.yml/badge.svg)](https://github.com/Anuj0748/PocketLedger/actions/workflows/verify.yml)

PocketLedger is an offline iPhone expense tracker. Record a purchase, see how much is left in each category, and review the month in Swift Charts. A separate converter keeps the last successful exchange rates available without a connection.

## Run in Xcode

Open **PocketLedger.xcodeproj**, select the PocketLedger scheme and an iPhone simulator, then press **⌘R**. The project targets iOS 17 or later and was built with Xcode 26.6. It uses Apple frameworks only. No account, API key or server setup is required. For a physical iPhone, select your development team under Signing & Capabilities.

## Try a monthly budget

1. Open **Budgets → Food** and set ₹1,000. Turn on the local reminder, choose 80% and allow notifications.
2. Add an ₹800 Food expense from **Overview**. The budget should show ₹200 left. The alert should appear once.
3. Switch between **By category** and **By day**. Touch a bar to inspect a date.
4. Tap an expense to edit or delete it. In **Expenses**, search by note or filter by category.
5. Move to a previous month with the arrows. Tap the month name to return to today’s month.
6. Open **Rates** while connected, then reopen it offline. Change the currency pair or amount to use the saved table.

## Data and behaviour

- **SwiftData** stores expenses and recurring category limits on the device. Values use integer paise, with INR as the ledger currency. The converter does not change historical transactions.
- **Budgets** apply to every month, including previous months. Editing a limit also changes the historical comparison. Spending is calculated from the selected calendar month in local time.
- **Local notifications** are opt-in for each category. A reminder is submitted once for the current month when the threshold is met or exceeded. The last notified month is stored on the budget. Reducing the expense and crossing again will not repeat it. Changing a limit or threshold resets that category’s reminder. Past months do not trigger alerts.
- **Exchange rates** come from [Rates By Exchange Rate API](https://www.exchangerate-api.com). URLSession requests a daily INR table and Codable validates the response. The converter uses the ratio between two quotes, and shows the provider update time and local save time. It reuses the snapshot until the next provider update and waits at least one hour between successful fetches. After HTTP 429 it waits at least 20 minutes. Offline, malformed or failed responses leave the previous snapshot in place. An initial connection is required only for the converter.
- **Privacy** — CloudKit is disabled. The rate request contains no expenses, budgets, notes or entered amounts. There is no account sync or export. Removing the app can remove its local records.

## Verification

Run the following on a Mac with Xcode selected.

```sh
bash Tests/check.sh
xcodebuild -project PocketLedger.xcodeproj -scheme PocketLedger \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The checks use a disposable on-disk SwiftData store and a URLProtocol stub. They cover paise validation, leap-month boundaries, threshold rounding, reminder deduplication, monthly reset, edit/delete persistence, offline first launch, cached conversion, HTTP 500 and 429, and malformed JSON. Notification presentation requires an interactive simulator or device test.
