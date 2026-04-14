# AccountingApp

AccountingApp is a native iOS SwiftUI budget tracker that stores monthly sessions and entries in SQLite. It is designed around the requirements in [requirements.md](requirements.md) and focuses on three core workflows:

- Create a new month session.
- Add budget, income, and expense entries to the current session.
- Review statistics for budget remaining and category-level spending.

## Features

- Monthly sessions stored in a local SQLite database.
- Entry form for three entry types:
  - Budget allocations for expense categories.
  - Income entries for `Savings` and `Paycheck`.
  - Expense entries for the required expense categories.
- Statistics page with:
  - A pie-style chart for expense distribution.
  - Total budget remaining.
  - Remaining budget for each expense category.
  - Top three expense categories.

## Screenshots

![AccountingApp screen preview grid](marketing-images/carousel-post/preview_grid.png)

| Home | New Month Session | At a Glance |
|---|---|---|
| <img src="marketing-images/home_page.png" width="220" alt="AccountingApp home screen"> | <img src="marketing-images/new_month_session_panel.png" width="220" alt="New month session form"> | <img src="marketing-images/at_a_glance.png" width="220" alt="At a glance budget summary"> |

| Session | New Entry | Recent Entries |
|---|---|---|
| <img src="marketing-images/session_panel.png" width="220" alt="Current session panel"> | <img src="marketing-images/new_entry_panel.png" width="220" alt="New budget entry form"> | <img src="marketing-images/recent_entries.png" width="220" alt="Recent accounting entries"> |

| Statistics | Expense Share | Remaining Budget |
|---|---|---|
| <img src="marketing-images/overall_statistics_panel.png" width="220" alt="Overall statistics panel"> | <img src="marketing-images/overall_statistics_budget_remaining_expense_share_by_category.png" width="220" alt="Expense share chart by category"> | <img src="marketing-images/remaining_by_category_top_expense_categories.png" width="220" alt="Remaining budget and top expense categories"> |

The full presentation-style carousel is available at [marketing-images/carousel-post/accounting-app-carousel.pdf](marketing-images/carousel-post/accounting-app-carousel.pdf).

## Tech Stack

- Swift 6
- SwiftUI
- Apple Charts
- SQLite via the system `libsqlite3`

## Project Structure

- `AccountingApp.xcodeproj`: the Xcode project to open and run.
- `AccountingApp/App`: app entry point and app state.
- `AccountingApp/Database`: SQLite schema and queries.
- `AccountingApp/Models`: domain models and formatting helpers.
- `AccountingApp/Views`: SwiftUI screens.
- `project.yml`: optional XcodeGen definition retained for future regeneration if you later install XcodeGen.

## How To Open The App

1. Open the Xcode project from the repo root:

```bash
open AccountingApp.xcodeproj
```

## How To Run On Simulator

1. Choose an iPhone simulator in Xcode.
2. Build and run the `AccountingApp` scheme.
3. On first launch, create a month session and then start adding entries.

## How To Run On An iPhone

1. Connect your iPhone to the Mac.
2. Open `AccountingApp.xcodeproj` in Xcode.
3. Select your iPhone as the run destination.
4. Set your signing team in the target's Signing & Capabilities section if Xcode asks for it.
5. Build and run the app.

## Database Notes

- Data is stored locally in the app's Application Support directory as `accounting.sqlite`.
- `sessions` holds one row per month.
- `entries` holds all budget, income, and expense records linked to a session.
- The current session is tracked with an `is_current` flag.

## Server Clarification

The requirements mention a server running on the Mac. This implementation uses local on-device SQLite storage and does not require a separate backend server process. In practice, the Mac acts as the development host through Xcode, while the app itself stores and reads its own database locally on the simulator or iPhone.

If you want Mac-to-iPhone sync later, the clean next step would be adding a small API layer or CloudKit-based syncing on top of this local-first app.
