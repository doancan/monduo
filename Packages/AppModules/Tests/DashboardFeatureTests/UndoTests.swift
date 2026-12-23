import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
struct UndoTests {
    let store = HouseholdStore(AccountTests.household())

    @Test func finishingShoppingCanBeTakenBackCompletely() {
        store.stock = [
            StockItem(name: "Süt", quantity: 1, unit: "litre", minimum: 1, place: "", symbol: "cup")
        ]
        store.addToList(store.stock[0])
        store.addToList(name: "Ekmek")
        for entry in store.shopping { store.toggleCart(entry) }
        let bought = store.shopping
        store.finishShopping(
            addToStock: Set(bought.map(\.id)), total: 200, from: AccountTests.bank)
        #expect(store.stock[0].quantity == 2)
        // Something added by someone else in the meantime stays.
        store.shopping.append(
            ShoppingEntry(name: "Peynir", quantity: "", category: "", addedBy: store.me))

        store.undoLast()
        #expect(store.stock[0].quantity == 1)
        #expect(Set(store.shopping.map(\.name)) == ["Süt", "Ekmek", "Peynir"])
        #expect(store.shopping.filter(\.isInCart).count == 2)
        #expect(store.expenses.isEmpty)
        #expect(store.cashOnHand == 1_000)
    }

    @Test func finishingWithoutATotalCanBeTakenBack() {
        store.addToList(name: "Ekmek")
        store.toggleCart(store.shopping[0])
        store.finishShopping(addToStock: [], total: 0)
        store.undoLast()
        #expect(store.shopping.map(\.name) == ["Ekmek"])
    }

    @Test func aListItemComesBackWhereItWas() {
        for name in ["Süt", "Ekmek", "Peynir"] { store.addToList(name: name) }
        store.remove(store.shopping[1])
        #expect(store.undo != nil)
        store.undoLast()
        #expect(store.shopping.map(\.name) == ["Süt", "Ekmek", "Peynir"])
        #expect(store.undo == nil)
    }

    @Test func aStatementPaidByMistakeComesBack() {
        let statement = CardStatement(bank: "Banka", amount: 300, due: .now)
        store.statements = [statement]
        store.markPaid(statement, from: AccountTests.bank)
        #expect(store.cashOnHand == 700)
        store.undoLast()
        #expect(store.statements == [statement])
        #expect(store.snapshot.statements.map(\.paidOn) == [nil])
        #expect(store.cashOnHand == 1_000)
    }

    @Test func onlyTheLastStepIsTakenBack() {
        store.addExpense(title: "Bir", amount: 1, category: "Market")
        store.addExpense(title: "İki", amount: 2, category: "Market")
        store.undoLast()
        store.undoLast()
        #expect(store.expenses.map(\.title) == ["Bir"])
    }
}
