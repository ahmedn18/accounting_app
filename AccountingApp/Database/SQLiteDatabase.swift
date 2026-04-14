import Foundation
import SQLite3

enum DatabaseError: LocalizedError {
    case openDatabase(String)
    case prepare(String)
    case execute(String)
    case missingCurrentSession
    case missingSession
    case missingCategory
    case duplicateMonthSession
    case duplicateCategory
    case cannotDeleteLastCategory(CategoryKind)

    var errorDescription: String? {
        switch self {
        case let .openDatabase(message):
            "Failed to open the database: \(message)"
        case let .prepare(message):
            "Failed to prepare a database statement: \(message)"
        case let .execute(message):
            "Database operation failed: \(message)"
        case .missingCurrentSession:
            "No current session was found."
        case .missingSession:
            "The selected session could not be found."
        case .missingCategory:
            "The selected category could not be found."
        case .duplicateMonthSession:
            "A session already exists for this month."
        case .duplicateCategory:
            "A category with this name already exists."
        case let .cannotDeleteLastCategory(kind):
            "Keep at least one \(kind.label.lowercased()) category in the app."
        }
    }
}

final class SQLiteDatabase {
    private let db: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(fileName: String = "accounting.sqlite") throws {
        let databaseURL = try Self.databaseURL(fileName: fileName)
        var handle: OpaquePointer?

        if sqlite3_open(databaseURL.path, &handle) != SQLITE_OK {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(handle)
            throw DatabaseError.openDatabase(message)
        }

        db = handle
        try configureDatabase()
        try createSchema()
        try seedDefaultCategoriesIfNeeded()
    }

    deinit {
        sqlite3_close(db)
    }

    func fetchCurrentSession() throws -> MonthSession? {
        let sql = """
        SELECT id, month_key, month_start, opening_budget, created_at, is_current
        FROM sessions
        WHERE is_current = 1
        LIMIT 1;
        """

        return try withStatement(sql) { statement in
            guard sqlite3_step(statement) == SQLITE_ROW else {
                return nil
            }

            return try readSession(from: statement)
        }
    }

    func fetchSessions() throws -> [MonthSession] {
        let sql = """
        SELECT id, month_key, month_start, opening_budget, created_at, is_current
        FROM sessions
        ORDER BY month_start DESC, created_at DESC;
        """

        return try withStatement(sql) { statement in
            var rows: [MonthSession] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append(try readSession(from: statement))
            }

            return rows
        }
    }

    func fetchCategories(kind: CategoryKind) throws -> [CategoryDefinition] {
        let sql = """
        SELECT id, name, kind
        FROM categories
        WHERE kind = ?
        ORDER BY name COLLATE NOCASE ASC, id ASC;
        """

        return try withStatement(sql) { statement in
            sqlite3_bind_text(statement, 1, kind.rawValue, -1, transient)

            var rows: [CategoryDefinition] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append(try readCategory(from: statement))
            }

            return rows
        }
    }

    func createCategory(name: String, kind: CategoryKind) throws -> CategoryDefinition {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let sql = """
        INSERT INTO categories (name, kind, created_at)
        VALUES (?, ?, ?);
        """

        return try withStatement(sql) { statement in
            sqlite3_bind_text(statement, 1, normalizedName, -1, transient)
            sqlite3_bind_text(statement, 2, kind.rawValue, -1, transient)
            sqlite3_bind_double(statement, 3, Date().timeIntervalSince1970)

            let result = sqlite3_step(statement)
            guard result == SQLITE_DONE else {
                if sqlite3_errcode(db) == SQLITE_CONSTRAINT {
                    throw DatabaseError.duplicateCategory
                }
                throw DatabaseError.execute(errorMessage)
            }

            return CategoryDefinition(
                id: sqlite3_last_insert_rowid(db),
                name: normalizedName,
                kind: kind
            )
        }
    }

    func renameCategory(id: Int64, to newName: String) throws {
        let normalizedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = try fetchCategory(id: id)

        try execute(sql: "BEGIN IMMEDIATE TRANSACTION;")

        do {
            let updateCategorySQL = "UPDATE categories SET name = ? WHERE id = ?;"
            try withStatement(updateCategorySQL) { statement in
                sqlite3_bind_text(statement, 1, normalizedName, -1, transient)
                sqlite3_bind_int64(statement, 2, id)

                let result = sqlite3_step(statement)
                guard result == SQLITE_DONE else {
                    if sqlite3_errcode(db) == SQLITE_CONSTRAINT {
                        throw DatabaseError.duplicateCategory
                    }
                    throw DatabaseError.execute(errorMessage)
                }
            }

            let entryKinds = category.kind == .expense ? ["expense", "allocation"] : ["income"]
            let updateEntriesSQL = """
            UPDATE entries
            SET category = ?
            WHERE category = ? AND kind IN (\(entryKinds.map { "'\($0)'" }.joined(separator: ", ")));
            """

            try withStatement(updateEntriesSQL) { statement in
                sqlite3_bind_text(statement, 1, normalizedName, -1, transient)
                sqlite3_bind_text(statement, 2, category.name, -1, transient)

                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw DatabaseError.execute(errorMessage)
                }
            }

            try execute(sql: "COMMIT;")
        } catch {
            try? execute(sql: "ROLLBACK;")
            throw error
        }
    }

    func deleteCategory(id: Int64) throws {
        let category = try fetchCategory(id: id)
        let countSQL = "SELECT COUNT(*) FROM categories WHERE kind = ?;"

        let categoryCount = try withStatement(countSQL) { statement in
            sqlite3_bind_text(statement, 1, category.kind.rawValue, -1, transient)
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw DatabaseError.execute(errorMessage)
            }

            return Int(sqlite3_column_int(statement, 0))
        }

        guard categoryCount > 1 else {
            throw DatabaseError.cannotDeleteLastCategory(category.kind)
        }

        let sql = "DELETE FROM categories WHERE id = ?;"
        try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, id)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.execute(errorMessage)
            }
        }
    }

    func createSession(monthStart: Date, openingBudget: Double) throws -> MonthSession {
        let monthKey = monthStart.formatted(.dateTime.year().month(.twoDigits))
        let timestamp = monthStart.timeIntervalSince1970
        let now = Date().timeIntervalSince1970

        try execute(sql: "BEGIN IMMEDIATE TRANSACTION;")

        do {
            try execute(sql: "UPDATE sessions SET is_current = 0;")

            let insertSQL = """
            INSERT INTO sessions (month_key, month_start, opening_budget, created_at, is_current)
            VALUES (?, ?, ?, ?, 1);
            """

            let session = try withStatement(insertSQL) { statement in
                sqlite3_bind_text(statement, 1, monthKey, -1, transient)
                sqlite3_bind_double(statement, 2, timestamp)
                sqlite3_bind_double(statement, 3, openingBudget)
                sqlite3_bind_double(statement, 4, now)

                let result = sqlite3_step(statement)
                if result != SQLITE_DONE {
                    if sqlite3_errcode(db) == SQLITE_CONSTRAINT {
                        throw DatabaseError.duplicateMonthSession
                    }
                    throw DatabaseError.execute(errorMessage)
                }

                return MonthSession(
                    id: sqlite3_last_insert_rowid(db),
                    monthKey: monthKey,
                    monthStart: monthStart,
                    openingBudget: openingBudget,
                    createdAt: Date(timeIntervalSince1970: now),
                    isCurrent: true
                )
            }

            try execute(sql: "COMMIT;")
            return session
        } catch {
            try? execute(sql: "ROLLBACK;")
            throw error
        }
    }

    func insertEntry(sessionID: Int64, draft: EntryDraft) throws -> BudgetEntry {
        let sql = """
        INSERT INTO entries (session_id, kind, category, amount, title, notes, entry_date)
        VALUES (?, ?, ?, ?, ?, ?, ?);
        """

        return try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, sessionID)
            sqlite3_bind_text(statement, 2, draft.kind.rawValue, -1, transient)
            sqlite3_bind_text(statement, 3, draft.categoryName, -1, transient)
            sqlite3_bind_double(statement, 4, draft.amount)
            sqlite3_bind_text(statement, 5, draft.normalizedTitle, -1, transient)
            sqlite3_bind_text(statement, 6, draft.notes.trimmingCharacters(in: .whitespacesAndNewlines), -1, transient)
            sqlite3_bind_double(statement, 7, draft.entryDate.timeIntervalSince1970)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.execute(errorMessage)
            }

            return BudgetEntry(
                id: sqlite3_last_insert_rowid(db),
                sessionID: sessionID,
                kind: draft.kind,
                category: draft.categoryName,
                amount: draft.amount,
                title: draft.normalizedTitle,
                notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines),
                entryDate: draft.entryDate
            )
        }
    }

    func fetchEntries(sessionID: Int64) throws -> [BudgetEntry] {
        let sql = """
        SELECT id, session_id, kind, category, amount, title, notes, entry_date
        FROM entries
        WHERE session_id = ?
        ORDER BY entry_date DESC, id DESC;
        """

        return try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, sessionID)
            var rows: [BudgetEntry] = []

            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append(try readEntry(from: statement))
            }

            return rows
        }
    }

    func deleteEntry(id: Int64) throws {
        let sql = "DELETE FROM entries WHERE id = ?;"

        try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, id)

            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw DatabaseError.execute(errorMessage)
            }
        }
    }

    func setCurrentSession(id: Int64) throws {
        guard try fetchSession(id: id) != nil else {
            throw DatabaseError.missingSession
        }

        try execute(sql: "BEGIN IMMEDIATE TRANSACTION;")

        do {
            try execute(sql: "UPDATE sessions SET is_current = 0;")

            let sql = "UPDATE sessions SET is_current = 1 WHERE id = ?;"
            try withStatement(sql) { statement in
                sqlite3_bind_int64(statement, 1, id)

                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw DatabaseError.execute(errorMessage)
                }
            }

            try execute(sql: "COMMIT;")
        } catch {
            try? execute(sql: "ROLLBACK;")
            throw error
        }
    }

    func deleteSession(id: Int64) throws {
        let isCurrentSession = try fetchCurrentSession()?.id == id

        try execute(sql: "BEGIN IMMEDIATE TRANSACTION;")

        do {
            let deleteSQL = "DELETE FROM sessions WHERE id = ?;"

            try withStatement(deleteSQL) { statement in
                sqlite3_bind_int64(statement, 1, id)

                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw DatabaseError.execute(errorMessage)
                }
            }

            if isCurrentSession {
                try execute(sql: "UPDATE sessions SET is_current = 0;")

                if let replacementID = try fetchLatestSessionID() {
                    let makeCurrentSQL = "UPDATE sessions SET is_current = 1 WHERE id = ?;"

                    try withStatement(makeCurrentSQL) { statement in
                        sqlite3_bind_int64(statement, 1, replacementID)

                        guard sqlite3_step(statement) == SQLITE_DONE else {
                            throw DatabaseError.execute(errorMessage)
                        }
                    }
                }
            }

            try execute(sql: "COMMIT;")
        } catch {
            try? execute(sql: "ROLLBACK;")
            throw error
        }
    }

    func fetchOverview(sessionID: Int64) throws -> SessionOverview {
        guard let session = try fetchSession(id: sessionID) else {
            throw DatabaseError.missingCurrentSession
        }

        let totalsSQL = """
        SELECT
            COALESCE(SUM(CASE WHEN kind = 'income' THEN amount END), 0),
            COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount END), 0),
            COALESCE(SUM(CASE WHEN kind = 'allocation' THEN amount END), 0)
        FROM entries
        WHERE session_id = ?;
        """

        return try withStatement(totalsSQL) { statement in
            sqlite3_bind_int64(statement, 1, sessionID)
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw DatabaseError.execute(errorMessage)
            }

            let income = sqlite3_column_double(statement, 0)
            let expenses = sqlite3_column_double(statement, 1)
            let allocated = sqlite3_column_double(statement, 2)
            let totalRemaining = session.openingBudget + income - expenses

            return SessionOverview(
                session: session,
                totalIncome: income,
                totalExpenses: expenses,
                totalAllocated: allocated,
                totalRemaining: totalRemaining
            )
        }
    }

    func fetchBudgetStatus(sessionID: Int64, categoryName: String) throws -> BudgetOverrunWarning {
        let sql = """
        SELECT
            COALESCE(SUM(CASE WHEN kind = 'allocation' THEN amount END), 0),
            COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount END), 0)
        FROM entries
        WHERE session_id = ? AND category = ? AND kind IN ('allocation', 'expense');
        """

        return try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, sessionID)
            sqlite3_bind_text(statement, 2, categoryName, -1, transient)

            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw DatabaseError.execute(errorMessage)
            }

            return BudgetOverrunWarning(
                categoryName: categoryName,
                allocated: sqlite3_column_double(statement, 0),
                spent: sqlite3_column_double(statement, 1),
                incomingExpense: 0
            )
        }
    }

    func fetchStatistics(sessionID: Int64) throws -> StatisticsSnapshot {
        let categoryTotalsSQL = """
        SELECT
            category,
            COALESCE(SUM(CASE WHEN kind = 'allocation' THEN amount END), 0) AS allocated,
            COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount END), 0) AS spent
        FROM entries
        WHERE session_id = ? AND kind IN ('allocation', 'expense')
        GROUP BY category;
        """

        let categoryNames = try fetchExpenseCategoryNames(for: sessionID)
        var byCategory: [String: CategoryBudgetRemaining] = Dictionary(
            uniqueKeysWithValues: categoryNames.map { name in
                (name, CategoryBudgetRemaining(categoryName: name, allocated: 0, spent: 0))
            }
        )

        try withStatement(categoryTotalsSQL) { statement in
            sqlite3_bind_int64(statement, 1, sessionID)

            while sqlite3_step(statement) == SQLITE_ROW {
                let categoryName = text(at: 0, from: statement)
                let allocated = sqlite3_column_double(statement, 1)
                let spent = sqlite3_column_double(statement, 2)
                byCategory[categoryName] = CategoryBudgetRemaining(
                    categoryName: categoryName,
                    allocated: allocated,
                    spent: spent
                )
            }
        }

        let expenseBreakdowns = byCategory.values
            .map { category in
                ExpenseBreakdown(categoryName: category.categoryName, amount: category.spent, share: 0)
            }
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }

        let totalSpent = expenseBreakdowns.reduce(0) { $0 + $1.amount }
        let normalizedBreakdowns = expenseBreakdowns.map { item in
            ExpenseBreakdown(
                categoryName: item.categoryName,
                amount: item.amount,
                share: totalSpent == 0 ? 0 : item.amount / totalSpent
            )
        }

        let overview = try fetchOverview(sessionID: sessionID)

        return StatisticsSnapshot(
            totalRemaining: overview.totalRemaining,
            remainingByCategory: categoryNames.compactMap { byCategory[$0] },
            expenseShares: normalizedBreakdowns,
            topExpenseCategories: Array(normalizedBreakdowns.prefix(3))
        )
    }

    func fetchOverallStatistics() throws -> OverallStatisticsSnapshot {
        let categories = try fetchOverallExpenseCategoryNames()
        let sessions = try fetchAllSessions()

        let sql = """
        SELECT
            session_id,
            category,
            COALESCE(SUM(CASE WHEN kind = 'expense' THEN amount END), 0) AS spent,
            COALESCE(SUM(CASE WHEN kind = 'allocation' THEN amount END), 0) AS allocated
        FROM entries
        WHERE kind IN ('expense', 'allocation')
        GROUP BY session_id, category;
        """

        var spentBySession: [Int64: [String: Double]] = [:]
        var allocatedBySession: [Int64: [String: Double]] = [:]

        try withStatement(sql) { statement in
            while sqlite3_step(statement) == SQLITE_ROW {
                let sessionID = sqlite3_column_int64(statement, 0)
                let categoryName = text(at: 1, from: statement)
                let spent = sqlite3_column_double(statement, 2)
                let allocated = sqlite3_column_double(statement, 3)

                spentBySession[sessionID, default: [:]][categoryName] = spent
                allocatedBySession[sessionID, default: [:]][categoryName] = allocated
            }
        }

        let rows: [OverallStatisticsSessionRow] = sessions.compactMap { session -> OverallStatisticsSessionRow? in
            let spent: [String: Double] = spentBySession[session.id, default: [:]]
            let allocated: [String: Double] = allocatedBySession[session.id, default: [:]]

            guard !spent.isEmpty || !allocated.isEmpty else {
                return nil
            }

            return OverallStatisticsSessionRow(
                session: session,
                spentByCategory: spent,
                allocatedByCategory: allocated
            )
        }

        return OverallStatisticsSnapshot(categories: categories, sessionRows: rows)
    }

    private func fetchSession(id: Int64) throws -> MonthSession? {
        let sql = """
        SELECT id, month_key, month_start, opening_budget, created_at, is_current
        FROM sessions
        WHERE id = ?
        LIMIT 1;
        """

        return try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, id)
            guard sqlite3_step(statement) == SQLITE_ROW else {
                return nil
            }

            return try readSession(from: statement)
        }
    }

    private func fetchAllSessions() throws -> [MonthSession] {
        let sql = """
        SELECT id, month_key, month_start, opening_budget, created_at, is_current
        FROM sessions
        ORDER BY month_start ASC, created_at ASC;
        """

        return try withStatement(sql) { statement in
            var rows: [MonthSession] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append(try readSession(from: statement))
            }

            return rows
        }
    }

    private func fetchCategory(id: Int64) throws -> CategoryDefinition {
        let sql = """
        SELECT id, name, kind
        FROM categories
        WHERE id = ?
        LIMIT 1;
        """

        return try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, id)
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw DatabaseError.missingCategory
            }

            return try readCategory(from: statement)
        }
    }

    private func fetchLatestSessionID() throws -> Int64? {
        let sql = """
        SELECT id
        FROM sessions
        ORDER BY month_start DESC, created_at DESC
        LIMIT 1;
        """

        return try withStatement(sql) { statement in
            guard sqlite3_step(statement) == SQLITE_ROW else {
                return nil
            }

            return sqlite3_column_int64(statement, 0)
        }
    }

    private func fetchExpenseCategoryNames(for sessionID: Int64) throws -> [String] {
        let configuredNames = try fetchCategories(kind: .expense).map(\.name)
        let sql = """
        SELECT DISTINCT category
        FROM entries
        WHERE session_id = ? AND kind IN ('expense', 'allocation');
        """

        let usedNames = try withStatement(sql) { statement in
            sqlite3_bind_int64(statement, 1, sessionID)
            var rows: [String] = []

            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append(text(at: 0, from: statement))
            }

            return rows
        }

        return Array(Set(configuredNames + usedNames))
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private func fetchOverallExpenseCategoryNames() throws -> [String] {
        let configuredNames = try fetchCategories(kind: .expense).map(\.name)
        let sql = """
        SELECT DISTINCT category
        FROM entries
        WHERE kind IN ('expense', 'allocation');
        """

        let usedNames = try withStatement(sql) { statement in
            var rows: [String] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                rows.append(text(at: 0, from: statement))
            }
            return rows
        }

        return Array(Set(configuredNames + usedNames))
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private func configureDatabase() throws {
        try execute(sql: "PRAGMA foreign_keys = ON;")
        try execute(sql: "PRAGMA journal_mode = WAL;")
    }

    private func createSchema() throws {
        let sessionsSQL = """
        CREATE TABLE IF NOT EXISTS sessions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            month_key TEXT NOT NULL UNIQUE,
            month_start REAL NOT NULL,
            opening_budget REAL NOT NULL,
            created_at REAL NOT NULL,
            is_current INTEGER NOT NULL DEFAULT 0
        );
        """

        let entriesSQL = """
        CREATE TABLE IF NOT EXISTS entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            session_id INTEGER NOT NULL,
            kind TEXT NOT NULL,
            category TEXT NOT NULL,
            amount REAL NOT NULL CHECK(amount >= 0),
            title TEXT NOT NULL,
            notes TEXT NOT NULL DEFAULT '',
            entry_date REAL NOT NULL,
            FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE
        );
        """

        let categoriesSQL = """
        CREATE TABLE IF NOT EXISTS categories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            kind TEXT NOT NULL,
            created_at REAL NOT NULL
        );
        """

        let categoryNameIndexSQL = """
        CREATE UNIQUE INDEX IF NOT EXISTS categories_kind_name_index
        ON categories(kind, name COLLATE NOCASE);
        """

        try execute(sql: sessionsSQL)
        try execute(sql: entriesSQL)
        try execute(sql: categoriesSQL)
        try execute(sql: categoryNameIndexSQL)
    }

    private func seedDefaultCategoriesIfNeeded() throws {
        for kind in CategoryKind.allCases {
            let sql = "SELECT COUNT(*) FROM categories WHERE kind = ?;"
            let count = try withStatement(sql) { statement in
                sqlite3_bind_text(statement, 1, kind.rawValue, -1, transient)
                guard sqlite3_step(statement) == SQLITE_ROW else {
                    throw DatabaseError.execute(errorMessage)
                }

                return Int(sqlite3_column_int(statement, 0))
            }

            guard count == 0 else {
                continue
            }

            try execute(sql: "BEGIN IMMEDIATE TRANSACTION;")
            do {
                let insertSQL = """
                INSERT INTO categories (name, kind, created_at)
                VALUES (?, ?, ?);
                """

                for name in kind.defaultNames {
                    try withStatement(insertSQL) { statement in
                        sqlite3_bind_text(statement, 1, name, -1, transient)
                        sqlite3_bind_text(statement, 2, kind.rawValue, -1, transient)
                        sqlite3_bind_double(statement, 3, Date().timeIntervalSince1970)

                        guard sqlite3_step(statement) == SQLITE_DONE else {
                            throw DatabaseError.execute(errorMessage)
                        }
                    }
                }

                try execute(sql: "COMMIT;")
            } catch {
                try? execute(sql: "ROLLBACK;")
                throw error
            }
        }
    }

    private func execute(sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw DatabaseError.execute(errorMessage)
        }
    }

    private func withStatement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw DatabaseError.prepare(errorMessage)
        }

        defer {
            sqlite3_finalize(statement)
        }

        return try body(statement)
    }

    private func readSession(from statement: OpaquePointer) throws -> MonthSession {
        MonthSession(
            id: sqlite3_column_int64(statement, 0),
            monthKey: text(at: 1, from: statement),
            monthStart: Date(timeIntervalSince1970: sqlite3_column_double(statement, 2)),
            openingBudget: sqlite3_column_double(statement, 3),
            createdAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 4)),
            isCurrent: sqlite3_column_int(statement, 5) == 1
        )
    }

    private func readCategory(from statement: OpaquePointer) throws -> CategoryDefinition {
        guard let kind = CategoryKind(rawValue: text(at: 2, from: statement)) else {
            throw DatabaseError.execute("Unsupported category type found in the database.")
        }

        return CategoryDefinition(
            id: sqlite3_column_int64(statement, 0),
            name: text(at: 1, from: statement),
            kind: kind
        )
    }

    private func readEntry(from statement: OpaquePointer) throws -> BudgetEntry {
        guard let kind = EntryKind(rawValue: text(at: 2, from: statement)) else {
            throw DatabaseError.execute("Unsupported entry type found in the database.")
        }

        return BudgetEntry(
            id: sqlite3_column_int64(statement, 0),
            sessionID: sqlite3_column_int64(statement, 1),
            kind: kind,
            category: text(at: 3, from: statement),
            amount: sqlite3_column_double(statement, 4),
            title: text(at: 5, from: statement),
            notes: text(at: 6, from: statement),
            entryDate: Date(timeIntervalSince1970: sqlite3_column_double(statement, 7))
        )
    }

    private func text(at index: Int32, from statement: OpaquePointer) -> String {
        guard let value = sqlite3_column_text(statement, index) else {
            return ""
        }

        return String(cString: value)
    }

    private var errorMessage: String {
        db.map { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
    }

    private static func databaseURL(fileName: String) throws -> URL {
        let fm = FileManager.default
        let directory = try fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let appDirectory = directory.appendingPathComponent("AccountingApp", isDirectory: true)
        if !fm.fileExists(atPath: appDirectory.path) {
            try fm.createDirectory(at: appDirectory, withIntermediateDirectories: true)
        }

        return appDirectory.appendingPathComponent(fileName)
    }
}
