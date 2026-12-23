import Foundation
import Testing

@testable import Core

@Suite("Restoring a backup")
struct HouseholdRestoreTests {
    let me = UUID()
    let partner = UUID()

    func home(_ id: UUID = UUID(), me: UUID? = nil) -> HouseholdSnapshot {
        let user = me ?? self.me
        return HouseholdSnapshot(
            me: user, household: .init(id: id, name: "Ev"),
            members: [.init(userId: user, role: .owner, displayName: nil)])
    }

    func expense(
        _ title: String, category: UUID? = nil, paidBy: UUID? = nil, owner: UUID? = nil
    ) -> ExpenseRecord {
        ExpenseRecord(
            id: UUID(), title: title, categoryId: category, amountKurus: 100,
            spentOn: CalendarDay(.now), visibility: .household, installmentPlanId: nil,
            paidBy: paidBy, ownerId: owner, createdAt: nil)
    }

    @Test func whatIsMissingComesBackAndWhatExistsStays() {
        let id = UUID()
        var kept = expense("Market")
        var backup = home(id)
        backup.expenses = [kept, expense("Kira")]
        kept.title = "Market (düzeltildi)"
        var current = home(id)
        current.expenses = [kept]

        let restored = current.restoring(backup)

        #expect(restored.expenses.map(\.title).sorted() == ["Kira", "Market (düzeltildi)"])
        #expect(restored.expenses.map(\.id).contains(backup.expenses[1].id))
    }

    @Test func anotherHouseholdGetsNewIdentifiersAndNoDuplicatesTheSecondTime() {
        var backup = home()
        backup.expenses = [expense("Kira")]
        let current = home()

        let once = current.restoring(backup)
        let twice = once.restoring(backup)

        #expect(once.expenses.count == 1)
        #expect(once.expenses[0].id != backup.expenses[0].id)
        #expect(twice == once)
    }

    @Test func categoriesAreMatchedByNameAndExpensesFollow() {
        let old = CategoryRecord(
            id: UUID(), name: "market", symbol: "cart", color: "#000000", limitKurus: 0)
        let existing = CategoryRecord(
            id: UUID(), name: "Market", symbol: "cart", color: "#FFFFFF", limitKurus: 500)
        var backup = home()
        backup.categories = [old]
        backup.expenses = [expense("Ekmek", category: old.id)]
        var current = home()
        current.categories = [existing]

        let restored = current.restoring(backup)

        #expect(restored.categories == [existing])
        #expect(restored.expenses[0].categoryId == existing.id)
    }

    @Test func myRecordsBecomeMineAgainAndUnknownMembersAreDropped() {
        let newMe = UUID()
        var backup = home()
        backup.expenses = [
            expense("Benim", paidBy: me, owner: me), expense("Onun", paidBy: partner),
        ]
        backup.incomes = [
            IncomeRecord(id: UUID(), memberId: me, title: "Maaş", amountKurus: 1, day: 1),
            IncomeRecord(id: UUID(), memberId: partner, title: "Maaş", amountKurus: 1, day: 1),
        ]

        let restored = home(me: newMe).restoring(backup)

        #expect(restored.expenses.first { $0.title == "Benim" }?.paidBy == newMe)
        #expect(restored.expenses.first { $0.title == "Benim" }?.ownerId == newMe)
        #expect(restored.expenses.first { $0.title == "Onun" }?.paidBy == nil)
        #expect(restored.incomes.map(\.memberId) == [newMe])
    }

    @Test func stockWithTheSameNameAndUnitIsNotAddedTwice() {
        func milk(_ quantity: Int) -> StockRecord {
            StockRecord(
                id: UUID(), name: "Süt", unit: "litre", minimum: 1, place: "", symbol: "drop",
                quantity: quantity)
        }
        var backup = home()
        backup.stock = [milk(4)]
        var current = home()
        current.stock = [milk(1)]

        #expect(current.restoring(backup).stock == current.stock)
    }
}
