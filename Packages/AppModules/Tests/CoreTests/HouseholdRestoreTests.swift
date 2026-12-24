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

    @Test func aNewHomeGetsItsLimitsAndSettingsBack() {
        func market(_ limit: Int) -> CategoryRecord {
            CategoryRecord(
                id: UUID(), name: "Market", symbol: "cart", color: "#000000", limitKurus: limit)
        }
        var backup = home()
        backup.categories = [market(500)]
        backup.settings = BudgetSettings(
            monthlyBudgetKurus: 900, cashKurus: 5, bufferKurus: 7, method: "monthly",
            splitRule: "income")
        var current = home()
        current.categories = [market(0)]
        current.settings = BudgetSettings(
            monthlyBudgetKurus: 0, cashKurus: 50, bufferKurus: 100_000, method: "payday",
            splitRule: "equal")

        let restored = current.restoring(backup)

        #expect(restored.categories.map(\.limitKurus) == [500])
        #expect(
            restored.settings
                == BudgetSettings(
                    monthlyBudgetKurus: 900, cashKurus: 50, bufferKurus: 7, method: "monthly",
                    splitRule: "income"))
    }

    @Test func anAccountComesBackWithItsBalanceOnce() throws {
        let day = try #require(CalendarDay(text: "2026-12-24"))
        let account = AccountRecord(
            id: UUID(), name: "Vadesiz", kind: .bank, openingKurus: 1_000,
            openedOn: try #require(CalendarDay(text: "2026-12-01")), balanceKurus: 700)
        var backup = home()
        backup.accounts = [account]
        backup.settings = BudgetSettings(
            monthlyBudgetKurus: 0, cashKurus: 700, bufferKurus: 0, method: "payday",
            splitRule: "equal")
        backup.expenses = [
            ExpenseRecord(
                id: UUID(), title: "Süt", amountKurus: 300, spentOn: day, visibility: .household,
                accountId: account.id)
        ]
        let restored = home().restoring(backup, on: day)
        #expect(restored.accounts.map(\.openingKurus) == [700])
        #expect(restored.accounts.map(\.openedOn) == [day])
        #expect(restored.expenses.map(\.accountId) == [nil])
        // 1.0 wrote the money as a total; the account already brings it.
        #expect(restored.settings?.cashKurus == 0)
        #expect(restored.restoring(backup, on: day) == restored)
    }

    @Test func whatWasPaidOrBoughtDoesNotComeBackOpenInTheSameHome() {
        let id = UUID()
        var backup = home(id)
        backup.statements = [
            StatementRecord(
                id: UUID(), bank: "Banka", amountKurus: 100, dueOn: CalendarDay(.now))
        ]
        backup.shopping = [ShoppingRecord(id: UUID(), name: "Süt", category: "dairy")]
        #expect(home(id).restoring(backup) == home(id).restoring(home(id)))
        #expect(home().restoring(backup).statements.count == 1)
        #expect(home().restoring(backup).shopping.count == 1)

        backup.statements[0].paidOn = CalendarDay(.now)
        #expect(home().restoring(backup).statements.isEmpty)
    }

    /// Spending from a shared account is nobody's debt, also once its link is gone.
    @Test(arguments: [true, nil]) func householdMoneyStaysHouseholdMoney(mark: Bool?) {
        let account = UUID()
        var backup = home()
        backup.accounts = [
            AccountRecord(
                id: account, name: "Ortak", kind: .bank, openingKurus: 0,
                openedOn: CalendarDay(.now), visibility: .household, balanceKurus: 0)
        ]
        var rent = expense("Kira")
        rent.accountId = account
        rent.fromSharedMoney = mark
        backup.expenses = [rent, expense("Market")]
        let restored = home().restoring(backup)
        #expect(restored.expenses.map(\.fromSharedMoney) == [true, nil])
        let sent = restored.changes(from: home()).compactMap { change -> Bool? in
            guard case .saveExpense(let record) = change else { return nil }
            return record.fromSharedMoney ?? false
        }
        #expect(sent.sorted { $0 && !$1 } == [true, false])
    }

    /// Nobody had joined the new household when it was first recorded.
    @Test func inAnotherHouseholdARecordIsAsNewAsTheRestore() {
        var old = expense("Kira")
        old.createdAt = .distantPast
        let day = CalendarDay(.now)
        var backup = home()
        backup.expenses = [old]
        backup.installments = [
            InstallmentRecord(
                id: UUID(), title: "Telefon", card: "Kart", monthlyKurus: 100, totalCount: 3,
                startedOn: day, visibility: .household, createdAt: .distantPast)
        ]
        #expect(home().restoring(backup, on: day).expenses[0].createdAt == day.date())
        #expect(home().restoring(backup, on: day).installments[0].createdAt == day.date())
        #expect(
            home(backup.household.id).restoring(backup, on: day).expenses[0].createdAt
                == .distantPast)
    }
}
