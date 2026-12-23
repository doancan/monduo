import Core
import Foundation
import Testing

@testable import DashboardFeature

@MainActor
@Suite("Yearly bills")
struct YearlyBillTests {
    private func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(
            Calendar.current.date(from: DateComponents(year: year, month: month, day: day)))
    }

    private func insurance(since: Date, lastPaid: Date? = nil) -> Subscription {
        Subscription(
            name: "Kasko", amount: 12_000, day: 15, symbol: "car", since: since,
            lastPaid: lastPaid, month: 3)
    }

    @Test func itIsDueOnceAYear() throws {
        let bill = insurance(since: try day(2025, 6, 1))
        #expect(bill.due(on: try day(2026, 1, 10)) == (try day(2026, 3, 15)))
        #expect(!bill.isOverdue(on: try day(2026, 1, 10)))
    }

    @Test func onceItIsPaidTheNextOneIsAYearAway() throws {
        let bill = insurance(since: try day(2025, 6, 1), lastPaid: try day(2026, 3, 15))
        #expect(bill.due(on: try day(2026, 3, 20)) == (try day(2027, 3, 15)))
        #expect(!bill.canBePaid(on: try day(2026, 3, 20)))
    }

    @Test func aMissedOneStaysForMonths() throws {
        let bill = insurance(since: try day(2025, 6, 1), lastPaid: nil)
        #expect(bill.due(on: try day(2026, 6, 1)) == (try day(2026, 3, 15)))
        #expect(bill.isOverdue(on: try day(2026, 6, 1)))
    }

    @Test func whatCameBeforeItWasAddedWasNotMissed() throws {
        let bill = insurance(since: try day(2026, 5, 1))
        #expect(bill.due(on: try day(2026, 5, 10)) == (try day(2027, 3, 15)))
    }

    @Test func theTwentyNinthOfFebruaryExistsEveryYear() throws {
        var bill = insurance(since: try day(2026, 1, 1))
        bill.month = 2
        bill.day = 29
        #expect(bill.due(on: try day(2026, 2, 1)) == (try day(2026, 2, 28)))
        #expect(bill.due(on: try day(2028, 1, 1)) == (try day(2028, 2, 29)))
    }

    @Test func itCountsAsATwelfthPerMonth() throws {
        let store = HouseholdStore(AccountTests.household())
        store.subscriptions = [insurance(since: .now)]
        #expect(store.subscriptionsMonthly == 1_000)
    }

    /// 1,240 has no exact twelfth, so twelve monthly shares would show as 1,240.00.
    @Test func itsYearlyTotalIsExactlyItsAmount() {
        let store = HouseholdStore(AccountTests.household())
        var bill = insurance(since: .now)
        bill.amount = 1_240
        store.subscriptions = [bill]
        #expect(bill.yearlyAmount == 1_240)
        #expect(store.subscriptionsYearly == 1_240)
    }

    @Test func theMonthSurvivesTheRoundTrip() throws {
        let store = HouseholdStore(AccountTests.household())
        store.subscriptions = [insurance(since: .now)]
        let snapshot = store.snapshot
        #expect(snapshot.subscriptions.first?.month == 3)
        #expect(HouseholdStore(snapshot).subscriptions.first?.month == 3)
    }

    /// Caches and backups of earlier versions have no month.
    @Test func aBillWithoutAMonthIsStillRead() throws {
        let json = """
            {"id":"\(UUID().uuidString)","name":"Su","amountKurus":100,"day":3,"symbol":"drop",
             "startedOn":"2026-01-01"}
            """
        let record = try JSONDecoder().decode(SubscriptionRecord.self, from: Data(json.utf8))
        #expect(record.month == nil)
    }
}
