import SwiftUI

struct EntryFormView: View {
    @ObservedObject var appState: AppState

    @Environment(\.dismiss) private var dismiss
    @State private var draft = EntryDraft()
    @State private var budgetWarning: BudgetOverrunWarning?

    var body: some View {
        NavigationStack {
            Form {
                Section("Entry Type") {
                    Picker("Kind", selection: $draft.kind) {
                        ForEach(EntryKind.allCases) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Details") {
                    categoryPicker

                    TextField(
                        amountLabel,
                        value: $draft.amount,
                        format: .currency(code: BudgetFormatters.currencyCode)
                    )
                    .keyboardType(.decimalPad)

                    TextField(titleLabel, text: $draft.title, prompt: Text(titlePrompt))

                    DatePicker("Date", selection: $draft.entryDate, displayedComponents: [.date])
                }

                Section {
                    NavigationLink("Manage Categories") {
                        CategorySettingsView(appState: appState, showsCloseButton: false)
                    }
                } footer: {
                    Text("Expense and budget entries use the same spending categories so you can compare allocation against spending.")
                }

                Section("Notes") {
                    TextField("Optional notes", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...5)
                }
            }
            .navigationTitle("New Entry")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: handleSaveTapped)
                        .disabled(draft.amount <= 0 || draft.categoryName.isEmpty)
                }
            }
            .alert("This entry exceeds the category budget", isPresented: budgetWarningBinding) {
                Button("Cancel", role: .cancel) {
                    budgetWarning = nil
                }
                Button("Save Anyway", role: .destructive) {
                    persistEntry()
                }
            } message: {
                if let budgetWarning {
                    Text(
                        "Allocated \(BudgetFormatters.currency(budgetWarning.allocated)) to \(budgetWarning.categoryName). "
                        + "You have already spent \(BudgetFormatters.currency(budgetWarning.spent)). "
                        + "Saving this expense would put the category \(BudgetFormatters.currency(budgetWarning.overrunAmount)) over budget."
                    )
                }
            }
            .onAppear(perform: syncDraftCategories)
            .onChange(of: draft.kind) { _, _ in
                syncDraftCategories()
            }
            .onReceive(appState.$expenseCategories) { _ in
                syncDraftCategories()
            }
            .onReceive(appState.$incomeCategories) { _ in
                syncDraftCategories()
            }
        }
    }

    @ViewBuilder
    private var categoryPicker: some View {
        switch draft.kind {
        case .expense, .allocation:
            Picker("Category", selection: $draft.expenseCategoryName) {
                ForEach(appState.expenseCategories) { category in
                    Text(category.name).tag(category.name)
                }
            }
        case .income:
            Picker("Category", selection: $draft.incomeCategoryName) {
                ForEach(appState.incomeCategories) { category in
                    Text(category.name).tag(category.name)
                }
            }
        }
    }

    private var budgetWarningBinding: Binding<Bool> {
        Binding(
            get: { budgetWarning != nil },
            set: { newValue in
                if !newValue {
                    budgetWarning = nil
                }
            }
        )
    }

    private var amountLabel: String {
        switch draft.kind {
        case .expense:
            "Amount Spent"
        case .income:
            "Income Amount"
        case .allocation:
            "Budget Amount"
        }
    }

    private var titleLabel: String {
        switch draft.kind {
        case .expense:
            "Description"
        case .income:
            "Source"
        case .allocation:
            "Label"
        }
    }

    private var titlePrompt: String {
        switch draft.kind {
        case .expense:
            "Example: Weekly shopping"
        case .income:
            "Example: March paycheck"
        case .allocation:
            "Example: Groceries plan"
        }
    }

    private func handleSaveTapped() {
        if let warning = appState.budgetOverrunWarning(for: draft) {
            budgetWarning = BudgetOverrunWarning(
                categoryName: warning.categoryName,
                allocated: warning.allocated,
                spent: warning.spent,
                incomingExpense: draft.amount
            )
            return
        }

        persistEntry()
    }

    private func persistEntry() {
        if appState.addEntry(draft) {
            dismiss()
        }
    }

    private func syncDraftCategories() {
        draft.syncCategories(
            expenseCategories: appState.expenseCategories,
            incomeCategories: appState.incomeCategories
        )
    }
}
