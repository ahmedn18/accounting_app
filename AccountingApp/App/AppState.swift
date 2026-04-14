import Combine
import Foundation

@MainActor
final class AppState: ObservableObject {
    enum ActiveSheet: String, Identifiable {
        case newSession
        case newEntry
        case categoryManager

        var id: String { rawValue }
    }

    private let database: SQLiteDatabase

    @Published var currentSession: MonthSession?
    @Published var sessions: [MonthSession] = []
    @Published var overview: SessionOverview?
    @Published var statistics: StatisticsSnapshot?
    @Published var overallStatistics: OverallStatisticsSnapshot?
    @Published var recentEntries: [BudgetEntry] = []
    @Published var expenseCategories: [CategoryDefinition] = []
    @Published var incomeCategories: [CategoryDefinition] = []
    @Published var activeSheet: ActiveSheet?
    @Published var errorMessage: String?
    @Published private(set) var latestEntryFeedback: EntrySaveFeedback?
    @Published private(set) var entryFeedbackCounter = 0

    init(databaseFactory: () throws -> SQLiteDatabase = { try SQLiteDatabase() }) {
        do {
            database = try databaseFactory()
            refresh()
        } catch {
            fatalError("Failed to initialize database: \(error.localizedDescription)")
        }
    }

    var hasActiveSession: Bool {
        currentSession != nil
    }

    func refresh() {
        do {
            expenseCategories = try database.fetchCategories(kind: .expense)
            incomeCategories = try database.fetchCategories(kind: .income)
            sessions = try database.fetchSessions()
            currentSession = try database.fetchCurrentSession()
            overallStatistics = try database.fetchOverallStatistics()

            guard let session = currentSession else {
                overview = nil
                statistics = nil
                recentEntries = []
                errorMessage = nil
                return
            }

            overview = try database.fetchOverview(sessionID: session.id)
            statistics = try database.fetchStatistics(sessionID: session.id)
            recentEntries = try database.fetchEntries(sessionID: session.id)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createSession(month: Date, openingBudget: Double) -> Bool {
        do {
            let monthStart = Calendar.current.monthStart(for: month)
            _ = try database.createSession(monthStart: monthStart, openingBudget: openingBudget)
            activeSheet = nil
            refresh()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func addEntry(_ draft: EntryDraft) -> Bool {
        guard let session = currentSession else {
            errorMessage = "Create a month session before adding entries."
            return false
        }

        do {
            let entry = try database.insertEntry(sessionID: session.id, draft: draft)
            latestEntryFeedback = EntrySaveFeedback(
                title: entry.title,
                categoryName: entry.category,
                amount: entry.amount
            )
            entryFeedbackCounter += 1
            EntrySuccessFeedbackPlayer.shared.play()
            activeSheet = nil
            refresh()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func expenseBudgetImpact(for draft: EntryDraft) -> BudgetOverrunWarning? {
        guard draft.kind == .expense, let session = currentSession else {
            return nil
        }

        do {
            let status = try database.fetchBudgetStatus(sessionID: session.id, categoryName: draft.categoryName)
            let warning = BudgetOverrunWarning(
                categoryName: status.categoryName,
                allocated: status.allocated,
                spent: status.spent,
                incomingExpense: draft.amount
            )

            return warning
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func createCategory(name: String, kind: CategoryKind) -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Category names cannot be empty."
            return false
        }

        do {
            _ = try database.createCategory(name: trimmedName, kind: kind)
            refresh()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func renameCategory(_ category: CategoryDefinition, to newName: String) -> Bool {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Category names cannot be empty."
            return false
        }

        do {
            try database.renameCategory(id: category.id, to: trimmedName)
            refresh()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteCategory(_ category: CategoryDefinition) {
        do {
            try database.deleteCategory(id: category.id)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteEntry(_ entry: BudgetEntry) {
        do {
            try database.deleteEntry(id: entry.id)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteSession(_ session: MonthSession) {
        do {
            try database.deleteSession(id: session.id)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setCurrentSession(_ session: MonthSession) {
        do {
            try database.setCurrentSession(id: session.id)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearEntryFeedback() {
        latestEntryFeedback = nil
    }

    func dismissError() {
        errorMessage = nil
    }
}

private extension Calendar {
    func monthStart(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? date
    }
}
