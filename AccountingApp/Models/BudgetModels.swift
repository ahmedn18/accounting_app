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

enum ExpenseCategory: String, CaseIterable, Identifiable, Codable {
    case cellular = "Cellular"
    case groceries = "Groceries"
    case healthMedical = "Health/medical"
    case restaurants = "Restaurants"
    case transportation = "Transportation"
    case personal = "Personal"
    case utilities = "Utilities"
    case charity = "Charity"

    var id: String { rawValue }
}

enum IncomeCategory: String, CaseIterable, Identifiable, Codable {
    case savings = "Savings"
    case paycheck = "Paycheck"

    var id: String { rawValue }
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
    var expenseCategory: ExpenseCategory = .groceries
    var incomeCategory: IncomeCategory = .paycheck
    var amount: Double = 0
    var title: String = ""
    var notes: String = ""
    var entryDate: Date = .now

    var categoryName: String {
        switch kind {
        case .expense, .allocation:
            expenseCategory.rawValue
        case .income:
            incomeCategory.rawValue
        }
    }

    var normalizedTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }

        switch kind {
        case .expense:
            return "\(expenseCategory.rawValue) expense"
        case .income:
            return incomeCategory.rawValue
        case .allocation:
            return "\(expenseCategory.rawValue) budget"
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
    let category: ExpenseCategory
    let allocated: Double
    let spent: Double

    var id: String { category.rawValue }

    var remaining: Double {
        allocated - spent
    }
}

struct ExpenseBreakdown: Identifiable, Equatable {
    let category: ExpenseCategory
    let amount: Double
    let share: Double

    var id: String { category.rawValue }
}

struct StatisticsSnapshot: Equatable {
    let totalRemaining: Double
    let remainingByCategory: [CategoryBudgetRemaining]
    let expenseShares: [ExpenseBreakdown]
    let topExpenseCategories: [ExpenseBreakdown]
}

enum BudgetFormatters {
    static var currencyCode: String {
        Locale.current.currency?.identifier ?? "USD"
    }

    static func currency(_ value: Double) -> String {
        value.formatted(.currency(code: currencyCode))
    }
}
