import Core
import Foundation
import Testing

@testable import DashboardFeature

/// Found by using the app for a day's errands.
@MainActor
@Suite("Daily use")
struct DailyUseTests {
    let store = HouseholdStore(AccountTests.household())

    private func bill(month: Int? = nil) -> Subscription {
        let parts = Calendar.current.dateComponents([.month, .day], from: .now)
        return Subscription(
            name: "Kasko", amount: 400, day: parts.day ?? 1, symbol: "car",
            month: month == nil ? nil : parts.month)
    }

    @Test(arguments: [nil, 1]) func deletingThePaymentOpensTheBillAgain(month: Int?) throws {
        store.subscriptions = [bill(month: month)]
        store.markPaid(store.subscriptions[0], amount: 525, from: AccountTests.bank)
        #expect(!store.subscriptions[0].canBePaid(on: .now))

        store.delete(try #require(store.expenses.first))

        #expect(store.subscriptions[0].canBePaid(on: .now))
        #expect(
            Calendar.current.isDateInToday(store.subscriptions[0].due(on: .now)))
    }

    @Test func deletingAPaymentBringsBackTheAmountOfTheOneBefore() throws {
        store.subscriptions = [bill()]
        let id = store.subscriptions[0].id
        let monthAgo = try #require(Calendar.current.date(byAdding: .month, value: -1, to: .now))
        store.markPaid(store.subscriptions[0], amount: 525, from: AccountTests.bank)
        var earlier = store.expenses[0]
        (earlier.id, earlier.date, earlier.amount) = (UUID(), monthAgo, 410)
        store.expenses.append(earlier)

        store.deleteWithUndo(store.expenses[0])

        #expect(store.subscriptions.first { $0.id == id }?.amount == 410)
        store.undoLast()
        #expect(store.subscriptions.first { $0.id == id }?.amount == 525)
    }

    @Test func onlyRecordedPaymentsCountAsPaid() {
        store.subscriptions = [bill()]
        #expect(store.totalPaid(for: store.subscriptions[0]) == 0)
        store.markPaid(store.subscriptions[0], amount: 525, from: AccountTests.bank)
        #expect(store.totalPaid(for: store.subscriptions[0]) == 525)
    }

    @Test func aSpaceAfterTheWordChangesNoSearch() {
        #expect("Klima".matchesSearch("Klima "))
        #expect("AA pil".matchesSearch(" p "))
        #expect("Klima".matchesSearch(" "))
    }

    @Test func whatIsInTheCartIsNotSuggestedAgain() {
        let milk = StockItem(
            name: "Süt", quantity: 0, unit: "litre", minimum: 1, place: "", symbol: "drop")
        store.stock = [milk]
        store.addToList(milk)
        store.toggleCart(store.shopping[0])
        #expect(store.isOnList(milk))
        #expect(store.isOnList(named: "süt"))
    }

    @Test func andSeparatesOnlyBeforeAnAmount() {
        store.addToList(line: "yarım kilo kıyma ve 1,5 kg domates")
        #expect(store.shopping.count == 2)
        store.shopping = []
        store.addToList(line: "Tuz ve karabiber")
        #expect(store.shopping.map(\.name) == ["Tuz ve karabiber"])
    }

    @Test func aLatePaymentIsWrittenOnTheDayItWasMade() throws {
        store.subscriptions = [bill()]
        let paid = try #require(Calendar.current.date(byAdding: .day, value: -3, to: .now))
        store.markPaid(store.subscriptions[0], amount: 525, on: paid)
        #expect(Calendar.current.isDate(store.expenses[0].date, inSameDayAs: paid))
        #expect(!store.subscriptions[0].canBePaid(on: .now), "the bill itself is paid as before")
    }

    @Test func aNewProductSaysSoAndCanBeTakenBack() {
        store.addStock(
            StockItem(
                name: "Pirinç", quantity: 2, unit: "kg", minimum: 1, place: "", symbol: "leaf"))
        #expect(store.stock.map(\.name) == ["Pirinç"])
        #expect(store.undo?.message.contains("Pirinç") == true)
        store.undoLast()
        #expect(store.stock.isEmpty)
    }

    @Test func anAmountCorrectedSinceThePaymentStays() throws {
        store.subscriptions = [bill()]
        let id = store.subscriptions[0].id
        let monthAgo = try #require(Calendar.current.date(byAdding: .month, value: -1, to: .now))
        store.markPaid(store.subscriptions[0], amount: 525, from: AccountTests.bank)
        var earlier = store.expenses[0]
        (earlier.id, earlier.date, earlier.amount) = (UUID(), monthAgo, 410)
        store.expenses.append(earlier)
        store.subscriptions[0].amount = 600

        store.delete(store.expenses[0])

        #expect(store.subscriptions.first { $0.id == id }?.amount == 600)
    }

    @Test func halfAKiloIsAnAmount() {
        store.addToList(line: "yarım kilo kıyma")
        #expect(store.shopping.map(\.name) == ["Kıyma"])
        #expect(store.shopping.map(\.quantity) == ["0,5 kilo"])
        store.addToList(line: "1 kg kıyma")
        #expect(store.shopping.map(\.quantity) == ["1,5 kilo"])
        store.addToList(line: "Yarım ekmek")
        #expect(store.shopping.last?.name == "Yarım ekmek", "no unit, so it stays as typed")
    }

    @Test func aDeletedTransferCanBeTakenBack() throws {
        store.addAccount(name: "Cüzdan", kind: .cash, balance: 0, isPersonal: false)
        store.transfer(100, from: store.accounts[0], to: store.accounts[1])
        let balances = store.accounts.map(\.balance)
        store.deleteWithUndo(try #require(store.transfers.first))
        #expect(store.transfers.isEmpty)
        store.undoLast()
        #expect(store.accounts.map(\.balance) == balances)
        #expect(store.transfers.count == 1)
    }

    @Test func theUsualAmountComesBackWithTheProduct() {
        store.addToList(line: "6 adet muz")
        store.toggleCart(store.shopping[0])
        store.finishShopping(addToStock: [], total: 0)
        store.addToList(usual: "Muz")
        #expect(store.shopping.map(\.quantity) == ["6 adet"])
    }

    /// Earlier versions remembered no amount.
    @Test func aPurchaseWithoutAnAmountIsStillRead() throws {
        let json = #"{"name":"Muz","count":2,"lastBought":0}"#
        #expect(try JSONDecoder().decode(Purchase.self, from: Data(json.utf8)).quantity == nil)
    }

    @Test func theNoticeSaysWhatFinishingDid() throws {
        let milk = StockItem(
            name: "Süt", quantity: 0, unit: "litre", minimum: 1, place: "", symbol: "drop")
        // The setting outlives the store, so it is put back for the other tests.
        let setting = store.hidesAmounts
        defer { store.hidesAmounts = setting }
        store.hidesAmounts = false
        store.stock = [milk]
        store.addToList(milk)
        store.toggleCart(store.shopping[0])
        store.finishShopping(addToStock: [store.shopping[0].id], total: 250)
        let message = try #require(store.undo?.message)
        #expect(message.contains("250"))
        #expect(message.components(separatedBy: " · ").count == 3)
        store.undoLast()
        store.hidesAmounts = true
        store.finishShopping(addToStock: [], total: 250)
        #expect(store.undo?.message.contains("250") == false)
    }
}
