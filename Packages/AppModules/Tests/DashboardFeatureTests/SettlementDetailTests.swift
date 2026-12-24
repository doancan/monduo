import Core
import Foundation
import Testing

@testable import DashboardFeature

/// Who shares what, and whose money it was.
@MainActor
@Suite("Settlement details")
struct SettlementDetailTests {
    typealias Home = HouseholdSessionTests
    static let bank = AccountTests.bank

    func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now
    }

    /// Elif has been here for long; Can joined `joined` days from today.
    func store(partnerJoined joined: Int?) -> HouseholdStore {
        HouseholdStore(
            AccountTests.household {
                $0.members[0].joinedAt = joined.map(day)
                $0.members[1].joinedAt = day(-300)
            })
    }

    func spend(
        _ amount: Decimal, on date: Date, recorded: Date? = nil, by payer: UUID = Home.me,
        in store: HouseholdStore
    ) throws {
        let member = try #require(store.members.first { $0.id == payer })
        store.expenses.append(
            Expense(
                title: "Market", category: "Market", amount: amount, date: date, paidBy: member,
                createdAt: recorded ?? date))
    }

    // MARK: Joining later

    @Test func whatWasSpentBeforeSomebodyJoinedIsNotTheirs() throws {
        let store = store(partnerJoined: 0)
        try spend(400, on: day(-1), in: store)
        #expect(store.settlements.isEmpty)
        #expect(store.balances.allSatisfy { $0.net == 0 })
    }

    @Test func theDayOfJoiningCounts() throws {
        let store = store(partnerJoined: 0)
        try spend(400, on: Calendar.current.startOfDay(for: .now), in: store)
        #expect(store.settlements.map(\.amount) == [200])
    }

    @Test func anOlderReceiptEnteredAfterJoiningIsShared() throws {
        let store = store(partnerJoined: 0)
        try spend(400, on: day(-1), recorded: .now, in: store)
        #expect(store.settlements.map(\.amount) == [200])
    }

    @Test func anUnknownJoiningDateMeansAlways() throws {
        let store = store(partnerJoined: nil)
        try spend(400, on: day(-1), in: store)
        #expect(store.settlements.map(\.amount) == [200])
    }

    @Test func thePayerAlwaysTakesPart() throws {
        let store = store(partnerJoined: 0)
        try spend(400, on: day(-1), by: Home.partner, in: store)
        #expect(store.settlements.map(\.amount) == [200])
        #expect(store.balances.reduce(0) { $0 + $1.net } == 0)
    }

    @Test func aShareOfAPurchaseBelongsToItsMonth() throws {
        let store = store(partnerJoined: 0)
        let calendar = Calendar.current
        let start = try #require(calendar.date(byAdding: .month, value: -1, to: .now))
        store.members[1].joinedAt = calendar.date(byAdding: .month, value: 1, to: .now)
        store.installments = [
            Installment(
                title: "Telefon", card: "Kart", category: "Market", monthly: 100, totalCount: 6,
                startedOn: start, visibility: .household, paidBy: store.me)
        ]
        store.recalculate()
        #expect(store.settlements.isEmpty)
    }

    /// Setting up the app: the share of this month is everybody's, whatever day they joined.
    @Test func theShareOfTheMonthSomebodyJoinedInIsShared() throws {
        let store = store(partnerJoined: 0)
        let start = try #require(Calendar.current.date(byAdding: .month, value: -1, to: .now))
        store.installments = [
            Installment(
                title: "Telefon", card: "Kart", category: "Market", monthly: 100, totalCount: 6,
                startedOn: start, visibility: .household, paidBy: store.me)
        ]
        store.recalculate()
        #expect(store.settlements.map(\.amount) == [50])
    }

    /// A purchase entered or restored after everybody joined is theirs, its earlier shares too.
    @Test func aPurchaseRecordedAfterJoiningIsSharedFromItsStart() throws {
        let calendar = Calendar.current
        let store = store(partnerJoined: 0)
        let december = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 10)))
        let april = try #require(calendar.date(from: DateComponents(year: 2027, month: 4, day: 10)))
        for index in store.members.indices { store.members[index].joinedAt = april }
        var plan = Installment(
            title: "Telefon", card: "Kart", category: "Market", monthly: 100, totalCount: 6,
            startedOn: december, visibility: .household, paidBy: store.me)
        plan.createdAt = april
        store.installments = [plan]
        store.recalculate(now: april)
        #expect(store.settlements.map(\.amount) == [200], "January to April, by two")
    }

    @Test func theIncomesOfThoseTakingPartDecideTheShares() throws {
        let store = store(partnerJoined: 0)
        store.splitRule = .byIncome
        let partner = try #require(store.members.first { $0.id == Home.partner })
        store.incomes = [
            IncomeSource(member: store.me, title: "Maaş", amount: 100, day: 1),
            IncomeSource(member: partner, title: "Maaş", amount: 300, day: 1),
        ]
        try spend(400, on: day(-1), in: store)
        #expect(store.settlements.isEmpty)
        try spend(400, on: .now, in: store)
        #expect(store.settlements.map(\.amount) == [300])
    }

    // MARK: Whose money it was

    @Test func changingWhoSeesAnAccountRewritesNoDebt() {
        let store = HouseholdStore(
            AccountTests.household { $0.accounts[0].visibility = .personal })
        store.addExpense(title: "Market", amount: 400, category: "Market", from: Self.bank)
        #expect(store.settlements.map(\.amount) == [200])

        store.update(store.accounts[0], name: "Vadesiz", kind: .bank, isPersonal: false)
        #expect(store.settlements.map(\.amount) == [200])
        store.delete(store.accounts[0])
        #expect(store.settlements.map(\.amount) == [200])
    }

    @Test func movingAnExpenseToAnotherSourceDecidesAgain() throws {
        let store = HouseholdStore(AccountTests.household())
        store.addExpense(title: "Market", amount: 400, category: "Market")
        #expect(store.settlements.map(\.amount) == [200])
        var expense = try #require(store.expenses.first)
        expense.accountID = Self.bank
        store.update(expense)
        #expect(store.settlements.isEmpty)
        expense.accountID = nil
        store.update(expense)
        #expect(store.settlements.map(\.amount) == [200])
    }

    /// Earlier versions kept no mark.
    @Test func aRecordWithoutAMarkFollowsItsAccount() {
        let record = ExpenseRecord(
            id: UUID(), title: "Kira", amountKurus: 40_000, spentOn: CalendarDay(.now),
            visibility: .household, paidBy: Home.me, accountId: Self.bank)
        #expect(
            HouseholdStore(AccountTests.household { $0.expenses = [record] }).settlements.isEmpty)
    }

    // MARK: Recording a payment

    @Test func theSamePaymentRecordedOnTwoPhonesCountsOnce() throws {
        let store = HouseholdStore(AccountTests.household())
        store.addExpense(title: "Market", amount: 400, category: "Market")
        let opened = try #require(store.settlements.first)
        store.settle(opened, amount: 200)
        store.settle(opened, amount: 200)
        #expect(store.settlementPayments.count == 1)
        #expect(store.settlements.isEmpty)
    }

    @Test func aPaymentCanBeTakenBackLater() throws {
        let store = HouseholdStore(AccountTests.household())
        store.addExpense(title: "Market", amount: 400, category: "Market")
        store.settle(try #require(store.settlements.first), amount: 200)
        store.deleteWithUndo(try #require(store.settlementPayments.first))
        #expect(store.settlements.map(\.amount) == [200])
        store.undoLast()
        #expect(store.settlements.isEmpty)
    }

    // MARK: Goals

    @Test func aContributionIsCountedOnceNearTheDeadline() {
        let store = HouseholdStore(AccountTests.household())
        store.safetyBuffer = 0
        store.accounts[0].opening = 20_000
        store.recalculate()
        store.addAccount(name: "Birikim", kind: .savings, balance: 0, isPersonal: false)
        store.goals = [
            SavingsGoal(
                name: "Tatil", symbol: "star", saved: 6_000, target: 12_000, deadline: day(20))
        ]
        let before = store.safeToSpend.available
        store.transfer(3_000, from: store.accounts[0], to: store.accounts[1])
        store.goals[0].saved = 9_000
        #expect(store.safeToSpend.available == before, "3.000 of the 6.000 is still missing")
    }

    // MARK: Changing how often a bill comes

    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(
            Calendar.current.date(from: DateComponents(year: year, month: month, day: day)))
    }

    @Test(
        arguments: [
            // from month, last paid, to month, today, next due
            (nil, [2026, 12, 15], 3, [2026, 12, 24], [2027, 3, 15]),
            (nil, [2027, 3, 15], 3, [2027, 3, 20], [2028, 3, 15]),
            (3, [2026, 3, 15], 2, [2026, 12, 24], [2027, 2, 15]),
            (3, [2026, 3, 15], 4, [2026, 3, 20], [2027, 4, 15]),
            (12, [2026, 12, 15], 6, [2026, 12, 24], [2027, 6, 15]),
            (3, [2026, 3, 15], 8, [2026, 12, 24], [2027, 8, 15]),
            (6, [2026, 6, 15], 11, [2026, 12, 24], [2027, 11, 15]),
            (3, [2026, 3, 15], nil, [2026, 4, 1], [2026, 4, 15]),
        ] as [(Int?, [Int], Int?, [Int], [Int])])
    func aNewScheduleSkipsNoPayment(
        from old: Int?, paid: [Int], to new: Int?, today: [Int], due: [Int]
    ) throws {
        let store = HouseholdStore(AccountTests.household())
        store.subscriptions = [
            Subscription(
                name: "Kasko", amount: 100, day: 15, symbol: "car", since: try date(2025, 1, 1),
                lastPaid: try date(paid[0], paid[1], paid[2]), month: old)
        ]
        store.update(
            store.subscriptions[0], name: "Kasko", amount: 100, day: 15, month: new, symbol: "car",
            now: try date(today[0], today[1], today[2]))
        #expect(
            store.subscriptions[0].due(on: try date(today[0], today[1], today[2]))
                == (try date(due[0], due[1], due[2])))
    }

    @Test func aYearlyBillIsNotPaidMonthsAhead() throws {
        let today = try date(2026, 12, 24)
        var bill = Subscription(
            name: "Sigorta", amount: 100, day: 5, symbol: "car", since: today, month: 12)
        #expect(!bill.canBePaid(on: today))
        #expect(bill.canBePaid(on: try date(2027, 11, 28)))
        bill.month = nil
        #expect(bill.canBePaid(on: today))
    }
}
