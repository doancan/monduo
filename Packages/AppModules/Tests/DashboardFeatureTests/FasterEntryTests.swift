import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
struct FasterEntryTests {
    let store = HouseholdStore(AccountTests.household())

    // MARK: Bills

    @Test func aBillIsPaidWithItsRealAmount() {
        let bill = Subscription(
            name: "Elektrik", amount: 400, day: Calendar.current.component(.day, from: .now),
            symbol: "bolt")
        store.subscriptions = [bill]
        store.markPaid(bill, amount: 525, from: AccountTests.bank)
        #expect(store.expenses.map(\.amount) == [525])
        #expect(store.cashOnHand == 475)
        // The best guess for next month.
        #expect(store.subscriptions[0].amount == 525)

        store.undoLast()
        #expect(store.subscriptions == [bill])
        #expect(store.cashOnHand == 1_000)
    }

    // MARK: Merchants

    @Test func aKnownMerchantBringsItsCategory() {
        store.addExpense(title: "Şok Market", amount: 90, category: "Market")
        #expect(store.usualCategory(for: "ŞOK MARKET ") == "Market")
        #expect(store.usualCategory(for: "Şok") == nil)
        #expect(store.usualCategory(for: " ") == nil)
    }

    @Test func aCategoryThatIsGoneIsNotSuggested() {
        store.addExpense(title: "Kırtasiye", amount: 90, category: "Okul")
        #expect(store.usualCategory(for: "Kırtasiye") == nil)
    }

    // MARK: Usual products

    private func buy(_ names: String...) {
        for name in names { store.addToList(name: name) }
        for entry in store.shopping { store.toggleCart(entry) }
        store.finishShopping(addToStock: [], total: 0)
    }

    @Test func whatIsBoughtMostIsOfferedFirst() {
        #expect(store.usuals.isEmpty)
        buy("Süt", "Ekmek")
        buy("ekmek", "Muz")
        #expect(store.usuals.first == "Ekmek")
        #expect(Set(store.usuals) == ["Ekmek", "Süt", "Muz"])
        store.undoLast()
        #expect(Set(store.usuals) == ["Ekmek", "Süt"])
    }

    @Test func aCacheFromAnOlderVersionStillOpens() throws {
        let unsent = [HouseholdChange.delete(.shopping, UUID())]
        let cached = CachedHousehold(snapshot: AccountTests.household(), unsent: unsent)
        var object = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(cached)) as? [String: Any])
        object["purchases"] = nil
        let old = try JSONDecoder().decode(
            CachedHousehold.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.unsent == unsent)
        #expect(old.purchases == nil)
    }

    // MARK: What is left

    @Test func addingAnExpenseTellsWhatIsLeft() throws {
        store.categories[0].limit = 1_000
        store.hidesAmounts = false
        store.addExpense(title: "Migros", amount: 300, category: "Market")
        #expect(try #require(store.undo).message.contains(Decimal(700).lira))
        store.addExpense(title: "Kitap", amount: 10, category: "Market", visibility: .personal)
        #expect(try #require(store.undo).message.contains(Decimal(700).lira) == false)
    }

    // MARK: One receipt, several categories

    @Test func aReceiptIsSplitIntoCategories() {
        store.addSplitExpense(
            title: "Migros", total: 500, category: "Market",
            parts: [
                .init(category: "Temizlik", amount: 120), .init(category: "Bebek", amount: 80),
            ],
            from: AccountTests.bank)
        #expect(Set(store.expenses.map(\.category)) == ["Market", "Temizlik", "Bebek"])
        #expect(store.expenses.first { $0.category == "Market" }?.amount == 300)
        #expect(store.expenses.allSatisfy { $0.title == "Migros" })
        #expect(store.cashOnHand == 500)

        store.undoLast()
        #expect(store.expenses.isEmpty)
        #expect(store.cashOnHand == 1_000)
    }

    @Test func partsNeverExceedTheReceipt() {
        store.addSplitExpense(
            title: "Migros", total: 100, category: "Market",
            parts: [.init(category: "Temizlik", amount: 120)])
        #expect(store.expenses.isEmpty)
    }

    @Test func aReceiptFullyGivenAwayLeavesNothingInTheFirstCategory() {
        store.addSplitExpense(
            title: "Migros", total: 100, category: "Market",
            parts: [.init(category: "Temizlik", amount: 100)])
        #expect(store.expenses.map(\.category) == ["Temizlik"])
    }

    // MARK: Correcting a list item

    @Test func correctingAListItemSendsOnlyTheCorrection() {
        store.addToList(name: "Süt", quantity: "1", category: Aisle.dairy.title)
        store.toggleCart(store.shopping[0])
        let before = store.snapshot
        let entry = store.shopping[0]
        store.update(
            entry, name: " Yarım yağlı süt ", quantity: "2 litre", category: Aisle.dairy.title)
        #expect(
            store.snapshot.changes(from: before) == [
                .editListItem(
                    entry.id, name: "Yarım yağlı süt", quantity: "2 litre",
                    category: Aisle.dairy.rawValue)
            ])
        store.update(entry, name: "  ", quantity: "", category: Aisle.dairy.title)
        #expect(store.shopping[0].name == "Yarım yağlı süt")
    }
}
