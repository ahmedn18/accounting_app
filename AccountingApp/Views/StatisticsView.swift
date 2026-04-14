import Charts
import SwiftUI

struct StatisticsView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                NavigationLink {
                    OverallStatisticsView(statistics: overallStatisticsSnapshot)
                } label: {
                    OverallStatisticsEntryCard()
                }
                .buttonStyle(.plain)

                if let overview = appState.overview {
                    StatisticsSummaryCard(overview: overview)
                }

                if let statistics = appState.statistics {
                    if statistics.expenseShares.isEmpty {
                        EmptyStatsCard()
                    } else {
                        ExpenseChartCard(expenseShares: statistics.expenseShares)
                    }

                    CategoryRemainingCard(rows: statistics.remainingByCategory)
                    TopCategoriesCard(rows: statistics.topExpenseCategories)
                } else {
                    EmptyStatsCard()
                }
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Statistics")
    }

    private var overallStatisticsSnapshot: OverallStatisticsSnapshot {
        appState.overallStatistics ?? OverallStatisticsSnapshot(categories: [], sessionRows: [])
    }
}

private struct OverallStatisticsEntryCard: View {
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "chart.bar.xaxis")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(Color.white.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text("Overall Statistics")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("Compare categories across all month sessions and open the timeline view.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.88))
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color.indigo.opacity(0.92), Color.blue.opacity(0.82)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct StatisticsSummaryCard: View {
    let overview: SessionOverview

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Budget Remaining")
                .font(.headline)
            Text(BudgetFormatters.currency(overview.totalRemaining))
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Text("Opening budget plus income minus expenses for \(overview.session.title).")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct ExpenseChartCard: View {
    let expenseShares: [ExpenseBreakdown]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Expense Share by Category")
                .font(.headline)

            Chart(expenseShares) { item in
                SectorMark(
                    angle: .value("Amount", item.amount),
                    innerRadius: .ratio(0.58),
                    angularInset: 1.5
                )
                .foregroundStyle(by: .value("Category", item.categoryName))
                .annotation(position: .overlay) {
                    if item.share > 0.18 {
                        Text("\(Int(item.share * 100))%")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .frame(height: 280)
        }
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct CategoryRemainingCard: View {
    let rows: [CategoryBudgetRemaining]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Remaining by Category")
                .font(.headline)

            if rows.isEmpty {
                Text("Add budget and expense entries to compare category balances.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.categoryName)
                                .font(.body.weight(.medium))
                            Text("Allocated \(BudgetFormatters.currency(row.allocated)) • Spent \(BudgetFormatters.currency(row.spent))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(BudgetFormatters.currency(row.remaining))
                            .font(.body.weight(.semibold))
                            .foregroundStyle(row.remaining >= 0 ? .green : .red)
                    }

                    if index < rows.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct TopCategoriesCard: View {
    let rows: [ExpenseBreakdown]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Top Expense Categories")
                .font(.headline)

            if rows.isEmpty {
                Text("Add expense entries to see the top three categories.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, item in
                    HStack {
                        Text("#\(index + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .leading)

                        Text(item.categoryName)
                            .font(.body.weight(.medium))

                        Spacer()

                        Text(BudgetFormatters.currency(item.amount))
                            .font(.body.weight(.semibold))
                    }

                    if index < rows.count - 1 {
                        Divider()
                    }
                }
            }
        }
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct EmptyStatsCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Expense Share by Category")
                .font(.headline)
            Text("The chart will appear after at least one expense is recorded in the current session.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
