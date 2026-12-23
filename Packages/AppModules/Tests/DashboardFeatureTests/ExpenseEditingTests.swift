import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
struct ExpenseEditingTests {
    private func store() -> HouseholdStore {
        let store = HouseholdStore(HouseholdSessionTests.household())
        store.addAccount(name: "Vadesiz", kind: .bank, balance: 1_000, isPersonal: false)
        store.addAccount(name: "Cüzdan", kind: .cash, balance: 500, isPersonal: false)
        return store
    }

    @Test func correctingTheAmountCorrectsTheBalance() {
        let store = store()
        store.addExpense(
            title: "Migros", amount: 800, category: "Market", from: store.accounts[0].id)
        #expect(store.cashOnHand == 700)
        var expense = store.expenses[0]
        expense.amount = 80
        expense.title = "Şok"
        store.update(expense)
        #expect(store.cashOnHand == 1_420)
        #expect(store.spentThisMonth == 80)
        #expect(store.expenses.map(\.title) == ["Şok"])
    }

    @Test func movingToAnotherAccountMovesTheMoney() {
        let store = store()
        store.addExpense(
            title: "Fırın", amount: 100, category: "Market", from: store.accounts[0].id)
        var expense = store.expenses[0]
        expense.accountID = store.accounts[1].id
        store.update(expense)
        #expect(store.accounts.map(\.balance) == [1_000, 400])
    }

    @Test func aPersonalExpenseIsAlwaysTheMembersOwn() {
        let store = store()
        store.addExpense(title: "Kitap", amount: 100, category: "Market")
        var expense = store.expenses[0]
        expense.paidBy = .former
        expense.visibility = .personal
        store.update(expense)
        #expect(store.expenses[0].paidBy == store.me)
        #expect(store.spentThisMonth == 0)
    }

    @Test func anInstalmentPurchaseKeepsItsPlanInStep() {
        let store = store()
        store.addInstallmentPurchase(
            title: "Buzdolabı", total: 600, count: 6, card: "Kart", category: "Market",
            visibility: .household, paidBy: nil, date: .now)
        var expense = store.expenses[0]
        expense.title = "Çamaşır makinesi"
        expense.visibility = .personal
        // The amount belongs to the plan and is not changed here.
        expense.amount = 5
        store.update(expense)
        #expect(store.installments.map(\.title) == ["Çamaşır makinesi"])
        #expect(store.installments.map(\.visibility) == [.personal])
        #expect(store.expenses[0].amount == 100)
    }

    @Test func aDeletedExpenseIsNotBroughtBackByAnOpenEditor() {
        let store = store()
        store.addExpense(title: "Migros", amount: 80, category: "Market")
        let expense = store.expenses[0]
        store.delete(expense)
        store.update(expense)
        #expect(store.expenses.isEmpty)
    }
}
