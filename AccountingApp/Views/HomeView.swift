import SwiftUI

private enum DashboardTab: Hashable {
    case home
    case monthAtGlance
    case currentSession
    case recentEntries
    case statistics

    var title: String {
        switch self {
        case .home:
            "Home"
        case .monthAtGlance:
            "Month at a glance"
        case .currentSession:
            "Current session"
        case .recentEntries:
            "Recent entries"
        case .statistics:
            "Statistics"
        }
    }

    var systemImage: String {
        switch self {
        case .home:
            "house.fill"
        case .monthAtGlance:
            "calendar"
        case .currentSession:
            "wallet.pass.fill"
        case .recentEntries:
            "clock.fill"
        case .statistics:
            "chart.pie.fill"
        }
    }
}

struct HomeView: View {
    @ObservedObject var appState: AppState
    @State private var selectedTab: DashboardTab = .home
    @State private var sessionPendingDeletion: MonthSession?
    @State private var entryPendingDeletion: BudgetEntry?
    @State private var visibleEntryFeedback: EntrySaveFeedback?
    @State private var isShowingEntryFeedback = false
    @State private var feedbackDismissTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedTab) {
                DashboardScrollPage {
                    MainActionsCard(
                        hasCurrentSession: appState.hasActiveSession,
                        onCreateSession: { appState.activeSheet = .newSession },
                        onAddEntry: { appState.activeSheet = .newEntry }
                    )
                }
                .navigationTitle("Home")
                .tag(DashboardTab.home)
                .tabItem {
                    Label("Home", systemImage: DashboardTab.home.systemImage)
                }

                DashboardScrollPage {
                    HomeHeaderCard(overview: appState.overview)
                }
                .navigationTitle("Month at a glance")
                .tag(DashboardTab.monthAtGlance)
                .tabItem {
                    Label("At a glance", systemImage: DashboardTab.monthAtGlance.systemImage)
                }

                DashboardScrollPage {
                    if let overview = appState.overview {
                        SessionSummaryCard(
                            overview: overview,
                            onDeleteSession: { sessionPendingDeletion = overview.session }
                        )
                    } else {
                        HomePlaceholderCard(
                            title: "Current Session",
                            message: "Create a month session to unlock this section."
                        )
                    }

                    if !appState.sessions.isEmpty {
                        SessionsLibraryCard(
                            sessions: appState.sessions,
                            onSetCurrent: { appState.setCurrentSession($0) },
                            onDeleteSession: { sessionPendingDeletion = $0 }
                        )
                    }
                }
                .navigationTitle("Sessions")
                .tag(DashboardTab.currentSession)
                .tabItem {
                    Label("Session", systemImage: DashboardTab.currentSession.systemImage)
                }

                DashboardScrollPage {
                    if !appState.recentEntries.isEmpty {
                        RecentEntriesCard(
                            entries: Array(appState.recentEntries.prefix(5)),
                            onDeleteEntry: { entryPendingDeletion = $0 }
                        )
                    } else {
                        HomePlaceholderCard(
                            title: "Recent Entries",
                            message: "Your last five entries will appear here after you save them."
                        )
                    }
                }
                .navigationTitle("Recent entries")
                .tag(DashboardTab.recentEntries)
                .tabItem {
                    Label("Recent", systemImage: DashboardTab.recentEntries.systemImage)
                }

                StatisticsView(appState: appState)
                    .tag(DashboardTab.statistics)
                    .tabItem {
                        Label("Statistics", systemImage: DashboardTab.statistics.systemImage)
                    }
            }
            .toolbar {
                if selectedTab != .statistics {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Categories") {
                            appState.activeSheet = .categoryManager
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
                sessionDeletionTitle,
                isPresented: sessionDeletionBinding,
                titleVisibility: .visible
            ) {
                if let session = sessionPendingDeletion {
                    Button("Delete \(session.title)", role: .destructive) {
                        appState.deleteSession(session)
                        sessionPendingDeletion = nil
                    }
                }
                Button("Cancel", role: .cancel) {
                    sessionPendingDeletion = nil
                }
            } message: {
                Text(sessionDeletionMessage)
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

    private var sessionDeletionBinding: Binding<Bool> {
        Binding(
            get: { sessionPendingDeletion != nil },
            set: { newValue in
                if !newValue {
                    sessionPendingDeletion = nil
                }
            }
        )
    }

    private var sessionDeletionTitle: String {
        sessionPendingDeletion?.isCurrent == true ? "Delete current session?" : "Delete session?"
    }

    private var sessionDeletionMessage: String {
        guard let session = sessionPendingDeletion else {
            return "This removes the selected month session and all entries inside it."
        }

        if session.isCurrent {
            return "This removes \(session.title) and all entries inside it. The newest remaining session will become current."
        }

        return "This removes \(session.title) and all entries inside it."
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

private struct DashboardScrollPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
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
                    systemImage: "calendar.badge.plus",
                    gradientColors: [Color.blue.opacity(0.94), Color.teal.opacity(0.88)]
                )
            }
            .buttonStyle(.plain)

            Button(action: onAddEntry) {
                ActionButtonLabel(
                    title: "Make Entry for Current Session",
                    subtitle: "Add budget allocations, income, or spending.",
                    systemImage: "square.and.pencil",
                    gradientColors: [Color.indigo.opacity(0.9), Color.cyan.opacity(0.82)]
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

private struct SessionsLibraryCard: View {
    let sessions: [MonthSession]
    let onSetCurrent: (MonthSession) -> Void
    let onDeleteSession: (MonthSession) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("All Sessions")
                .font(.headline)

            ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(session.title)
                                .font(.body.weight(.semibold))

                            if session.isCurrent {
                                Text("Current")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.blue)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.blue.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }

                        Text("Opening budget \(BudgetFormatters.currency(session.openingBudget))")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("Created \(session.createdAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 8) {
                        if !session.isCurrent {
                            Button {
                                onSetCurrent(session)
                            } label: {
                                Label("Set Current", systemImage: "checkmark.circle")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.blue)
                        }

                        Button(role: .destructive) {
                            onDeleteSession(session)
                        } label: {
                            Label("Delete", systemImage: "trash")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderless)
                    }
                }

                if index < sessions.count - 1 {
                    Divider()
                }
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

private struct HomePlaceholderCard: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            Text(message)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct ActionButtonLabel: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let gradientColors: [Color]

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.88))
            }

            Spacer()
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.95), lineWidth: 1.2)
        )
        .shadow(color: gradientColors.first?.opacity(0.24) ?? .clear, radius: 16, y: 10)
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
