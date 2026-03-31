import Testing
@testable import AccountingApp

struct AccountingAppTests {
    @Test
    func draftUsesCategoryBasedDefaultTitle() {
        var draft = EntryDraft()
        draft.kind = .income
        draft.incomeCategory = .paycheck

        #expect(draft.normalizedTitle == "Paycheck")
        #expect(draft.categoryName == "Paycheck")
    }
}
