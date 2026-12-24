import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
struct FindingRecordsTests {
    let store = HouseholdStore(AccountTests.household())

    // MARK: Editing bills

    @Test func editingABillKeepsItsHistory() {
        let since = Calendar.current.date(byAdding: .month, value: -6, to: .now) ?? .now
        let paid = Calendar.current.date(byAdding: .day, value: -3, to: .now) ?? .now
        let bill = Subscription(
            name: "İnternet", amount: 400, day: 5, symbol: "wifi", since: since, lastPaid: paid)
        store.subscriptions = [bill]

        store.update(bill, name: "Fiber internet", amount: 450, day: 12, symbol: "bolt")

        let edited = store.subscriptions[0]
        #expect(edited.id == bill.id)
        #expect(edited.since == since)
        #expect(edited.lastPaid == paid)
        #expect(edited.name == "Fiber internet")
        #expect(edited.amount == 450)
        #expect(edited.day == 12)
        #expect(edited.symbol == "bolt")
    }

    @Test func aBlankNameKeepsTheOldOne() {
        let bill = Subscription(name: "Elektrik", amount: 400, day: 5, symbol: "bolt")
        store.subscriptions = [bill]

        store.update(bill, name: "   ", amount: 400, day: 5, symbol: "bolt")

        #expect(store.subscriptions[0].name == "Elektrik")
    }

    @Test func editingAMissingBillChangesNothing() {
        let bill = Subscription(name: "Elektrik", amount: 400, day: 5, symbol: "bolt")
        store.subscriptions = [bill]
        let stranger = Subscription(name: "Su", amount: 100, day: 9, symbol: "drop")

        store.update(stranger, name: "Doğalgaz", amount: 300, day: 1, symbol: "flame")

        #expect(store.subscriptions == [bill])
    }

    // MARK: Summary of shown records

    @Test func theSummaryAddsUpThisMonthsRecordsAndNetsRefunds() {
        store.addExpense(title: "Market", amount: 300, category: "Market")
        store.addExpense(title: "İade", amount: -50, category: "Market")
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
        store.addExpense(title: "Eski", amount: 900, category: "Market", date: lastMonth)

        let summary = store.monthSummary(of: store.expenses)

        #expect(summary.count == 2)
        #expect(summary.total == 250)
    }

    @Test func theSummaryOfNothingIsZero() {
        let summary = store.monthSummary(of: [])
        #expect(summary.count == 0)
        #expect(summary.total == 0)
    }

    // MARK: First-run card

    @Test func theSetupCardStaysDismissedForThatHouseholdOnly() {
        let household = UUID()
        let other = UUID()
        defer {
            UserDefaults.standard.removeObject(
                forKey: HouseholdStore.setupCardDismissedKey(for: household))
        }
        store.householdID = household
        #expect(!store.isSetupCardDismissed)

        store.dismissSetupCard()
        #expect(store.isSetupCardDismissed)

        let reopened = HouseholdStore(AccountTests.household())
        reopened.householdID = household
        #expect(reopened.isSetupCardDismissed)

        store.householdID = other
        #expect(!store.isSetupCardDismissed)
    }

    @Test func aLongHistoryIsSearchedByTitleAndCategory() {
        let store = HouseholdStore.sample()
        let shops = ["Migros", "Şok", "Eczane", "KILIF dünyası"]
        store.expenses = (0..<5_000).map {
            Expense(
                title: shops[$0 % 4], category: $0 % 4 == 2 ? "Sağlık" : "Market", amount: 10,
                date: .now, paidBy: store.me, visibility: .household)
        }
        #expect(store.expenses(matching: "kilif").count == 1_250)
        #expect(store.expenses(matching: "saglik ").count == 1_250)
        #expect(store.expenses(matching: "yok böyle").isEmpty)
        #expect(store.expenses(matching: "").count == 5_000)
    }

    @Test func aStatementIsFoundByItsBankAndByWhatItIs() {
        let store = HouseholdStore(
            AccountTests.household {
                $0.statements = ["Garanti BBVA", "Akbank"].map {
                    StatementRecord(
                        id: UUID(), bank: $0, amountKurus: 10_000, dueOn: CalendarDay(.now))
                }
            })
        #expect(store.statements(matching: "garanti").map(\.bank) == ["Garanti BBVA"])
        #expect(store.statements(matching: "ekstre").count == 2)
        #expect(store.statements(matching: "e").isEmpty)
        #expect(store.statements(matching: "süt").isEmpty)
    }

    @Test func aRecentSearchIsNotSuggestedAgain() {
        let store = HouseholdStore.sample()
        store.recentSearches = ["garanti"]
        #expect(store.searchSuggestions == ["HDMI kablo", "Pil", "Fatura"])
    }
}
