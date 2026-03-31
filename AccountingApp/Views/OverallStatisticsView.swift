import Charts
import SwiftUI

struct OverallStatisticsView: View {
    let statistics: OverallStatisticsSnapshot

    @State private var selectedCategoryName: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                OverallStatisticsIntroCard(
                    sessionCount: statistics.sessionRows.count,
                    categoryCount: statistics.categories.count
                )

                if statistics.sessionRows.isEmpty || statistics.categories.isEmpty {
                    OverallStatisticsEmptyState()
                } else {
                    CategorySessionMatrixCard(
                        statistics: statistics,
                        selectedCategoryName: $selectedCategoryName
                    )

                    if let selectedCategoryName {
                        CategoryTimelineCard(
                            categoryName: selectedCategoryName,
                            points: statistics.timeline(for: selectedCategoryName)
                        )
                    }
                }
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Overall Statistics")
        .onAppear {
            if selectedCategoryName == nil {
                selectedCategoryName = statistics.categories.first
            }
        }
        .onChange(of: statistics.categories) { _, categories in
            if let selectedCategoryName, categories.contains(selectedCategoryName) {
                return
            }

            self.selectedCategoryName = categories.first
        }
    }
}

private struct OverallStatisticsIntroCard: View {
    let sessionCount: Int
    let categoryCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Budget Timeline")
                .font(.title3.weight(.bold))
            Text("Compare how much was spent in each category across every month session, then tap a category to see its spending versus budget trend.")
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                OverviewMetricPill(title: "Sessions", value: "\(sessionCount)")
                OverviewMetricPill(title: "Categories", value: "\(categoryCount)")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct CategorySessionMatrixCard: View {
    let statistics: OverallStatisticsSnapshot
    @Binding var selectedCategoryName: String?

    private let sessionColumnWidth: CGFloat = 144
    private let categoryColumnWidth: CGFloat = 124

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Spent by Category and Session")
                .font(.headline)

            ScrollView(.horizontal, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        headerCell("Session", width: sessionColumnWidth, isSelected: false)

                        ForEach(statistics.categories, id: \.self) { categoryName in
                            Button {
                                selectedCategoryName = categoryName
                            } label: {
                                headerCell(
                                    categoryName,
                                    width: categoryColumnWidth,
                                    isSelected: selectedCategoryName == categoryName
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    ForEach(statistics.sessionRows) { row in
                        HStack(spacing: 0) {
                            sessionCell(row.session.title, width: sessionColumnWidth)

                            ForEach(statistics.categories, id: \.self) { categoryName in
                                let spent = row.spentByCategory[categoryName, default: 0]

                                Button {
                                    selectedCategoryName = categoryName
                                } label: {
                                    valueCell(
                                        spent,
                                        width: categoryColumnWidth,
                                        isSelected: selectedCategoryName == categoryName
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color(.separator), lineWidth: 0.6)
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func headerCell(_ title: String, width: CGFloat, isSelected: Bool) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(isSelected ? .white : .primary)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .frame(width: width, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .background(isSelected ? Color.accentColor : Color(.secondarySystemBackground))
    }

    private func sessionCell(_ title: String, width: CGFloat) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .frame(width: width, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .background(Color(.systemBackground))
            .overlay(alignment: .bottom) {
                Divider()
            }
    }

    private func valueCell(_ amount: Double, width: CGFloat, isSelected: Bool) -> some View {
        Text(BudgetFormatters.currency(amount))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
            .frame(width: width, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .background(isSelected ? Color.accentColor.opacity(0.08) : Color(.systemBackground))
            .overlay(alignment: .bottom) {
                Divider()
            }
    }
}

private struct CategoryTimelineCard: View {
    let categoryName: String
    let points: [CategoryTimelinePoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(categoryName)
                .font(.headline)
            Text("Spent versus allocated budget over time. Tap another category in the table to change this chart.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Chart {
                ForEach(points) { point in
                    LineMark(
                        x: .value("Month", point.session.monthStart),
                        y: .value("Spent", point.spent),
                        series: .value("Series", "Spent")
                    )
                    .lineStyle(StrokeStyle(lineWidth: 3))
                    .foregroundStyle(.red)

                    PointMark(
                        x: .value("Month", point.session.monthStart),
                        y: .value("Spent", point.spent)
                    )
                    .foregroundStyle(.red)
                }

                ForEach(points) { point in
                    LineMark(
                        x: .value("Month", point.session.monthStart),
                        y: .value("Budget", point.allocated),
                        series: .value("Series", "Budget")
                    )
                    .lineStyle(StrokeStyle(lineWidth: 3, dash: [8, 5]))
                    .foregroundStyle(.blue)

                    PointMark(
                        x: .value("Month", point.session.monthStart),
                        y: .value("Budget", point.allocated)
                    )
                    .foregroundStyle(.blue)
                }
            }
            .frame(height: 260)
            .chartLegend(position: .bottom, alignment: .leading)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: max(points.count, 2))) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(format: .dateTime.month(.abbreviated).year())
                }
            }

            VStack(spacing: 10) {
                ForEach(points.reversed()) { point in
                    HStack {
                        Text(point.session.title)
                            .font(.subheadline.weight(.medium))

                        Spacer()

                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Spent \(BudgetFormatters.currency(point.spent))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("Budget \(BudgetFormatters.currency(point.allocated))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct OverallStatisticsEmptyState: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Overall view will appear after you create sessions and record category activity.")
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct OverviewMetricPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.weight(.bold))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.accentColor.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
