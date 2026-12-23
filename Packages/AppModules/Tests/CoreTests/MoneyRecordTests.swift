import Foundation
import Testing

@testable import Core

@Suite("Restoring links")
struct RestoreLinkTests {
    let me = UUID()

    @Test func aRestoredExpenseIsPaidFromItsAccountAgain() {
        let account = AccountRecord(
            id: UUID(), name: "Vadesiz", kind: .bank, openingKurus: 100_000,
            openedOn: CalendarDay(.now), balanceKurus: 70_000)
        let expense = ExpenseRecord(
            id: UUID(), title: "Market", amountKurus: 30_000, spentOn: CalendarDay(.now),
            visibility: .household, accountId: account.id)
        let backup = HouseholdSnapshot(
            me: me, household: .init(id: UUID(), name: "Ev"), members: [],
            expenses: [expense], accounts: [account])
        // The expense was deleted by mistake; the account is still there.
        var now = backup
        now.expenses = []

        #expect(now.restoring(backup).expenses.map(\.accountId) == [account.id])
    }

    @Test func settlementsAndBillLinksComeBackInANewHousehold() {
        let partner = UUID()
        let bill = SubscriptionRecord(
            id: UUID(), name: "Su", amountKurus: 100, day: 1, symbol: "drop",
            startedOn: CalendarDay(.now))
        func home(_ me: UUID) -> HouseholdSnapshot {
            HouseholdSnapshot(
                me: me, household: .init(id: UUID(), name: "Ev"),
                members: [
                    .init(userId: me, role: .owner, displayName: nil),
                    .init(userId: partner, role: .member, displayName: nil),
                ])
        }
        var backup = home(me)
        backup.subscriptions = [bill]
        backup.expenses = [
            ExpenseRecord(
                id: UUID(), title: "Su", amountKurus: 100, spentOn: CalendarDay(.now),
                visibility: .household, subscriptionId: bill.id)
        ]
        backup.settlements = [
            SettlementRecord(
                id: UUID(), fromMember: partner, toMember: me, amountKurus: 50,
                paidOn: CalendarDay(.now)),
            SettlementRecord(
                id: UUID(), fromMember: UUID(), toMember: me, amountKurus: 70,
                paidOn: CalendarDay(.now)),
        ]
        let newMe = UUID()

        let restored = home(newMe).restoring(backup)

        #expect(restored.expenses[0].subscriptionId == restored.subscriptions[0].id)
        // The one with somebody who is not here says nothing.
        #expect(restored.settlements.map(\.amountKurus) == [50])
        #expect(restored.settlements[0].toMember == newMe)
    }
}

@Suite("Money changes to send")
struct MoneyChangeTests {
    let me = UUID()
    let account = UUID()

    var home: HouseholdSnapshot {
        HouseholdSnapshot(
            me: me, household: .init(id: UUID(), name: "Ev"), members: [],
            expenses: (0..<3).map { _ in
                ExpenseRecord(
                    id: UUID(), title: "Market", amountKurus: 100, spentOn: CalendarDay(.now),
                    visibility: .household, accountId: account)
            },
            accounts: [
                AccountRecord(
                    id: account, name: "Vadesiz", kind: .bank, openingKurus: 0,
                    openedOn: CalendarDay(.now), balanceKurus: -300)
            ])
    }

    @Test func deletingAnAccountRewritesNoRecordForItsLinkAlone() {
        var after = home
        after.accounts = []
        let before = after.expenses.isEmpty ? after : home
        var unlinked = before
        unlinked.accounts = []
        for index in unlinked.expenses.indices {
            unlinked.expenses[index].accountId = nil
            unlinked.expenses[index].fromSharedMoney = true
        }
        #expect(unlinked.changes(from: before) == [.delete(.accounts, account)])

        unlinked.expenses[0].title = "Ekmek"
        #expect(
            unlinked.changes(from: before).count == 2,
            "a record that changed otherwise is still sent")
    }

    /// Version 1.0 and earlier builds wrote these.
    @Test func aCacheWithoutTheNewKeysAndAnOldQueueAreRead() throws {
        var snapshot = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(home)) as? [String: Any])
        snapshot["settlements"] = nil
        snapshot["accounts"] = nil
        snapshot["transfers"] = nil
        let decoded = try JSONDecoder().decode(
            HouseholdSnapshot.self, from: JSONSerialization.data(withJSONObject: snapshot))
        #expect(decoded.settlements.isEmpty)
        #expect(decoded.expenses.map(\.subscriptionId) == [nil, nil, nil])

        let queue = """
            [{"payStatement":{"_0":"11111111-1111-4111-8111-111111111111","on":"2026-12-01"}},
             {"saveExpense":{"_0":{"id":"11111111-1111-4111-8111-111111111111","title":"X",
              "amountKurus":1,"spentOn":"2026-12-01","visibility":"household"}}}]
            """
        #expect(
            try JSONDecoder().decode([HouseholdChange].self, from: Data(queue.utf8)).count == 2)
    }
}
