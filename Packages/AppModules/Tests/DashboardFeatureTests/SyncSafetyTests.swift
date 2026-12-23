import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
@Suite("Sync safety", .timeLimit(.minutes(1)))
struct SyncSafetyTests {
    let server = FakeServer(HouseholdSessionTests.household())
    let cache = MemoryCache()

    func makeSession(_ snapshot: HouseholdSnapshot) -> HouseholdSession {
        HouseholdSession(
            user: UserID(HouseholdSessionTests.me),
            household: CachedHousehold(snapshot: snapshot, unsent: []),
            data: server, households: FakeFamily(), cache: cache, settleTime: .seconds(60),
            onGone: {})
    }

    func milk(_ quantity: Int) -> StockItem {
        StockItem(
            name: "Süt", quantity: quantity, unit: "litre", minimum: 0, place: "", symbol: "drop")
    }

    /// The server allows a product once per unit; the second phone's quantity must still count.
    @Test func theSameProductAddedOnTwoPhonesKeepsBothQuantities() async throws {
        let home = HouseholdSessionTests.household()
        let session = makeSession(home)
        let item = milk(3)
        let mine = item.id
        session.store.stock.append(item)
        let theirs = UUID()
        var shared = home
        shared.stock = [
            StockRecord(
                id: theirs, name: "Süt", unit: "litre", minimum: 0, place: "", symbol: "drop",
                quantity: 2)
        ]
        await server.set(shared)
        await server.refuse { change in
            switch change {
            case .saveStock(let record): record.id == mine
            case .moveStock(_, let item, _): item == mine
            default: false
            }
        }

        await session.sendPending()

        let moved = await server.received.compactMap { change -> Int? in
            if case .moveStock(_, theirs, let delta) = change { delta } else { nil }
        }
        #expect(moved == [3])
        #expect(session.failure == nil)
        #expect(session.store.stock.map(\.id) == [theirs])
    }

    /// A refusal for another reason is still reported.
    @Test func aRefusedProductWithoutATwinIsReported() async {
        let session = makeSession(HouseholdSessionTests.household())
        session.store.stock.append(milk(0))
        await server.refuse { if case .saveStock = $0 { true } else { false } }

        await session.sendPending()

        #expect(session.failure == .rejected)
    }

    @Test func aNewMonthStartsAtZeroWithoutAConnection() async throws {
        let lastMonth = try #require(Calendar.current.date(byAdding: .month, value: -1, to: .now))
        let session = makeSession(HouseholdSessionTests.household())
        let store = session.store
        store.addExpense(title: "Market", amount: 500, category: "Market", date: lastMonth)
        store.recalculate(now: lastMonth)
        #expect(store.spentThisMonth == 500)
        await server.fail(with: .offline)

        await session.refresh()

        #expect(store.spentThisMonth == 0)
    }

    @Test func aRejectedSessionIsShownAsUnsent() async {
        let session = makeSession(HouseholdSessionTests.household())
        await server.fail(with: .notAuthenticated)
        session.store.stock.append(milk(1))

        await session.sendPending()

        #expect(session.isOffline)
    }

    @Test func aFailedSaveIsShownUntilOneSucceeds() async {
        let session = makeSession(HouseholdSessionTests.household())
        await cache.failSaving(true)
        session.store.stock.append(milk(1))
        await session.sendPending()
        #expect(session.cannotSave)

        await cache.failSaving(false)
        await session.refresh()

        #expect(!session.cannotSave)
    }
}
