import SwiftUI

struct EntryFormView: View {
    @ObservedObject var appState: AppState

    @Environment(\.dismiss) private var dismiss
    @State private var draft = EntryDraft()
    @State private var overBudgetImpact: BudgetOverrunWarning?
    @State private var remainingBudgetImpact: BudgetOverrunWarning?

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
            .alert("This transaction exceeds the budget", isPresented: overBudgetBinding) {
                Button("Cancel", role: .cancel) {
                    overBudgetImpact = nil
                }
                Button("Save Anyway", role: .destructive) {
                    persistEntryAndDismiss()
                }
            } message: {
                if let overBudgetImpact {
                    Text(
                        "Allocated \(BudgetFormatters.currency(overBudgetImpact.allocated)) to \(overBudgetImpact.categoryName). "
                        + "You have already spent \(BudgetFormatters.currency(overBudgetImpact.spent)). "
                        + "Saving this expense would put the category \(BudgetFormatters.currency(overBudgetImpact.overrunAmount)) over budget."
                    )
                }
            }
            .alert("Budget Remaining", isPresented: remainingBudgetBinding) {
                Button("OK") {
                    remainingBudgetImpact = nil
                    dismiss()
                }
            } message: {
                if let remainingBudgetImpact {
                    Text(
                        "\(remainingBudgetImpact.categoryName) has \(BudgetFormatters.currency(max(remainingBudgetImpact.remainingAfterExpense, 0))) remaining, "
                        + "which is \(BudgetFormatters.percentage(remainingBudgetImpact.remainingPercentage)) of the allocated budget."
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

    private var overBudgetBinding: Binding<Bool> {
        Binding(
            get: { overBudgetImpact != nil },
            set: { newValue in
                if !newValue {
                    overBudgetImpact = nil
                }
            }
        )
    }

    private var remainingBudgetBinding: Binding<Bool> {
        Binding(
            get: { remainingBudgetImpact != nil },
            set: { newValue in
                if !newValue {
                    remainingBudgetImpact = nil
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
        if draft.kind == .expense, let impact = appState.expenseBudgetImpact(for: draft) {
            let resolvedImpact = BudgetOverrunWarning(
                categoryName: impact.categoryName,
                allocated: impact.allocated,
                spent: impact.spent,
                incomingExpense: draft.amount
            )

            if resolvedImpact.isOverBudget {
                overBudgetImpact = resolvedImpact
                return
            }

            if appState.addEntry(draft) {
                remainingBudgetImpact = resolvedImpact
            }
            return
        }

        persistEntryAndDismiss()
    }

    private func persistEntryAndDismiss() {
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
