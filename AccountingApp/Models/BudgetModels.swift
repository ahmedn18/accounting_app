import Foundation

enum EntryKind: String, CaseIterable, Identifiable, Codable {
    case expense
    case income
    case allocation

    var id: String { rawValue }

    var label: String {
        switch self {
        case .expense:
            "Expense"
        case .income:
            "Income"
        case .allocation:
            "Budget"
        }
    }
}

enum CategoryKind: String, CaseIterable, Identifiable, Codable {
    case expense
    case income

    var id: String { rawValue }

    var label: String {
        switch self {
        case .expense:
            "Spending and Budget"
        case .income:
            "Income"
        }
    }

    var defaultNames: [String] {
        switch self {
        case .expense:
            [
                "Cellular",
                "Groceries",
                "Health/medical",
                "Restaurants",
                "Transportation",
                "Personal",
                "Utilities",
                "Charity"
            ]
        case .income:
            [
                "Savings",
                "Paycheck"
            ]
        }
    }
}

struct CategoryDefinition: Identifiable, Equatable {
    let id: Int64
    let name: String
    let kind: CategoryKind
}

struct MonthSession: Identifiable, Equatable {
    let id: Int64
    let monthKey: String
    let monthStart: Date
    let openingBudget: Double
    let createdAt: Date
    let isCurrent: Bool

    var title: String {
        monthStart.formatted(.dateTime.month(.wide).year())
    }
}

struct BudgetEntry: Identifiable, Equatable {
    let id: Int64
    let sessionID: Int64
    let kind: EntryKind
    let category: String
    let amount: Double
    let title: String
    let notes: String
    let entryDate: Date
}

struct EntryDraft {
    var kind: EntryKind = .expense
    var expenseCategoryName: String = ""
    var incomeCategoryName: String = ""
    var amount: Double = 0
    var title: String = ""
    var notes: String = ""
    var entryDate: Date = .now

    mutating func syncCategories(
        expenseCategories: [CategoryDefinition],
        incomeCategories: [CategoryDefinition]
    ) {
        let availableExpenseNames = expenseCategories.map(\.name)
        let availableIncomeNames = incomeCategories.map(\.name)

        if expenseCategoryName.isEmpty || !availableExpenseNames.contains(expenseCategoryName) {
            expenseCategoryName = availableExpenseNames.first ?? ""
        }

        if incomeCategoryName.isEmpty || !availableIncomeNames.contains(incomeCategoryName) {
            incomeCategoryName = availableIncomeNames.first ?? ""
        }
    }

    var categoryName: String {
        switch kind {
        case .expense, .allocation:
            expenseCategoryName
        case .income:
            incomeCategoryName
        }
    }

    var normalizedTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }

        switch kind {
        case .expense:
            return categoryName.isEmpty ? "Expense" : "\(categoryName) expense"
        case .income:
            return categoryName.isEmpty ? "Income" : categoryName
        case .allocation:
            return categoryName.isEmpty ? "Budget" : "\(categoryName) budget"
        }
    }
}

struct SessionOverview: Equatable {
    let session: MonthSession
    let totalIncome: Double
    let totalExpenses: Double
    let totalAllocated: Double
    let totalRemaining: Double
}

struct CategoryBudgetRemaining: Identifiable, Equatable {
    let categoryName: String
    let allocated: Double
    let spent: Double

    var id: String { categoryName }

    var remaining: Double {
        allocated - spent
    }
}

struct ExpenseBreakdown: Identifiable, Equatable {
    let categoryName: String
    let amount: Double
    let share: Double

    var id: String { categoryName }
}

struct StatisticsSnapshot: Equatable {
    let totalRemaining: Double
    let remainingByCategory: [CategoryBudgetRemaining]
    let expenseShares: [ExpenseBreakdown]
    let topExpenseCategories: [ExpenseBreakdown]
}

struct OverallStatisticsSessionRow: Identifiable, Equatable {
    let session: MonthSession
    let spentByCategory: [String: Double]
    let allocatedByCategory: [String: Double]

    var id: Int64 { session.id }
}

struct OverallStatisticsSnapshot: Equatable {
    let categories: [String]
    let sessionRows: [OverallStatisticsSessionRow]

    func timeline(for categoryName: String) -> [CategoryTimelinePoint] {
        sessionRows.map { row in
            CategoryTimelinePoint(
                session: row.session,
                categoryName: categoryName,
                spent: row.spentByCategory[categoryName, default: 0],
                allocated: row.allocatedByCategory[categoryName, default: 0]
            )
        }
    }
}

struct CategoryTimelinePoint: Identifiable, Equatable {
    let session: MonthSession
    let categoryName: String
    let spent: Double
    let allocated: Double

    var id: Int64 { session.id }
}

struct BudgetOverrunWarning: Equatable {
    let categoryName: String
    let allocated: Double
    let spent: Double
    let incomingExpense: Double

    var isOverBudget: Bool {
        projectedSpent > allocated
    }

    var projectedSpent: Double {
        spent + incomingExpense
    }

    var remainingAfterExpense: Double {
        allocated - projectedSpent
    }

    var remainingPercentage: Double {
        guard allocated > 0 else {
            return 0
        }

        return max(min(remainingAfterExpense / allocated, 1), 0)
    }

    var overrunAmount: Double {
        max(projectedSpent - allocated, 0)
    }
}

struct EntrySaveFeedback: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let categoryName: String
    let amount: Double
}

enum BudgetFormatters {
    static var currencyCode: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    static func currency(_ value: Double) -> String {
        value.formatted(.currency(code: currencyCode))
    }

    static func percentage(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
}
