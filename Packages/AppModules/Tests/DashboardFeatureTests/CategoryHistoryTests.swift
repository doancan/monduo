import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
@Suite("Category history")
struct CategoryHistoryTests {
    let store = HouseholdStore(AccountTests.household())

    private func date(monthsAgo: Int) throws -> Date {
        let calendar = Calendar.current
        let start = try #require(calendar.dateInterval(of: .month, for: .now)?.start)
        return try #require(calendar.date(byAdding: .month, value: -monthsAgo, to: start))
    }

    @Test func eachMonthHoldsItsOwnSpending() throws {
        store.addExpense(title: "Bu ay", amount: 300, category: "Market")
        store.addExpense(
            title: "Geçen ay", amount: 200, category: "Market", date: try date(monthsAgo: 1))
        store.addExpense(
            title: "Çok eski", amount: 900, category: "Market", date: try date(monthsAgo: 6))
        store.addExpense(title: "Başka", amount: 50, category: "Ulaşım")

        #expect(store.spending(in: "Market").map(\.amount) == [0, 0, 0, 0, 200, 300])
    }

    @Test func personalRecordsStayOutAsInTheTotals() {
        store.addExpense(
            title: "Hediye", amount: 300, category: "Market", visibility: .personal)
        #expect(store.spending(in: "Market").allSatisfy { $0.amount == 0 })
    }

    @Test func laterSharesOfAPurchaseCountInTheirMonth() throws {
        store.installments = [
            Installment(
                title: "Buzdolabı", card: "", category: "Market", monthly: 100, totalCount: 3,
                startedOn: try date(monthsAgo: 1), paidBy: store.me)
        ]
        // The first share is a record of its own.
        #expect(store.spending(in: "Market").last?.amount == 100)
    }
}
