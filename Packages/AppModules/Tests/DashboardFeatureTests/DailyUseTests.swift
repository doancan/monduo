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

    @Test func aTransferPutsMoneyAsideUnlessSomethingElseIsChosen() throws {
        let store = HouseholdStore.sample()
        let savings = try #require(store.accounts.first { $0.kind == .savings })
        let bank = try #require(store.accounts.first)
        #expect(store.usualTransfer(with: nil) == (bank.id, savings.id))
        #expect(store.usualTransfer(with: savings) == (bank.id, savings.id))
        let wallet = try #require(store.accounts.first { $0.kind == .cash })
        #expect(store.usualTransfer(with: wallet) == (wallet.id, savings.id))
        store.accounts = [bank, wallet]
        #expect(store.usualTransfer(with: nil) == (bank.id, wallet.id))
        store.accounts = [savings]
        #expect(store.usualTransfer(with: nil) == (savings.id, nil))
    }

    @Test func aTransferCanBeTakenBack() {
        let store = HouseholdStore.sample()
        let before = store.transfers
        store.transfer(100, from: store.accounts[0], to: store.accounts[1])
        #expect(store.transfers.count == before.count + 1)
        store.undoLast()
        #expect(store.transfers == before)
    }

    @Test func aCorrectedAmountIsShownAndCanBeTakenBack() throws {
        let store = HouseholdStore.sample()
        let old = store.expenses[0]
        var new = old
        new.amount = 230_320
        store.updateWithUndo(new)
        #expect(store.undo?.message.contains(new.amount.lira) == true || store.hidesAmounts)
        store.undoLast()
        #expect(store.expenses.first { $0.id == old.id } == old)
    }

    @Test func anInstalmentPurchaseNamesTheWholeAmount() {
        let store = HouseholdStore.sample()
        let (plans, expenses) = (store.installments, store.expenses)
        store.addInstallmentPurchase(
            title: "Buzdolabı", total: 6_000, count: 6, card: "Kart", category: "Market",
            visibility: .household, paidBy: nil, date: .now)
        #expect(store.undo?.message.contains("6 taksit") == true)
        store.undoLast()
        #expect(store.installments == plans)
        #expect(store.expenses == expenses)
    }

    @Test func aMonthGoneByShowsWhereItsMoneyWent() throws {
        let store = HouseholdStore(AccountTests.household())
        store.addCategory(name: "Market", symbol: "cart", color: .red)
        store.addCategory(name: "Sağlık", symbol: "cross", color: .red)
        let lastMonth = try #require(Calendar.current.date(byAdding: .month, value: -1, to: .now))
        store.addExpense(title: "Bu ay", amount: 50, category: "Market")
        store.addExpense(title: "Migros", amount: 300, category: "Market", date: lastMonth)
        store.addExpense(title: "Silinmiş", amount: 400, category: "Eski", date: lastMonth)
        store.addExpense(
            title: "Hediye", amount: 900, category: "Market", visibility: .personal,
            date: lastMonth)
        let spending = store.spendingByCategory(monthsAgo: 1)
        #expect(spending.map(\.name) == ["Diğer", "Market"])
        #expect(spending.map(\.spent) == [400, 300])
        #expect(spending.reduce(0) { $0 + $1.spent } == store.lastMonthSpent)
        #expect(store.spendingByCategory(monthsAgo: 0).first?.spent == 50)
        #expect(store.spendingByCategory(monthsAgo: 2).isEmpty)
    }

    @Test func twoStatementsOfOneBankOnOneDayAreTwoPayments() {
        let store = HouseholdStore(AccountTests.household())
        store.statements = [100, 200].map { CardStatement(bank: "Kart", amount: $0, due: .now) }
        #expect(Set(store.upcoming.map(\.id)).count == 2)
    }

    @Test func aPaymentOnTodayKnowsItsRecord() {
        let store = HouseholdStore.sample()
        let known = Set(store.subscriptions.map(\.id) + store.statements.map(\.id))
        let payments = store.upcoming.filter { $0.amount != nil }
        #expect(!payments.isEmpty)
        #expect(payments.allSatisfy { $0.paymentID.map(known.contains) == true })
    }

    @Test func undoingACorrectionKeepsWhatSomeoneElseChanged() throws {
        let store = HouseholdStore(AccountTests.household())
        store.addExpense(title: "Migros", amount: 100, category: "Market")
        var corrected = store.expenses[0]
        corrected.amount = 200
        store.updateWithUndo(corrected)
        store.expenses[0].title = "Migros Jet"
        store.undoLast()
        #expect(store.expenses[0].amount == 100)
        #expect(store.expenses[0].title == "Migros Jet")

        store.updateWithUndo(corrected)
        store.expenses[0].amount = 250
        store.undoLast()
        #expect(store.expenses[0].amount == 250)
    }

    @Test func aWarrantyOnTodayKnowsItsBelonging() throws {
        var home = AccountTests.household()
        let soon = try #require(Calendar.current.date(byAdding: .day, value: 5, to: .now))
        let fridge = BelongingRecord(
            id: UUID(), name: "Buzdolabı", symbol: "refrigerator", room: "Mutfak", place: "",
            store: "", warrantyEndsOn: CalendarDay(soon), maintenance: "")
        home.belongings = [fridge]
        #expect(HouseholdStore(home).upcoming.compactMap(\.belongingID) == [fridge.id])
    }
}
