import Combine
import Foundation

@MainActor
final class AppState: ObservableObject {
    enum ActiveSheet: String, Identifiable {
        case newSession
        case newEntry

        var id: String { rawValue }
    }

    private let database: SQLiteDatabase

    @Published var currentSession: MonthSession?
    @Published var overview: SessionOverview?
    @Published var statistics: StatisticsSnapshot?
    @Published var recentEntries: [BudgetEntry] = []
    @Published var activeSheet: ActiveSheet?
    @Published var errorMessage: String?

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
            currentSession = try database.fetchCurrentSession()

            guard let session = currentSession else {
                overview = nil
                statistics = nil
                recentEntries = []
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

    func createSession(month: Date, openingBudget: Double) {
        do {
            let monthStart = Calendar.current.monthStart(for: month)
            _ = try database.createSession(monthStart: monthStart, openingBudget: openingBudget)
            activeSheet = nil
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func addEntry(_ draft: EntryDraft) {
        guard let session = currentSession else {
            errorMessage = "Create a month session before adding entries."
            return
        }

        do {
            _ = try database.insertEntry(sessionID: session.id, draft: draft)
            activeSheet = nil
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

    func deleteCurrentSession() {
        guard let session = currentSession else {
            errorMessage = "There is no current session to delete."
            return
        }

        do {
            try database.deleteSession(id: session.id)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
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
