import Core
import Foundation
import Testing

@testable import DashboardFeature

/// Money rules that once gave a wrong number.
@MainActor
@Suite("Money correctness", .timeLimit(.minutes(1)))
struct MoneyCorrectnessTests {
    typealias Home = HouseholdSessionTests
    static let bank = AccountTests.bank

    func day(_ offset: Int) -> Date {
        Calendar.current.date(
            byAdding: .day, value: offset, to: Calendar.current.startOfDay(for: .now)) ?? .now
    }

    func session(_ home: HouseholdSnapshot, _ server: FakeServer) -> HouseholdSession {
        HouseholdSession(
            user: UserID(Home.me), household: CachedHousehold(snapshot: home, unsent: []),
            data: server, households: FakeFamily(), cache: MemoryCache(), settleTime: .zero,
            onGone: {})
    }

    func statementHome() -> HouseholdSnapshot {
        AccountTests.household {
            $0.statements = [
                StatementRecord(
                    id: UUID(), bank: "Banka", amountKurus: 30_000, dueOn: CalendarDay(.now))
            ]
        }
    }

    /// One bill due today and a payday soon after. Not on a weekend: that payday moves to the
    /// Friday before, which can be today.
    func billStore() -> HouseholdStore {
        let store = HouseholdStore(AccountTests.household())
        let payday = [2, 3, 4].map(day).first { !Calendar.current.isDateInWeekend($0) } ?? day(2)
        store.safetyBuffer = 0
        store.subscriptions = [
            Subscription(
                name: "Elektrik", amount: 400,
                day: Calendar.current.component(.day, from: .now), symbol: "bolt")
        ]
        store.incomes = [
            IncomeSource(
                member: store.me, title: "Maaş", amount: 1,
                day: Calendar.current.component(.day, from: payday))
        ]
        return store
    }

    // MARK: Statements

    @Test func undoingAStatementPaymentReachesTheServer() async throws {
        let home = statementHome()
        let server = FakeServer(home)
        let session = session(home, server)
        let store = session.store
        store.markPaid(store.statements[0], from: Self.bank)
        await session.sendPending()
        store.undoLast()
        await session.sendPending()
        #expect(store.statements.count == 1)
        #expect(await server.received.count == 2, "the server still has it as paid")
    }

    @Test func theUndoSurvivesARefreshInBetween() async throws {
        let home = statementHome()
        let server = FakeServer(home)
        let session = session(home, server)
        let store = session.store
        store.markPaid(store.statements[0], from: Self.bank)
        await session.sendPending()
        // The server lists what was paid.
        var paid = home
        paid.statements[0].paidOn = CalendarDay(.now)
        paid.statements[0].paidAccountId = Self.bank
        paid.accounts[0].balanceKurus = 70_000
        await server.set(paid)
        await session.refresh()
        #expect(store.statements.isEmpty)
        #expect(store.cashOnHand == 700)
        store.undoLast()
        await session.sendPending()
        #expect(store.statements.count == 1)
        #expect(store.cashOnHand == 1_000)
        #expect(await server.received.last == .reopenStatement(home.statements[0].id))
    }

    // MARK: Correcting a balance

    /// A shared account entered a month ago; the server counted `hidden` today, unseen here.
    func oldAccount(balance: Int, countedToday: Int? = nil) -> HouseholdSnapshot {
        AccountTests.household {
            $0.accounts[0].openedOn = CalendarDay(day(-30))
            $0.accounts[0].openingKurus = 1_000_000
            $0.accounts[0].balanceKurus = balance
            $0.accounts[0].countedDays = countedToday.map {
                [DayTotal(day: CalendarDay(.now), kurus: $0)]
            }
        }
    }

    /// `private.account_balances`, for an account whose movements are all of today or later.
    func serverBalance(_ account: AccountRecord, movedKurus: Int) -> Int {
        account.openingKurus + movedKurus
    }

    @Test func aCorrectionAfterPayingAStatementTodayStays() async throws {
        let statement = StatementRecord(
            id: UUID(), bank: "Banka", amountKurus: 300_000, dueOn: CalendarDay(.now))
        var home = oldAccount(balance: 1_000_000)
        home.statements = [statement]
        let server = FakeServer(home)
        let session = session(home, server)
        let store = session.store
        store.markPaid(store.statements[0], from: Self.bank)
        await session.sendPending()
        home.statements = store.snapshot.statements
        home.accounts[0].balanceKurus = 700_000
        home.accounts[0].countedDays = [DayTotal(day: CalendarDay(.now), kurus: -300_000)]
        await server.set(home)
        await session.refresh()
        #expect(store.cashOnHand == 7_000)

        store.setBalance(of: store.accounts[0], to: 6_950)
        await session.sendPending()
        home.accounts = store.snapshot.accounts
        home.accounts[0].balanceKurus = serverBalance(home.accounts[0], movedKurus: -300_000)
        await server.set(home)
        await session.refresh()
        #expect(store.cashOnHand == 6_950)
    }

    @Test func aCorrectionOnADayThePartnerSpentPersonallyStays() {
        var home = oldAccount(balance: 900_000, countedToday: -100_000)
        let store = HouseholdStore(home)
        store.setBalance(of: store.accounts[0], to: 9_000)
        home.accounts = store.snapshot.accounts
        home.accounts[0].balanceKurus = serverBalance(home.accounts[0], movedKurus: -100_000)
        store.load(home)
        #expect(store.cashOnHand == 9_000)
    }

    /// The cache is the store's own snapshot; what it cannot see must survive it.
    @Test func whatCannotBeSeenTodaySurvivesTheCache() throws {
        let store = HouseholdStore(oldAccount(balance: 900_000, countedToday: -100_000))
        let cached = try JSONDecoder().decode(
            HouseholdSnapshot.self, from: JSONEncoder().encode(store.snapshot))
        let reopened = HouseholdStore(cached)
        reopened.setBalance(of: reopened.accounts[0], to: 9_000)
        #expect(reopened.accounts[0].opening == 10_000)
    }

    // MARK: Settlement

    @Test func whatTheSharedAccountPaidIsNobodysDebt() {
        let store = HouseholdStore(AccountTests.household())
        store.addExpense(title: "Kira", amount: 600, category: "Market", from: Self.bank)
        #expect(store.settlements.map(\.amount) == [])
        store.addExpense(title: "Su", amount: 100, category: "Market")
        #expect(store.settlements.map(\.amount) == [50])
    }

    @Test func aSettlementIsNotSpendingAndReducesWhatIsOwed() async throws {
        let server = FakeServer(Home.household())
        let session = session(Home.household(), server)
        let store = session.store
        store.addExpense(title: "Market", amount: 100, category: "Market")
        await session.sendPending()
        let spent = store.spentThisMonth
        let debt = try #require(store.settlements.first)
        #expect(debt.amount == 50)

        store.settle(debt, amount: 20)
        #expect(store.settlements.map(\.amount) == [30])
        #expect(store.spentThisMonth == spent)
        #expect(store.expenses.count == 1)
        await session.sendPending()
        guard case .saveSettlement(let record) = await server.received.last else {
            Issue.record("Expected a settlement")
            return
        }
        #expect(record.amountKurus == 2_000)
        #expect(record.fromMember == debt.from.id)

        store.undoLast()
        #expect(store.settlements.map(\.amount) == [50])
        await session.sendPending()
        #expect(await server.received.last == .delete(.settlements, record.id))
    }

    @Test func payingMoreThanIsOwedRecordsOnlyWhatIsOwed() throws {
        let store = HouseholdStore(Home.household())
        store.addExpense(title: "Market", amount: 100, category: "Market")
        store.settle(try #require(store.settlements.first), amount: 500)
        #expect(store.settlements.isEmpty)
        #expect(store.settlementPayments.map(\.amount) == [50])
    }

    @Test func anUnpaidBalanceCarriesOverTheMonth() throws {
        let store = HouseholdStore(Home.household())
        let calendar = Calendar.current
        func date(_ year: Int, _ month: Int) throws -> Date {
            try #require(
                calendar.date(from: DateComponents(year: year, month: month, day: 10, hour: 12)))
        }
        store.addExpense(title: "Aralık", amount: 100, category: "Market", date: try date(2026, 12))
        store.addExpense(title: "Ocak", amount: 60, category: "Market", date: try date(2027, 1))
        store.recalculate(now: try date(2027, 2))
        #expect(store.settlements.map(\.amount) == [80])

        store.settle(try #require(store.settlements.first), amount: 80, now: try date(2027, 2))
        store.recalculate(now: try date(2027, 3))
        #expect(store.settlements.isEmpty)
    }

    /// Members settled outside the app before it could record that.
    @Test func spendingFromBeforeSettlementsStartedIsNotOwed() throws {
        let store = HouseholdStore(Home.household())
        let november = try #require(
            Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10)))
        let january = try #require(
            Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 10)))
        store.addExpense(title: "Kasım", amount: 100, category: "Market", date: november)
        store.recalculate(now: january)
        #expect(store.settlements.isEmpty)
    }

    @Test func instalmentSharesCarryOverToo() throws {
        let store = HouseholdStore(Home.household())
        let calendar = Calendar.current
        let december = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 10)))
        let february = try #require(
            calendar.date(from: DateComponents(year: 2027, month: 2, day: 10)))
        store.addInstallmentPurchase(
            title: "Telefon", total: 300, count: 3, card: "Kart", category: "Market",
            visibility: .household, paidBy: nil, date: december)
        store.recalculate(now: february)
        #expect(store.settlements.map(\.amount) == [150])
    }

    @Test func householdMoneyStaysNobodysDebtWhenItsAccountIsDeleted() {
        let store = HouseholdStore(AccountTests.household())
        store.addExpense(title: "Kira", amount: 600, category: "Market", from: Self.bank)
        store.delete(store.accounts[0])
        #expect(store.settlements.isEmpty)
    }

    // MARK: Bills

    @Test func deletingTheExpenseOfABillOpensTheBillAgain() throws {
        let store = billStore()
        #expect(store.safeToSpend.available == 600)
        store.markPaid(store.subscriptions[0], from: Self.bank)
        #expect(store.safeToSpend.available == 600)
        store.deleteWithUndo(try #require(store.expenses.first))
        #expect(store.cashOnHand == 1_000)
        #expect(store.safeToSpend.available == 600)
        #expect(store.subscriptions[0].canBePaid(on: .now))

        store.undoLast()
        #expect(store.safeToSpend.available == 600)
        #expect(store.cashOnHand == 600)
        #expect(store.subscriptions[0].lastPaid == day(0))
    }

    @Test func anOverdueBillAndItsNextPaymentAreBothTakenOff() throws {
        func date(_ month: Int, _ day: Int) throws -> Date {
            try #require(
                Calendar.current.date(
                    from: DateComponents(year: 2027, month: month, day: day, hour: 12)))
        }
        let store = billStore()
        // Due on 7 March, unpaid, and again on 7 April, before the payday of Friday 9 April.
        store.subscriptions[0].day = 7
        store.incomes[0].day = 9
        let now = try date(3, 10)
        #expect(store.subscriptions[0].isOverdue(on: now))
        let safe = store.safeToSpend(on: now)
        #expect(safe.nextIncomeDate == Calendar.current.startOfDay(for: try date(4, 9)))
        #expect(safe.deductions.reduce(0) { $0 + $1.amount } == 800)
    }

    @Test func aPaymentNamesItsBillAndASavedOneDoesNotOutliveIt() throws {
        let store = billStore()
        store.markPaid(store.subscriptions[0], from: Self.bank)
        let record = try #require(store.snapshot.expenses.first)
        #expect(record.subscriptionId == store.subscriptions[0].id)
        #expect(
            HouseholdChange.saveExpense(record).withFewerLinks.contains { change in
                guard case .saveExpense(let simpler) = change else { return false }
                return simpler.subscriptionId == nil && simpler.accountId == record.accountId
            })
    }

    // MARK: Goals

    @Test func savingForAGoalThisMonthIsNotTakenOffTwice() {
        let store = HouseholdStore(AccountTests.household())
        store.safetyBuffer = 0
        store.addAccount(name: "Birikim", kind: .savings, balance: 0, isPersonal: false)
        store.goals = [
            SavingsGoal(
                name: "Tatil", symbol: "star", saved: 0, target: 1_200, deadline: day(360))
        ]
        let before = store.safeToSpend.available
        store.transfer(100, from: store.accounts[0], to: store.accounts[1])
        #expect(store.safeToSpend.available == before)
        store.goals[0].saved = 100
        #expect(abs(store.safeToSpend.available - before) < 10)
    }

    @Test func aGoalPastItsDateTakesNothing() {
        let goal = SavingsGoal(
            name: "Araba", symbol: "car", saved: 0, target: 240_000, deadline: day(-1))
        #expect(goal.monthlyNeeded == 0)
        #expect(goal.isPastDeadline)
    }

    // MARK: Accounts

    @Test func theOnlyAccountMadeASavingsAccountLeavesNothingToSpend() {
        let store = HouseholdStore(
            AccountTests.household { $0.settings?.cashKurus = 100_000 })
        store.update(store.accounts[0], name: "Birikim", kind: .savings, isPersonal: false)
        #expect(store.cashOnHand == 0)
    }

    // MARK: Bank messages

    @Test(arguments: ["9.000,00 TL 3 TAKSIT", "9.000,00 TL 3 Taksit", "9.000,00 TL 3 TAKSİT"])
    func instalmentsAreReadInAnyCase(_ text: String) {
        #expect(BankMessageParser.parse(text)?.installmentCount == 3)
    }

    @Test(arguments: [
        "Yeni yil kampanyasi! 1.000,00 TL ve uzeri alisverise 100,00 TL indirim",
        "Hesabiniza 5.000,00 TL havale gelmistir",
        "Kart ekstreniz 8.454,20 TL, son odeme tarihi 05.01.2027",
    ])
    func messagesAboutNoSpendingAreNotOffered(_ text: String) {
        #expect(BankMessageParser.parse(text) == nil)
    }

    @Test(arguments: [
        "MIGROS isyerinden 250,00 TL harcama. Kampanyalarimiz icin tiklayin.",
        "250,00 TL harcamaniz ekstrenize yansiyacaktir",
        "120,00 TL iadeniz hesabiniza yatirilmistir",
    ])
    func spendingWithSimilarWordsIsStillOffered(_ text: String) {
        #expect(BankMessageParser.parse(text) != nil)
    }

    @Test(arguments: ["05/12/2026", "05-12-2026", "05.12.2026"])
    func datesAreReadWithAnySeparator(_ date: String) throws {
        let parsed = BankMessageParser.parse("\(date) tarihinde 250,00 TL harcama")?.date
        #expect(
            parsed
                == Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 5)))
    }
}
