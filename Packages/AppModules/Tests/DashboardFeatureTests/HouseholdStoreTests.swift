import Foundation
import SwiftUI
import Testing

@testable import DashboardFeature

@MainActor
@Suite("Household store")
struct HouseholdStoreTests {
    let elif = Member(name: "Elif", role: "Sahip", color: .indigo)
    let can = Member(name: "Can", role: "Üye", color: .brown)

    func makeStore() -> HouseholdStore {
        let store = HouseholdStore(householdName: "Ev", members: [elif, can])
        store.categories = [BudgetCategory(name: "Market", symbol: "cart", spent: 0, limit: 1_000)]
        return store
    }

    func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(
            Calendar.current.date(from: DateComponents(year: year, month: month, day: day)))
    }

    // MARK: Instalments

    @Test func theFirstInstalmentCarriesTheRemainder() {
        #expect(
            Installment.shares(of: 1_000, count: 3) == [
                Decimal(string: "333.34"), Decimal(string: "333.33"), Decimal(string: "333.33"),
            ])
        #expect(Installment.shares(of: 500, count: 1) == [500])
    }

    @Test func undoingAnInstalmentPurchaseRemovesItsPlanAndSpending() {
        let store = makeStore()
        store.addInstallmentPurchase(
            title: "Mikser", total: 1_000, count: 3, card: "Kart", category: "Market",
            visibility: .household, paidBy: nil, date: .now)
        #expect(store.installments.count == 1)
        #expect(store.spentThisMonth == Decimal(string: "333.34"))

        store.undoLastAdded()

        #expect(store.installments.isEmpty)
        #expect(store.expenses.isEmpty)
        #expect(store.spentThisMonth == 0)
    }

    @Test func aDeletedInstalmentPurchaseCanBeBroughtBackWhole() throws {
        let store = makeStore()
        store.addInstallmentPurchase(
            title: "Mikser", total: 1_000, count: 3, card: "Kart", category: "Market",
            visibility: .household, paidBy: nil, date: .now)
        let before = store.snapshot
        store.deleteWithUndo(try #require(store.expenses.first))
        #expect(store.installments.isEmpty)
        store.undoLastDeleted()
        #expect(store.snapshot == before)
        #expect(store.lastDeleted == nil)
    }

    @Test func deletingAPlanDeletesItsShareOfTheSpending() {
        let store = makeStore()
        store.addInstallmentPurchase(
            title: "Mikser", total: 1_000, count: 3, card: "Kart", category: "Market",
            visibility: .household, paidBy: nil, date: .now)
        store.delete(store.installments[0])
        #expect(store.installments.isEmpty)
        #expect(store.expenses.isEmpty)
    }

    // MARK: Categories

    @Test func automaticSpendingFindsACategoryAfterMarketWasRenamed() {
        let store = makeStore()
        store.update(
            store.categories[0], name: "Süpermarket", symbol: "cart", color: .green, limit: 0)
        store.finishShopping(addToStock: [], total: 800)
        #expect(store.expenses[0].category == "Diğer")
        #expect(store.categories.map(\.name) == ["Süpermarket", "Diğer"])
    }

    @Test func aCategoryNameIsTakenWhateverItsCase() {
        let store = makeStore()
        let new = BudgetCategory(name: "", symbol: "cart", spent: 0, limit: 0)
        #expect(store.isCategoryNameTaken(" market ", besides: new))
        #expect(!store.isCategoryNameTaken("market", besides: store.categories[0]))
        #expect(!store.isCategoryNameTaken("Okul", besides: new))
    }

    @Test func threeMembersAreEvenAfterEveryTransfer() {
        let deniz = Member(name: "Deniz", role: "Üye", color: .teal)
        let store = HouseholdStore(householdName: "Ev", members: [elif, can, deniz])
        store.addExpense(title: "Market", amount: 300, category: "Market", paidBy: elif)
        #expect(store.settlements.count == 2)
        #expect(store.settlements.allSatisfy { $0.to == elif })
        // Thirds are not exact, so compare in whole lira.
        #expect(
            store.settlements.map { ($0.amount as NSDecimalNumber).doubleValue.rounded() } == [
                100, 100,
            ])
    }

    // MARK: Visibility and settlement

    @Test func personalSpendingStaysOutOfTheBudgetAndTheSettlement() {
        let store = makeStore()
        store.addExpense(title: "Kitap", amount: 300, category: "Market", visibility: .personal)
        #expect(store.spentThisMonth == 0)
        #expect(store.settlements.isEmpty)
    }

    @Test func anEvenSplitOwesHalfToThePayer() throws {
        let store = makeStore()
        store.addExpense(title: "Migros", amount: 600, category: "Market", paidBy: can)
        let settlement = try #require(store.settlements.first)
        #expect(settlement.from == elif)
        #expect(settlement.to == can)
        #expect(settlement.amount == 300)
    }

    @Test func onlyOwnRecordsCanBeMadePersonal() {
        let store = makeStore()
        store.addExpense(title: "Migros", amount: 600, category: "Market", paidBy: can)
        store.makePersonal(store.expenses[0])
        #expect(store.expenses[0].visibility == .household)

        store.addExpense(title: "Kitap", amount: 100, category: "Market")
        store.makePersonal(store.expenses[0])
        #expect(store.expenses[0].visibility == .personal)
        #expect(store.spentThisMonth == 600)
    }

    // MARK: Payments

    @Test func payingAStatementIsATransferNotAnExpense() {
        let store = makeStore()
        store.addAccount(name: "Vadesiz", kind: .bank, balance: 5_000, isPersonal: false)
        let statement = CardStatement(bank: "Banka", amount: 1_000, due: .now)
        store.statements = [statement]

        store.markPaid(statement, from: store.accounts[0].id)

        #expect(store.statements.isEmpty)
        #expect(store.expenses.isEmpty)
        #expect(store.cashOnHand == 4_000)
    }

    @Test func aPaydayOnTheWeekendMovesToFriday() throws {
        // 15 August 2026 is a Saturday.
        let next = HouseholdStore.nextOccurrence(of: 15, after: try date(2026, 8, 3))
        #expect(next == (try date(2026, 8, 14)))
    }

    @Test func aPaydayOnThe31stUsesTheLastDayOfAShortMonth() throws {
        // 30 April 2026 is a Thursday.
        let next = HouseholdStore.nextOccurrence(of: 31, after: try date(2026, 4, 2))
        #expect(next == (try date(2026, 4, 30)))
    }

    // MARK: Categories and shopping

    @Test func deletingACategoryKeepsItsSpending() {
        let store = makeStore()
        store.addExpense(title: "Migros", amount: 250, category: "Market")
        store.deleteCategory(store.categories[0])
        #expect(store.expenses[0].category == "Diğer")
        #expect(store.spentThisMonth == 250)
    }

    @Test func finishingTheShoppingUpdatesStockAndBudget() {
        let store = makeStore()
        let milk = StockItem(
            name: "Süt", quantity: 0, unit: "litre", minimum: 1, place: "Mutfak", symbol: "drop")
        store.stock = [milk]
        store.addToList(milk)
        store.toggleCart(store.shopping[0])

        store.finishShopping(addToStock: [store.shopping[0].id], total: 80)

        #expect(store.shopping.isEmpty)
        #expect(store.stock[0].quantity == 1)
        #expect(store.spentThisMonth == 80)
    }

    // MARK: Sample

    @Test func onlyTheSampleHouseholdIsMarkedAsSample() {
        #expect(HouseholdStore.sample().isSample)
        #expect(!makeStore().isSample)
    }

    /// 29 November 2026 is a Sunday, so that income arrived on Friday the 27th.
    @Test func theBudgetPeriodNeverStartsInTheFuture() throws {
        func date(_ month: Int, _ day: Int) throws -> Date {
            try #require(
                Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day)))
        }
        #expect(
            HouseholdStore.lastOccurrence(of: 29, onOrBefore: try date(12, 28))
                == (try date(11, 27)))
        #expect(
            HouseholdStore.lastOccurrence(of: 29, onOrBefore: try date(12, 29))
                == (try date(12, 29)))
    }

    @Test func aRefundIsShownAsMoneyComingBack() {
        #expect(Decimal(-120).spentLira == "+\(Decimal(120).lira)")
        #expect(Decimal(120).spentLira == "−\(Decimal(120).lira)")
    }
}
