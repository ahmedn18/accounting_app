import SwiftUI

struct EntryFormView: View {
    let appState: AppState

    @Environment(\.dismiss) private var dismiss
    @State private var draft = EntryDraft()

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
                    Button("Save", action: saveEntry)
                        .disabled(draft.amount <= 0)
                }
            }
        }
    }

    @ViewBuilder
    private var categoryPicker: some View {
        switch draft.kind {
        case .expense, .allocation:
            Picker("Category", selection: $draft.expenseCategory) {
                ForEach(ExpenseCategory.allCases) { category in
                    Text(category.rawValue).tag(category)
                }
            }
        case .income:
            Picker("Category", selection: $draft.incomeCategory) {
                ForEach(IncomeCategory.allCases) { category in
                    Text(category.rawValue).tag(category)
                }
            }
        }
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

    private func saveEntry() {
        appState.addEntry(draft)
        dismiss()
    }
}

#Preview {
    EntryFormView(appState: AppState(databaseFactory: { try SQLiteDatabase(fileName: "preview-entry.sqlite") }))
}
