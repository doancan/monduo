import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
@Suite("Accounts", .timeLimit(.minutes(1)))
struct AccountTests {
    static let bank = UUID()
    static let today = CalendarDay(.now)
    static var yesterday: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    }

    /// A household whose shared account holds ₺1.000 since this morning.
    static func household(_ edit: (inout HouseholdSnapshot) -> Void = { _ in }) -> HouseholdSnapshot
    {
        HouseholdSessionTests.household {
            $0.accounts = [
                AccountRecord(
                    id: bank, name: "Vadesiz", kind: .bank, openingKurus: 100_000, openedOn: today,
                    ownerId: HouseholdSessionTests.me, balanceKurus: 100_000)
            ]
            edit(&$0)
        }
    }

    let store = HouseholdStore(household())

    @Test func spendingFromAnAccountLowersWhatIsSafeToSpend() {
        store.safetyBuffer = 0
        let before = store.safeToSpend.available
        store.addExpense(title: "Market", amount: 300, category: "Market", from: Self.bank)
        #expect(store.cashOnHand == 700)
        #expect(store.safeToSpend.available == before - 300)

        store.undoLast()
        #expect(store.cashOnHand == 1_000)
    }

    /// The chart on Today ends at the amount written above it.
    @Test func theChartFollowsEverySpending() throws {
        let store = HouseholdStore(
            Self.household {
                $0.subscriptions = [
                    SubscriptionRecord(
                        id: UUID(), name: "Elektrik", amountKurus: 50_000,
                        day: Calendar.current.component(.day, from: .now), symbol: "bolt",
                        startedOn: CalendarDay(.now))
                ]
            })
        func end() throws -> Double { try #require(store.cumulativeSpending.last).amount }

        store.addExpense(title: "Market", amount: 300, category: "Market")
        #expect(try end() == 300)
        store.markPaid(store.subscriptions[0])
        #expect(try end() == 800)
        #expect(store.spentThisMonth == 800)
        store.undoLast()
        #expect(try end() == 300)
    }

    /// A card purchase reaches the account once: when its statement is paid.
    @Test func aCardPurchaseIsNotCountedTwice() {
        store.addExpense(title: "Market", amount: 300, category: "Market")
        #expect(store.cashOnHand == 1_000)
        let statement = CardStatement(bank: "Banka", amount: 300, due: .now)
        store.statements = [statement]
        store.markPaid(statement, from: Self.bank)
        #expect(store.cashOnHand == 700)
        #expect(store.expenses.count == 1)
    }

    @Test func aRefundComesBack() {
        store.addExpense(title: "İade", amount: -50, category: "Market", from: Self.bank)
        #expect(store.cashOnHand == 1_050)
    }

    @Test func spendingBeforeTheBalanceWasEnteredIsAlreadyPartOfIt() {
        store.addExpense(
            title: "Dün", amount: 300, category: "Market", date: Self.yesterday, from: Self.bank)
        #expect(store.cashOnHand == 1_000)
        #expect(store.movements(of: store.accounts[0]).isEmpty)
    }

    /// An empty account is still an entered balance; it must not switch to the budget.
    @Test func anEmptyAccountLeavesNothingToSpend() {
        store.monthlyBudget = 30_000
        store.addExpense(title: "Kira", amount: 1_000, category: "Market", from: Self.bank)
        #expect(store.cashOnHand == 0)
        #expect(store.tracksCash)
        #expect(store.dailyAllowance == 0)
    }

    @Test func correctingTheBalanceStartsCountingAgain() {
        store.addExpense(title: "Market", amount: 300, category: "Market", from: Self.bank)
        store.setBalance(of: store.accounts[0], to: 5_000)
        #expect(store.cashOnHand == 5_000)
        store.addExpense(title: "Su", amount: 20, category: "Market", from: Self.bank)
        #expect(store.cashOnHand == 4_980)
        store.delete(store.expenses[1])
        #expect(store.cashOnHand == 5_280)
    }

    @Test func correctingAnOldBalanceForgetsWhatCameBefore() throws {
        let start = try #require(Calendar.current.date(byAdding: .day, value: -30, to: .now))
        let store = HouseholdStore(
            Self.household {
                $0.accounts[0].openedOn = CalendarDay(start)
                // ₺200 went out in a way this phone cannot see.
                $0.accounts[0].balanceKurus = 80_000
            })
        #expect(store.cashOnHand == 800)
        store.addExpense(
            title: "Dün", amount: 100, category: "Market", date: Self.yesterday, from: Self.bank)
        #expect(store.cashOnHand == 700)
        store.setBalance(of: store.accounts[0], to: 650)
        #expect(store.cashOnHand == 650)
        store.delete(store.expenses[0])
        #expect(store.cashOnHand == 650)
    }

    @Test func savingsAndPersonalAccountsAreNotSafeToSpend() {
        store.addAccount(name: "Birikim", kind: .savings, balance: 9_000, isPersonal: false)
        store.addAccount(name: "Benim", kind: .bank, balance: 400, isPersonal: true)
        #expect(store.cashOnHand == 1_000)
        store.transfer(250, from: store.accounts[0], to: store.accounts[1])
        #expect(store.accounts.map(\.balance) == [750, 9_250, 400])
        #expect(store.cashOnHand == 750)
        #expect(store.expenses.isEmpty)
        // The other adult cannot have paid from my own account.
        #expect(store.accounts(payableBy: store.members[1]).map(\.name) == ["Vadesiz"])
    }

    @Test func deletingAnAccountKeepsTheRecords() {
        store.addAccount(name: "Nakit", kind: .cash, balance: 100, isPersonal: false)
        store.addExpense(title: "Market", amount: 300, category: "Market", from: Self.bank)
        store.transfer(50, from: store.accounts[0], to: store.accounts[1])
        store.delete(store.accounts[0])
        #expect(store.expenses.map(\.accountID) == [nil])
        #expect(store.cashOnHand == 150)
    }

    // MARK: Syncing

    let server = FakeServer(household())

    func session() -> HouseholdSession {
        HouseholdSession(
            user: UserID(HouseholdSessionTests.me),
            household: CachedHousehold(snapshot: Self.household(), unsent: []), data: server,
            households: FakeFamily(), cache: MemoryCache(), settleTime: .zero, onGone: {})
    }

    @Test func onlyTheRecordIsSentNeverTheBalance() async {
        let session = session()
        session.store.addExpense(title: "Su", amount: 20, category: "Market", from: Self.bank)
        await session.sendPending()
        let received = await server.received
        #expect(received.count == 1)
        guard case .saveExpense(let record) = received.first else {
            Issue.record("Expected an expense")
            return
        }
        #expect(record.accountId == Self.bank)
    }

    /// Both phones spend while the other's record is on its way.
    @Test func whatTheOtherMemberSpentIsCountedAsWell() async {
        let session = session()
        session.store.addExpense(title: "Su", amount: 20, category: "Market", from: Self.bank)
        await session.sendPending()
        let mine = session.store.snapshot.expenses
        await server.set(
            Self.household {
                $0.expenses =
                    mine + [
                        ExpenseRecord(
                            id: UUID(), title: "Ekmek", amountKurus: 3_000, spentOn: Self.today,
                            visibility: .household, accountId: Self.bank)
                    ]
                // The server also counted ₺10 of the other member's personal spending.
                $0.accounts[0].balanceKurus = 94_000
            })
        await session.refresh()
        #expect(session.store.cashOnHand == 940)
        session.store.addExpense(title: "Çay", amount: 40, category: "Market", from: Self.bank)
        #expect(session.store.cashOnHand == 900)
        await session.sendPending()
        #expect(await server.received.count == 2)
    }

    /// 1 August 2026 is a Saturday: without a payday the month still ends on its last day.
    @Test func withoutAPaydayTheMonthEndsOnItsLastDay() throws {
        let calendar = Calendar.current
        let friday = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 7, day: 31, hour: 12)))
        #expect(store.safeToSpend(on: friday).days == 1)
    }

    // MARK: Paying part of a statement

    private func homeWithStatement() -> HouseholdSnapshot {
        Self.household {
            $0.statements = [
                StatementRecord(
                    id: UUID(), bank: "Kart", amountKurus: 60_000, dueOn: CalendarDay(.now))
            ]
        }
    }

    @Test func theRestOfAStatementStaysOpen() throws {
        let home = homeWithStatement()
        let store = HouseholdStore(home)
        let statement = store.statements[0]
        store.markPaid(statement, amount: 200, from: Self.bank)
        let rest = try #require(store.statements.first)
        #expect(store.statements.count == 1)
        #expect(
            rest
                == CardStatement(
                    id: statement.id, bank: "Kart", amount: 400, due: statement.due))
        #expect(store.cashOnHand == 800)

        // The partner's phone records the same part under the same identifier.
        let other = HouseholdStore(home)
        other.markPaid(other.statements[0], amount: 200, from: Self.bank)
        #expect(other.paidStatements.map(\.id) == store.paidStatements.map(\.id))

        store.undoLast()
        #expect(store.statements == [statement])
        #expect(store.cashOnHand == 1_000)
        #expect(store.snapshot.changes(from: home).isEmpty)
    }

    @Test func theRestCanBePaidInPartsToo() {
        let store = HouseholdStore(homeWithStatement())
        store.markPaid(store.statements[0], amount: 200, from: Self.bank)
        store.markPaid(store.statements[0], amount: 100, from: Self.bank)
        #expect(store.statements.map(\.amount) == [300])
        store.markPaid(store.statements[0], from: Self.bank)
        #expect(store.statements.isEmpty)
        #expect(store.cashOnHand == 400)
    }

    /// What the server holds after both phones, neither knowing of the other, sent their payments.
    private func server(
        after payments: [(HouseholdStore) -> Void], from home: HouseholdSnapshot
    ) -> [StatementRecord] {
        var rows = Dictionary(uniqueKeysWithValues: home.statements.map { ($0.id, $0) })
        for payment in payments {
            let phone = HouseholdStore(home)
            payment(phone)
            for change in phone.snapshot.changes(from: home) {
                switch change {
                case .saveStatement(var record):
                    // Saving never touches the payment.
                    record.paidOn = rows[record.id]?.paidOn
                    record.paidAccountId = rows[record.id]?.paidAccountId
                    rows[record.id] = record
                case .payStatement(let id, let day, let account):
                    rows[id]?.paidOn = day
                    rows[id]?.paidAccountId = account
                case .reopenStatement(let id):
                    rows[id]?.paidOn = nil
                default: break
                }
            }
        }
        return rows.values.sorted { $0.amountKurus < $1.amountKurus }
    }

    @Test func noPaymentOfOneStatementReplacesAnother() {
        let home = homeWithStatement()
        let part = { (store: HouseholdStore) in
            store.markPaid(store.statements[0], amount: 200, from: Self.bank)
        }
        let full = { (store: HouseholdStore) in
            store.markPaid(store.statements[0], from: Self.bank)
        }
        // In either order, and when a part arrives again after the rest was paid.
        for payments in [[part, full], [full, part], [part, full, part]] {
            let rows = server(after: payments, from: home)
            #expect(rows.map(\.amountKurus) == [20_000, 40_000])
            #expect(rows.allSatisfy { $0.paidOn != nil })
        }
        let other = { (store: HouseholdStore) in
            store.markPaid(store.statements[0], amount: 250, from: Self.bank)
        }
        let rows = server(after: [part, other], from: home)
        #expect(rows.filter { $0.paidOn != nil }.map(\.amountKurus) == [20_000, 25_000])
    }

    @Test func aPaymentCountsAgainstTheStatementAsItIsNow() {
        let store = HouseholdStore(homeWithStatement())
        let shown = store.statements[0]
        // Corrected from 600 to 800 while the payment form was open.
        store.statements[0].amount = 800
        store.markPaid(shown, amount: 600, from: Self.bank)
        #expect(store.statements.map(\.amount) == [200])
        store.undoLast()
        #expect(store.statements.map(\.amount) == [800])
        #expect(store.paidStatements.isEmpty)
    }

    @Test func payingMoreThanTheStatementLeavesNothingOpen() {
        let store = HouseholdStore(homeWithStatement())
        store.markPaid(store.statements[0], amount: 650, from: Self.bank)
        #expect(store.statements.isEmpty)
        #expect(store.cashOnHand == 350)
    }
}
