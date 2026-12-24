import Core
import Foundation
import Testing

@testable import DashboardFeature

/// Shared spending at the end of the month. Unless a test says otherwise, today is 10 March 2027.
@MainActor
@Suite("Month-end forecast", .timeLimit(.minutes(1)))
struct MonthEndForecastTests {
    nonisolated static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(
            from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    nonisolated static func date(_ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Calendar.current.date(
            from: DateComponents(year: 2027, month: month, day: day, hour: hour)) ?? .distantPast
    }

    let store = HouseholdStore(AccountTests.household())
    let now = Self.date(3, 10)

    func spend(
        _ amount: Decimal, on date: Date, visibility: Visibility = .household,
        category: String = "Market", plan: Installment.ID? = nil, bill: Subscription.ID? = nil
    ) {
        store.expenses.append(
            Expense(
                title: "Harcama", category: category, amount: amount, date: date,
                paidBy: store.me, visibility: visibility, planID: plan, subscriptionID: bill))
    }

    /// ₺100 on each of these days of March 2027.
    func spendDaily(_ days: ClosedRange<Int> = 1...10, _ amount: Decimal = 100) {
        for day in days { spend(amount, on: Self.date(3, day)) }
    }

    func forecast(on now: Date) -> MonthEndForecast? {
        store.recalculate(now: now)
        return store.monthEndForecast(on: now)
    }

    func bill(_ amount: Decimal, day: Int, month: Int? = nil) -> Subscription {
        Subscription(
            name: "Fatura", amount: amount, day: day, symbol: "bolt",
            since: Self.date(2026, 1, 1), lastPaid: Self.date(2027, 2, day), month: month)
    }

    // MARK: Everyday spending

    @Test func everydaySpendingGoesOnAtThePaceOfTheMonth() throws {
        spendDaily()
        let forecast = try #require(forecast(on: now))
        #expect(forecast.spent == 1_000)
        #expect(forecast.daysAhead == 21)
        #expect(forecast.everyday == 2_100)
        #expect(forecast.total == 3_100)
    }

    /// The rest of the month is 18 days in February, 19 in a leap year, 20 in April.
    @Test(arguments: [(2027, 2, 18), (2028, 2, 19), (2027, 4, 20), (2027, 5, 21)])
    func theLengthOfTheMonthCounts(year: Int, month: Int, daysAhead: Int) throws {
        for day in 1...10 { spend(100, on: Self.date(year, month, day)) }
        let forecast = try #require(forecast(on: Self.date(year, month, 10)))
        #expect(forecast.daysAhead == daysAhead)
        #expect(forecast.total == 1_000 + 100 * Decimal(daysAhead))
    }

    @Test func aBigPurchaseIsNotMultiplied() throws {
        spendDaily()
        spend(30_000, on: Self.date(3, 4))
        let forecast = try #require(forecast(on: now))
        // Eleven purchases of 100 in ten days.
        #expect(forecast.everyday == 2_310)
        #expect(forecast.total == 33_310)
    }

    /// Rent and a loan entered by hand, for example.
    @Test func neitherAreTwo() throws {
        spendDaily()
        spend(30_000, on: Self.date(3, 1), category: "Kira")
        spend(20_000, on: Self.date(3, 2), category: "Kredi")
        #expect(try #require(forecast(on: now)).everyday == 2_520)
    }

    /// Leaving it out would promise a month under budget to whoever shops once a week.
    @Test func aLargeWeeklyShopIsPartOfThePace() throws {
        spendDaily()
        spend(3_000, on: Self.date(3, 3))
        spend(3_000, on: Self.date(3, 10))
        #expect(try #require(forecast(on: now)).everyday == 14_700)
    }

    /// Large but regular shopping is the pace itself.
    @Test func equalLargePurchasesAllCount() throws {
        spend(2_000, on: Self.date(2, 20))
        for day in [2, 4, 6, 8, 10] { spend(2_000, on: Self.date(3, day)) }
        #expect(try #require(forecast(on: now)).everyday == 21_000)
    }

    @Test func aRefundCountsOnceAndNeverTurnsThePaceAround() throws {
        spendDaily()
        spend(-5_000, on: Self.date(3, 9))
        let forecast = try #require(forecast(on: now))
        #expect(forecast.spent == -4_000)
        #expect(forecast.everyday == 2_100)
    }

    @Test func personalSpendingIsLeftOut() throws {
        spendDaily()
        spend(900, on: Self.date(3, 9), visibility: .personal)
        #expect(try #require(forecast(on: now)).total == 3_100)
    }

    /// A household that starts on the 11th has not spent nothing for ten days.
    @Test func aHouseholdThatStartsMidMonthIsMeasuredFromItsFirstRecord() throws {
        spendDaily(11...20)
        #expect(try #require(forecast(on: Self.date(3, 20))).everyday == 1_100)
        // With older records the empty days are really empty.
        spend(100, on: Self.date(2, 20))
        #expect(try #require(forecast(on: Self.date(3, 20))).everyday == 550)
    }

    // MARK: Fixed payments

    @Test func aBillStillDueCountsOnceAtItsAmount() throws {
        spendDaily()
        store.subscriptions = [bill(50, day: 10), bill(400, day: 31), bill(70, day: 5)]
        // The one of the 5th was paid.
        store.subscriptions[2].lastPaid = Self.date(3, 5)
        let forecast = try #require(forecast(on: now))
        #expect(forecast.bills == [50, 400])
        #expect(forecast.total == 3_550)
    }

    @Test func anOverdueBillIsStillToBePaid() throws {
        spendDaily()
        store.subscriptions = [bill(70, day: 5)]
        #expect(try #require(forecast(on: now)).bills == [70])
    }

    @Test func aPaidBillIsSpentAndNotExtrapolated() throws {
        spendDaily()
        store.subscriptions = [bill(600, day: 5)]
        store.subscriptions[0].lastPaid = Self.date(3, 5)
        spend(600, on: Self.date(3, 5), bill: store.subscriptions[0].id)
        let forecast = try #require(forecast(on: now))
        #expect(forecast.bills.isEmpty)
        #expect(forecast.total == 3_700)
    }

    @Test func aYearlyBillCountsInFullInItsMonthOnly() throws {
        spendDaily()
        var insurance = bill(12_000, day: 15, month: 3)
        insurance.lastPaid = Self.date(2026, 3, 15)
        store.subscriptions = [insurance]
        #expect(try #require(forecast(on: now)).bills == [12_000])
        store.subscriptions[0].month = 4
        #expect(try #require(forecast(on: now)).bills.isEmpty)
    }

    /// This month's share is in the spending from the 1st, whether it is the first one or a later one.
    @Test func instalmentsCountOnce() throws {
        spendDaily()
        let new = Installment(
            title: "Telefon", card: "", category: "Market", monthly: 1_000, totalCount: 6,
            startedOn: Self.date(3, 3))
        let old = Installment(
            title: "Koltuk", card: "", category: "Market", monthly: 500, totalCount: 6,
            startedOn: Self.date(1, 3))
        store.installments = [new, old]
        spend(1_000, on: Self.date(3, 3), plan: new.id)
        let forecast = try #require(forecast(on: now))
        #expect(forecast.spent == 2_500)
        #expect(forecast.total == 4_600)
    }

    /// The purchases on the card were counted when they were made.
    @Test func cardStatementsAreNotSpending() throws {
        spendDaily()
        store.statements = [CardStatement(bank: "Banka", amount: 9_000, due: Self.date(3, 20))]
        #expect(try #require(forecast(on: now)).total == 3_100)
    }

    // MARK: When it is shown

    @Test func theFirstWeekIsTooEarly() {
        for day in 1...7 { spend(100, on: Self.date(3, day, hour: 0)) }
        #expect(forecast(on: Self.date(3, 1)) == nil)
        #expect(forecast(on: Self.date(3, 6, hour: 23)) == nil)
        #expect(forecast(on: Self.date(3, 7, hour: 0)) != nil)
    }

    @Test func aWeekOfRecordsIsNeededAlsoLaterInTheMonth() {
        spendDaily(14...20)
        #expect(forecast(on: Self.date(3, 19)) == nil)
        #expect(forecast(on: Self.date(3, 20)) != nil)
    }

    @Test func fourPurchasesAreTooFew() {
        spendDaily(1...4)
        // None of these says anything about the everyday pace.
        spend(100, on: Self.date(3, 5), bill: UUID())
        spend(100, on: Self.date(3, 5), plan: UUID())
        spend(-100, on: Self.date(3, 5))
        spend(100, on: Self.date(2, 5))
        #expect(forecast(on: now) == nil)
        spend(100, on: Self.date(3, 6))
        #expect(forecast(on: now) != nil)
    }

    @Test func onTheLastDayOnlyWhatIsDueIsAdded() throws {
        spendDaily()
        store.subscriptions = [bill(400, day: 31)]
        let forecast = try #require(forecast(on: Self.date(3, 31, hour: 23)))
        #expect(forecast.daysAhead == 0)
        #expect(forecast.everyday == 0)
        #expect(forecast.total == store.spentThisMonth + 400)
    }

    /// Also when nothing is left to estimate: one rule for when the line is there.
    @Test func fourPurchasesAreTooFewOnTheLastDayToo() {
        spendDaily(1...4)
        #expect(forecast(on: Self.date(3, 31)) == nil)
    }

    // MARK: In words

    private func text(budget: Decimal, hidesAmount: Bool = false) throws -> String {
        store.monthlyBudget = budget
        return try #require(forecast(on: now)).text(hidesAmount: hidesAmount)
    }

    @Test func theSentenceComparesWithTheBudget() throws {
        spendDaily()
        let total = Decimal(3_100).formatted(.wholeLira)
        let difference = Decimal(100).formatted(.wholeLira)
        #expect(try text(budget: 0) == String(localized: "Bu gidişle ay sonu yaklaşık \(total)."))
        #expect(
            try text(budget: 3_200)
                == String(
                    localized:
                        "Bu gidişle ay sonu yaklaşık \(total), bütçenin \(difference) altında."))
        #expect(
            try text(budget: 3_000)
                == String(
                    localized:
                        "Bu gidişle ay sonu yaklaşık \(total), bütçenin \(difference) üzerinde."))
        // Less than one lira apart is not "₺0 under".
        #expect(
            try text(budget: Decimal(string: "3100.4") ?? 0)
                == String(localized: "Bu gidişle ay sonu yaklaşık \(total), bütçe kadar."))
    }

    @Test func hiddenAmountsLeaveNoNumberToReadAloud() throws {
        spendDaily()
        let texts = try [0, 3_200, 3_000, 3_100].map { try text(budget: $0, hidesAmount: true) }
        #expect(Set(texts).count == 4)
        #expect(texts.allSatisfy { !$0.contains(where: \.isNumber) })
    }
}
