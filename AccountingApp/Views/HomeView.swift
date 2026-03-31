import SwiftUI

struct HomeView: View {
    @ObservedObject var appState: AppState
    @State private var isShowingSessionDeleteConfirmation = false
    @State private var entryPendingDeletion: BudgetEntry?
    @State private var visibleEntryFeedback: EntrySaveFeedback?
    @State private var isShowingEntryFeedback = false
    @State private var feedbackDismissTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HomeHeaderCard(overview: appState.overview)
                    MainActionsCard(
                        hasCurrentSession: appState.hasActiveSession,
                        onCreateSession: { appState.activeSheet = .newSession },
                        onAddEntry: { appState.activeSheet = .newEntry }
                    )

                    if let overview = appState.overview {
                        SessionSummaryCard(
                            overview: overview,
                            onDeleteSession: { isShowingSessionDeleteConfirmation = true }
                        )
                    }

                    if !appState.recentEntries.isEmpty {
                        RecentEntriesCard(
                            entries: Array(appState.recentEntries.prefix(5)),
                            onDeleteEntry: { entryPendingDeletion = $0 }
                        )
                    }
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Budget Tracker")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Categories") {
                        appState.activeSheet = .categoryManager
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    if appState.hasActiveSession || !(appState.overallStatistics?.sessionRows.isEmpty ?? true) {
                        NavigationLink("Statistics") {
                            StatisticsView(appState: appState)
                        }
                    }
                }
            }
            .sheet(item: $appState.activeSheet) { sheet in
                switch sheet {
                case .newSession:
                    NewSessionView(appState: appState)
                case .newEntry:
                    EntryFormView(appState: appState)
                case .categoryManager:
                    NavigationStack {
                        CategorySettingsView(appState: appState, showsCloseButton: true)
                    }
                }
            }
            .alert("Something went wrong", isPresented: errorBinding) {
                Button("OK", role: .cancel) {
                    appState.dismissError()
                }
            } message: {
                Text(appState.errorMessage ?? "Unknown error")
            }
            .confirmationDialog(
                "Delete current session?",
                isPresented: $isShowingSessionDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Session", role: .destructive) {
                    appState.deleteCurrentSession()
                }
                Button("Cancel", role: .cancel) {
                }
            } message: {
                Text("This removes the current month session and all entries inside it.")
            }
            .confirmationDialog(
                "Delete entry?",
                isPresented: entryDeletionBinding,
                titleVisibility: .visible
            ) {
                if let entry = entryPendingDeletion {
                    Button("Delete \(entry.title)", role: .destructive) {
                        appState.deleteEntry(entry)
                        entryPendingDeletion = nil
                    }
                }
                Button("Cancel", role: .cancel) {
                    entryPendingDeletion = nil
                }
            } message: {
                Text("Deleting an entry immediately updates this session's totals and statistics.")
            }
            .overlay(alignment: .top) {
                if let feedback = visibleEntryFeedback, isShowingEntryFeedback {
                    EntrySavedFeedbackToast(feedback: feedback)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .sensoryFeedback(.success, trigger: appState.entryFeedbackCounter)
            .onChange(of: appState.latestEntryFeedback) { _, feedback in
                presentEntryFeedback(feedback)
            }
            .onAppear {
                appState.refresh()
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { appState.errorMessage != nil },
            set: { newValue in
                if !newValue {
                    appState.dismissError()
                }
            }
        )
    }

    private var entryDeletionBinding: Binding<Bool> {
        Binding(
            get: { entryPendingDeletion != nil },
            set: { newValue in
                if !newValue {
                    entryPendingDeletion = nil
                }
            }
        )
    }

    private func presentEntryFeedback(_ feedback: EntrySaveFeedback?) {
        guard let feedback else {
            return
        }

        feedbackDismissTask?.cancel()
        visibleEntryFeedback = feedback

        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            isShowingEntryFeedback = true
        }

        feedbackDismissTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else {
                return
            }

            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.22)) {
                    isShowingEntryFeedback = false
                }

                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    visibleEntryFeedback = nil
                    appState.clearEntryFeedback()
                }
            }
        }
    }
}

private struct HomeHeaderCard: View {
    let overview: SessionOverview?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This month at a glance")
                .font(.title2.weight(.bold))

            Text(headerText)
                .font(.body)
                .foregroundStyle(.secondary)

            if let overview {
                Label(BudgetFormatters.currency(overview.totalRemaining), systemImage: "banknote")
                    .font(.headline)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color.blue.opacity(0.9), Color.teal.opacity(0.8)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .foregroundStyle(.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var headerText: String {
        if let overview {
            return "Current session: \(overview.session.title). Keep budgets, income, and expenses together in one monthly view."
        }

        return "Create a month session to start tracking allocations, income, and expenses in SQLite."
    }
}

private struct MainActionsCard: View {
    let hasCurrentSession: Bool
    let onCreateSession: () -> Void
    let onAddEntry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button(action: onCreateSession) {
                ActionButtonLabel(
                    title: "Create New Month Session",
                    subtitle: "Open a fresh monthly budget and mark it as current.",
                    systemImage: "calendar.badge.plus"
                )
            }
            .buttonStyle(.plain)

            Button(action: onAddEntry) {
                ActionButtonLabel(
                    title: "Make Entry for Current Session",
                    subtitle: "Add budget allocations, income, or spending.",
                    systemImage: "square.and.pencil"
                )
            }
            .buttonStyle(.plain)
            .disabled(!hasCurrentSession)
            .opacity(hasCurrentSession ? 1 : 0.55)
        }
    }
}

private struct SessionSummaryCard: View {
    let overview: SessionOverview
    let onDeleteSession: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Current Session")
                    .font(.headline)

                Spacer()

                Button(role: .destructive, action: onDeleteSession) {
                    Label("Delete", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderless)
            }

            Text(overview.session.title)
                .font(.title3.weight(.semibold))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                MetricTile(title: "Opening Budget", value: BudgetFormatters.currency(overview.session.openingBudget), tint: .blue)
                MetricTile(title: "Income", value: BudgetFormatters.currency(overview.totalIncome), tint: .green)
                MetricTile(title: "Expenses", value: BudgetFormatters.currency(overview.totalExpenses), tint: .red)
                MetricTile(title: "Allocated", value: BudgetFormatters.currency(overview.totalAllocated), tint: .orange)
            }
        }
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct RecentEntriesCard: View {
    let entries: [BudgetEntry]
    let onDeleteEntry: (BudgetEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Recent Entries")
                .font(.headline)

            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title)
                            .font(.body.weight(.medium))
                        Text("\(entry.kind.label) • \(entry.category)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text(BudgetFormatters.currency(entry.amount))
                            .font(.body.weight(.semibold))
                        Text(entry.entryDate.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button(role: .destructive) {
                            onDeleteEntry(entry)
                        } label: {
                            Label("Delete", systemImage: "trash")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderless)
                    }
                }

                if index < entries.count - 1 {
                    Divider()
                }
            }
        }
        .padding(20)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct ActionButtonLabel: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.title2)
                .frame(width: 44, height: 44)
                .background(Color.accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(18)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(tint.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct EntrySavedFeedbackToast: View {
    let feedback: EntrySaveFeedback

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .symbolEffect(.bounce, value: feedback.id)

            VStack(alignment: .leading, spacing: 4) {
                Text("Transaction Saved")
                    .font(.headline.weight(.semibold))
                Text("\(feedback.categoryName) • \(BudgetFormatters.currency(feedback.amount))")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.88))
            }

            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.green.opacity(0.95), Color.teal.opacity(0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .padding(.horizontal, 20)
        .shadow(color: .black.opacity(0.15), radius: 18, y: 10)
    }
}
