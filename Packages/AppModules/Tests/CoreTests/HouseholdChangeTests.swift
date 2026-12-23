import Core
import Foundation
import Testing

@Suite("Household changes")
struct HouseholdChangeTests {
    let me = UUID()
    let milk = StockRecord(
        id: UUID(), name: "Süt", unit: "litre", minimum: 1, place: "Mutfak", symbol: "drop",
        quantity: 2)

    func snapshot(_ edit: (inout HouseholdSnapshot) -> Void = { _ in }) -> HouseholdSnapshot {
        var snapshot = HouseholdSnapshot(
            me: me,
            household: .init(
                id: UUID(uuid: (1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)), name: "Ev"),
            members: [.init(userId: me, role: .owner, displayName: nil)], stock: [milk])
        edit(&snapshot)
        return snapshot
    }

    @Test func anUnchangedHouseholdSendsNothing() {
        #expect(snapshot().changes(from: snapshot()).isEmpty)
    }

    @Test func usingStockIsSentAsAMovement() {
        let changes = snapshot { $0.stock[0].quantity = 0 }.changes(from: snapshot())
        guard case .moveStock(_, let item, let delta) = changes.first else {
            Issue.record("Expected a movement, got \(changes)")
            return
        }
        #expect(changes.count == 1)
        #expect(item == milk.id)
        #expect(delta == -2)
    }

    @Test func aNewItemIsSavedBeforeItsStockIsCounted() {
        var coffee = milk
        coffee.id = UUID()
        coffee.name = "Kahve"
        let changes = snapshot { $0.stock.append(coffee) }.changes(from: snapshot())
        var saved = coffee
        saved.quantity = 0
        #expect(changes.first == .saveStock(saved))
        #expect(changes.count == 2)
    }

    @Test func recordsMoveOutOfACategoryBeforeItIsDeleted() {
        let old = CategoryRecord(
            id: UUID(), name: "Eski", symbol: "cart", color: "#000000", limitKurus: 0)
        let expense = ExpenseRecord(
            id: UUID(), title: "Migros", categoryId: old.id, amountKurus: 100,
            spentOn: CalendarDay(.now), visibility: .household)
        let before = snapshot {
            $0.categories = [old]
            $0.expenses = [expense]
        }
        var moved = expense
        moved.categoryId = nil
        let changes = snapshot { $0.expenses = [moved] }.changes(from: before)
        #expect(changes == [.saveExpense(moved), .delete(.categories, old.id)])
    }

    @Test func aCacheOfTheFirstVersionStillOpens() throws {
        var old = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot { _ in }))
                as? [String: Any])
        old["accounts"] = nil
        old["transfers"] = nil
        let data = try JSONSerialization.data(withJSONObject: old)
        #expect(try JSONDecoder().decode(HouseholdSnapshot.self, from: data) == snapshot { _ in })

        // A payment queued before accounts existed.
        let queued = HouseholdChange.payStatement(UUID(), on: CalendarDay(.now))
        let text = String(decoding: try JSONEncoder().encode(queued), as: UTF8.self)
        #expect(!text.contains("from"))
        #expect(
            try JSONDecoder().decode(HouseholdChange.self, from: Data(text.utf8)) == queued)
    }

    @Test func anAccountIsSavedBeforeAndDeletedAfterWhatRefersToIt() {
        let account = AccountRecord(
            id: UUID(), name: "Nakit", kind: .cash, openingKurus: 5, openedOn: CalendarDay(.now),
            balanceKurus: 5)
        let expense = ExpenseRecord(
            id: UUID(), title: "Süt", amountKurus: 1, spentOn: CalendarDay(.now),
            visibility: .household, accountId: account.id)
        let empty = snapshot { _ in }
        let full = snapshot {
            $0.accounts = [account]
            $0.expenses = [expense]
        }
        // The balance follows from the movements, so it is never sent.
        var sent = account
        sent.balanceKurus = 0
        #expect(full.changes(from: empty) == [.saveAccount(sent), .saveExpense(expense)])
        #expect(
            empty.changes(from: full)
                == [.delete(.expenses, expense.id), .delete(.accounts, account.id)])
    }

    @Test func puttingAnItemInTheCartOnlyUpdatesTheCart() {
        let entry = ShoppingRecord(id: UUID(), name: "Ekmek", category: "bakery")
        var inCart = entry
        inCart.inCartAt = Date(timeIntervalSince1970: 0)
        let changes = snapshot { $0.shopping = [inCart] }.changes(
            from: snapshot { $0.shopping = [entry] })
        #expect(changes == [.setInCart(entry.id, at: inCart.inCartAt)])
    }

    @Test func calendarDaysIgnoreTheTimeZone() throws {
        let day = try #require(CalendarDay(text: "2026-03-05"))
        #expect(day.text == "2026-03-05")
        #expect(CalendarDay(day.date()) == day)
        #expect(CalendarDay(text: "2026-13-05") == nil)
        #expect(CalendarDay(text: "dün") == nil)
    }
}

@Suite("Budget settings and days")
struct SettingsAndDayTests {
    @Test func onlyTheChangedSettingIsSent() {
        let old = BudgetSettings(
            monthlyBudgetKurus: 100, cashKurus: 200, bufferKurus: 300, method: "payday",
            splitRule: "equal")
        var new = old
        new.splitRule = "byIncome"
        let change = BudgetSettingsChange(from: old, to: new)
        #expect(change.splitRule == "byIncome")
        #expect(change.cashKurus == nil)
        #expect(change.monthlyBudgetKurus == nil)
    }

    @Test func daysAreGregorianOnEveryPhone() {
        #expect(CalendarDay.calendar.identifier == .gregorian)
        #expect(CalendarDay(CalendarDay(text: "2026-12-23")?.date() ?? .now).text == "2026-12-23")
    }
}
