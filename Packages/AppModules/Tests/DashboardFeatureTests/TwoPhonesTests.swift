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

    /// The server ignores a movement it already has, so the second one must be new.
    @Test func finishingAgainAfterUndoingFillsTheStock() {
        let store = HouseholdStore(home())
        let known = store.snapshot
        store.finishShopping(addToStock: Set(store.shopping.map(\.id)), total: 0)
        let first = movements(store, since: known)
        store.undoLast()
        let restored = store.snapshot
        store.finishShopping(addToStock: Set(store.shopping.map(\.id)), total: 0)
        #expect(store.stock[0].quantity == 2)
        #expect(movements(store, since: restored) != first)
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
