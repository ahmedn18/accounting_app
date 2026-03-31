import SwiftUI

struct NewSessionView: View {
    let appState: AppState

    @Environment(\.dismiss) private var dismiss
    @State private var month = Date()
    @State private var openingBudget = 0.0

    var body: some View {
        NavigationStack {
            Form {
                Section("Month Session") {
                    DatePicker("Month", selection: $month, displayedComponents: [.date])
                    TextField(
                        "Opening Budget",
                        value: $openingBudget,
                        format: .currency(code: BudgetFormatters.currencyCode)
                    )
                    .keyboardType(.decimalPad)
                }

                Section("What this does") {
                    Text("A month session becomes the current working budget. Every new entry will be attached to this session until another month is created.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New Month Session")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: saveSession)
                        .disabled(openingBudget < 0)
                }
            }
        }
    }

    private func saveSession() {
        appState.createSession(month: month, openingBudget: openingBudget)
        dismiss()
    }
}

#Preview {
    NewSessionView(appState: AppState(databaseFactory: { try SQLiteDatabase(fileName: "preview-new-session.sqlite") }))
}
