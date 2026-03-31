import SwiftUI

struct CategorySettingsView: View {
    @ObservedObject var appState: AppState
    let showsCloseButton: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var editorState: CategoryEditorState?
    @State private var categoryPendingDeletion: CategoryDefinition?

    var body: some View {
        List {
            categorySection(
                title: "Spending and Budget",
                description: "These categories are shared by expense and budget-allocation entries.",
                categories: appState.expenseCategories,
                kind: .expense
            )

            categorySection(
                title: "Income",
                description: "These categories are used when recording paychecks, savings, and other income.",
                categories: appState.incomeCategories,
                kind: .income
            )
        }
        .navigationTitle("Categories")
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
        .sheet(item: $editorState) { state in
            NavigationStack {
                CategoryEditorView(state: state) { name in
                    switch state.mode {
                    case let .create(kind):
                        return appState.createCategory(name: name, kind: kind)
                    case let .rename(category):
                        return appState.renameCategory(category, to: name)
                    }
                }
            }
        }
        .confirmationDialog(
            "Delete category?",
            isPresented: deleteCategoryBinding,
            titleVisibility: .visible
        ) {
            if let categoryPendingDeletion {
                Button("Delete \(categoryPendingDeletion.name)", role: .destructive) {
                    appState.deleteCategory(categoryPendingDeletion)
                    self.categoryPendingDeletion = nil
                }
            }

            Button("Cancel", role: .cancel) {
                categoryPendingDeletion = nil
            }
        } message: {
            Text("Existing history stays in old entries and reports. This only removes the category from future entry pickers.")
        }
        .alert("Something went wrong", isPresented: errorBinding) {
            Button("OK", role: .cancel) {
                appState.dismissError()
            }
        } message: {
            Text(appState.errorMessage ?? "Unknown error")
        }
    }

    private var deleteCategoryBinding: Binding<Bool> {
        Binding(
            get: { categoryPendingDeletion != nil },
            set: { newValue in
                if !newValue {
                    categoryPendingDeletion = nil
                }
            }
        )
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

    @ViewBuilder
    private func categorySection(
        title: String,
        description: String,
        categories: [CategoryDefinition],
        kind: CategoryKind
    ) -> some View {
        Section {
            ForEach(categories) { category in
                Button {
                    editorState = .rename(category)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(category.name)
                                .foregroundStyle(.primary)
                            Text("Tap to rename")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "pencil")
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        categoryPendingDeletion = category
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        } header: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    editorState = .create(kind)
                } label: {
                    Label("Add", systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderless)
            }
        }
    }
}

private struct CategoryEditorView: View {
    let state: CategoryEditorState
    let onSave: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var name: String

    init(state: CategoryEditorState, onSave: @escaping (String) -> Bool) {
        self.state = state
        self.onSave = onSave
        _name = State(initialValue: state.initialName)
    }

    var body: some View {
        Form {
            Section(state.formDescription) {
                TextField("Category name", text: $name)
                    .textInputAutocapitalization(.words)
            }
        }
        .navigationTitle(state.title)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    if onSave(name) {
                        dismiss()
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

private struct CategoryEditorState: Identifiable {
    enum Mode {
        case create(CategoryKind)
        case rename(CategoryDefinition)
    }

    let id = UUID()
    let mode: Mode

    static func create(_ kind: CategoryKind) -> CategoryEditorState {
        CategoryEditorState(mode: .create(kind))
    }

    static func rename(_ category: CategoryDefinition) -> CategoryEditorState {
        CategoryEditorState(mode: .rename(category))
    }

    var title: String {
        switch mode {
        case let .create(kind):
            return "Add \(kind == .expense ? "Spending" : "Income") Category"
        case .rename:
            return "Rename Category"
        }
    }

    var initialName: String {
        switch mode {
        case .create:
            return ""
        case let .rename(category):
            return category.name
        }
    }

    var formDescription: String {
        switch mode {
        case .create(.expense):
            return "This category will be available for both expense and budget entries."
        case .create(.income):
            return "This category will be available for income entries."
        case .rename:
            return "Renaming a category updates historical entries that already use it."
        }
    }
}
