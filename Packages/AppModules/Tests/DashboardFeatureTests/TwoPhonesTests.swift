import Core
import Foundation
import Testing

@testable import DashboardFeature

/// What two members record at the same time, before their phones have heard of each other.
@MainActor
@Suite("Two phones", .timeLimit(.minutes(1)))
struct TwoPhonesTests {
    static let milk = UUID()

    /// Both phones start from what the server had last.
    func home() -> HouseholdSnapshot {
        AccountTests.household {
            $0.categories = ["Market", "Faturalar"].map {
                CategoryRecord(
                    id: UUID(), name: $0, symbol: "cart", color: "#112233", limitKurus: 0)
            }
            $0.subscriptions = [
                SubscriptionRecord(
                    id: UUID(), name: "Elektrik", amountKurus: 50_000,
                    day: Calendar.current.component(.day, from: .now), symbol: "bolt",
                    startedOn: CalendarDay(.now))
            ]
            $0.stock = [
                StockRecord(
                    id: Self.milk, name: "Süt", unit: "litre", minimum: 1, place: "",
                    symbol: "drop", quantity: 0)
            ]
            $0.shopping = ["Süt", "Ekmek"].map {
                ShoppingRecord(
                    id: UUID(), name: $0, quantity: "2 litre", category: "Diğer",
                    stockItemId: $0 == "Süt" ? Self.milk : nil, inCartAt: .now)
            }
        }
    }

    func movements(_ store: HouseholdStore, since old: HouseholdSnapshot) -> [UUID] {
        store.snapshot.changes(from: old).compactMap {
            if case .moveStock(let id, _, _) = $0 { id } else { nil }
        }
    }

    @Test func aBillPaidOnBothIsPaidOnce() throws {
        let home = home()
        let payments = [HouseholdStore(home), HouseholdStore(home)].map { store in
            store.markPaid(store.subscriptions[0], amount: 480)
            return store.expenses[0].id
        }
        #expect(payments[0] == payments[1])
    }

    @Test func aBillCanBePaidAgainAfterUndoing() {
        let store = HouseholdStore(home())
        store.markPaid(store.subscriptions[0])
        store.undoLast()
        store.markPaid(store.subscriptions[0])
        #expect(store.expenses.count == 1)
    }

    @Test func aCartFinishedOnBothCountsOnce() {
        let home = home()
        let known = HouseholdStore(home).snapshot
        let phones = [HouseholdStore(home), HouseholdStore(home)]
        for store in phones {
            store.finishShopping(addToStock: Set(store.shopping.map(\.id)), total: 300)
        }
        #expect(phones[0].expenses[0].id == phones[1].expenses[0].id)
        #expect(movements(phones[0], since: known).count == 1)
        #expect(movements(phones[0], since: known) == movements(phones[1], since: known))
    }

    @Test func differentCartsAreDifferentReceipts() {
        let home = home()
        let phones = [HouseholdStore(home), HouseholdStore(home)]
        phones[1].toggleCart(phones[1].shopping[0])
        for store in phones { store.finishShopping(addToStock: [], total: 300) }
        #expect(phones[0].expenses[0].id != phones[1].expenses[0].id)
    }

    func session(
        _ home: HouseholdSnapshot, _ server: FakeServer, _ cache: MemoryCache = MemoryCache()
    ) -> HouseholdSession {
        HouseholdSession(
            user: UserID(HouseholdSessionTests.me),
            household: CachedHousehold(snapshot: home, unsent: []),
            data: server, households: FakeFamily(), cache: cache,
            settleTime: .milliseconds(1), onGone: {})
    }

    /// The other phone may have recorded it too: taking it back must not reach that record.
    @Test func whatIsTakenBackAtOnceIsNeverSent() async throws {
        var home = home()
        home.statements = [
            StatementRecord(id: UUID(), bank: "Kart", amountKurus: 10_000, dueOn: CalendarDay(.now))
        ]
        let server = FakeServer(home)
        let session = session(home, server)
        let store = session.store
        let steps: [() -> Void] = [
            { store.markPaid(store.subscriptions[0]) },
            { store.markPaid(store.statements[0]) },
            { store.finishShopping(addToStock: Set(store.shopping.map(\.id)), total: 300) },
        ]
        for step in steps {
            step()
            try await Task.sleep(for: .milliseconds(60))
            #expect(await server.received == [])
            store.undoLast()
            try await Task.sleep(for: .milliseconds(60))
        }
        await session.sendPending()
        #expect(await server.received == [])
    }

    @Test func aPaymentIsSentOnceItCannotBeTakenBack() async throws {
        let home = home()
        let server = FakeServer(home)
        let session = session(home, server)
        session.store.markPaid(session.store.subscriptions[0])
        session.store.undo = nil
        for _ in 0..<200 where await server.received.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await !server.received.isEmpty)
    }

    /// Leaving the app sends everything, so the offer to undo ends there.
    @Test func leavingTheAppSendsThePayment() async {
        let home = home()
        let server = FakeServer(home)
        let session = session(home, server)
        session.store.markPaid(session.store.subscriptions[0])
        await session.sendPending()
        #expect(session.store.undo == nil)
        #expect(await !server.received.isEmpty)
    }

    /// A crash while the undo is offered must not lose the payment, nor bring back an undone one.
    @Test func aPaymentIsKeptOnThePhoneWhileItCanBeTakenBack() async throws {
        let home = home()
        let server = FakeServer(home)
        let cache = MemoryCache()
        let session = session(home, server, cache)
        func paymentsWaiting() async -> Int {
            await cache.household?.unsent.count {
                if case .saveExpense = $0 { true } else { false }
            } ?? 0
        }
        session.store.markPaid(session.store.subscriptions[0])
        for _ in 0..<200 where await paymentsWaiting() == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await paymentsWaiting() == 1)
        #expect(await cache.household?.snapshot.expenses.count == 1)
        #expect(await server.received == [])
        session.store.undoLast()
        for _ in 0..<200 where await paymentsWaiting() == 1 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await paymentsWaiting() == 0)
        #expect(await cache.household?.snapshot.expenses.isEmpty == true)
    }

    /// Signing out waits for this; what is recorded during a slow request has to go as well.
    @Test func whatIsPaidDuringASlowRequestIsSentToo() async throws {
        let home = home()
        let server = FakeServer(home)
        let session = session(home, server)
        await server.slowDown()
        session.store.addExpense(title: "Ekmek", amount: 20, category: "Market")
        let sending = Task { await session.sendPending() }
        for _ in 0..<200 where await !server.isWaiting {
            try await Task.sleep(for: .milliseconds(10))
        }
        session.store.markPaid(session.store.subscriptions[0])
        await server.open()
        #expect(await sending.value)
        await session.close()
        let sent = await server.received.count {
            if case .saveExpense = $0 { true } else { false }
        }
        #expect(sent == 2)
    }

    /// Only leaving ends the offer to undo, not a refresh that was already sending.
    @Test func aRefreshUnderWayKeepsTheOfferToUndo() async throws {
        let home = home()
        let server = FakeServer(home)
        let session = session(home, server)
        await server.slowDown()
        session.store.addExpense(title: "Ekmek", amount: 20, category: "Market")
        let refreshing = Task { await session.refresh() }
        for _ in 0..<200 where await !server.isWaiting {
            try await Task.sleep(for: .milliseconds(10))
        }
        session.store.markPaid(session.store.subscriptions[0])
        await server.open()
        await refreshing.value
        #expect(session.store.undo?.isShared == true)
        #expect(await server.received.count == 1)
        session.store.undoLast()
        #expect(session.store.expenses.map(\.title) == ["Ekmek"])
    }

    /// The payment is on the phone already; leaving right after the undo must remove it there too.
    @Test func anUndonePaymentDoesNotComeBackAfterARestart() async throws {
        let home = home()
        let server = FakeServer(home)
        let cache = MemoryCache()
        let session = HouseholdSession(
            user: UserID(HouseholdSessionTests.me),
            household: CachedHousehold(snapshot: home, unsent: []),
            data: server, households: FakeFamily(), cache: cache,
            settleTime: .milliseconds(100), onGone: {})
        session.store.markPaid(session.store.subscriptions[0])
        for _ in 0..<200 where await cache.household?.unsent.isEmpty != false {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await cache.household?.unsent.isEmpty == false)
        session.store.undoLast()
        await session.sendPending()
        #expect(await cache.household?.unsent == [])
        #expect(await cache.household?.snapshot.expenses == [])
        #expect(await server.received == [])
    }

    /// The server keeps the first of the two: the stock is off by the correction at most, not by the
    /// whole purchase.
    @Test func aCorrectionDuringThePurchaseDoesNotFillTheStockTwice() throws {
        let home = home()
        let movements = try [0, -1].map { correction in
            let store = HouseholdStore(home)
            store.finishShopping(addToStock: Set(store.shopping.map(\.id)), total: 300)
            let index = try #require(store.stock.firstIndex { $0.id == Self.milk })
            store.stock[index].quantity += correction
            return store.snapshot.changes(from: home).compactMap {
                if case .moveStock(let id, _, _) = $0 { id } else { nil }
            }
        }
        #expect(movements[0].count == 1)
        #expect(movements[0] == movements[1])
    }

    @Test func theSameDebtSettledOnBothIsSettledOnce() throws {
        let home = AccountTests.household {
            $0.expenses = [
                ExpenseRecord(
                    id: UUID(), title: "Kira", amountKurus: 40_000, spentOn: CalendarDay(.now),
                    visibility: .household, paidBy: HouseholdSessionTests.me)
            ]
        }
        let ids = try [HouseholdStore(home), HouseholdStore(home)].map { store in
            store.settle(try #require(store.settlements.first), amount: 200)
            return try #require(store.settlementPayments.first).id
        }
        #expect(ids[0] == ids[1])
    }

    @Test func undoingADeletionDoesNotDoubleWhatCameBack() {
        let store = HouseholdStore(home())
        store.markPaid(store.subscriptions[0])
        let payment = store.expenses[0]
        store.deleteWithUndo(payment)
        store.expenses.append(payment)
        store.undoLast()
        #expect(store.expenses.count == 1)
    }

    @Test func correctingAPaidStatementMovesTheBalance() {
        var home = home()
        home.statements = [
            StatementRecord(id: UUID(), bank: "Kart", amountKurus: 10_000, dueOn: CalendarDay(.now))
        ]
        let store = HouseholdStore(home)
        var edited = store.statements[0]
        store.markPaid(edited, from: AccountTests.bank)
        edited.amount = 120
        store.save(edited)
        #expect(store.cashOnHand == 880)
    }

    @Test func savingAnOpenFormDoesNotTakeBackAPayment() {
        var home = home()
        home.statements = [
            StatementRecord(id: UUID(), bank: "Kart", amountKurus: 10_000, dueOn: CalendarDay(.now))
        ]
        let store = HouseholdStore(home)
        var edited = store.statements[0]
        store.markPaid(edited)
        let known = store.snapshot
        edited.amount = 120
        store.save(edited)
        #expect(store.statements.isEmpty)
        #expect(store.paidStatements.map(\.amountKurus) == [12_000])
        #expect(
            !store.snapshot.changes(from: known).contains {
                if case .reopenStatement = $0 { true } else { false }
            })
    }

    @Test func theSameCategoryAddedOnBothKeepsWhatIsFiledUnderIt() async throws {
        let home = HouseholdSessionTests.household()
        let server = FakeServer(home)
        let session = HouseholdSession(
            user: UserID(HouseholdSessionTests.me),
            household: CachedHousehold(snapshot: home, unsent: []),
            data: server, households: FakeFamily(), cache: MemoryCache(),
            settleTime: .seconds(60), onGone: {})
        session.store.addCategory(name: "Kira", symbol: "house", color: .red)
        session.store.addExpense(title: "Kira", amount: 900, category: "Kira")
        let theirs = UUID()
        var shared = home
        shared.categories.append(
            CategoryRecord(
                id: theirs, name: "Kira", symbol: "house", color: "#112233", limitKurus: 0))
        await server.set(shared)
        let known = Set(shared.categories.map(\.id))
        await server.refuse { change in
            switch change {
            case .saveCategory(let record): !known.contains(record.id)
            case .saveExpense(let record): record.categoryId.map { !known.contains($0) } ?? false
            default: false
            }
        }

        await session.sendPending()

        let filed = await server.received.compactMap { change -> UUID? in
            if case .saveExpense(let record) = change { record.categoryId } else { nil }
        }
        #expect(filed == [theirs])
        #expect(session.failure == nil)
    }
}
