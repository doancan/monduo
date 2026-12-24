import Core
import Foundation
import Testing

@testable import DashboardFeature

/// Cash until payday. Today is Wednesday 10 March 2027 and the payday Friday 9 April.
@MainActor
@Suite("Cash forecast", .timeLimit(.minutes(1)))
struct CashForecastTests {
    nonisolated static func date(_ month: Int, _ day: Int, hour: Int = 0) -> Date {
        Calendar.current.date(
            from: DateComponents(year: 2027, month: month, day: day, hour: hour)) ?? .distantPast
    }

    static func bill(_ name: String, _ amount: Decimal, day: Int) -> Subscription {
        Subscription(
            name: name, amount: amount, day: day, symbol: "bolt",
            since: Self.date(1, 1))
    }

    let now = Self.date(3, 10, hour: 12)

    /// ₺1.000 in the shared account, a buffer of ₺200 and nothing to pay.
    let store: HouseholdStore = {
        let store = HouseholdStore(AccountTests.household())
        store.safetyBuffer = 200
        store.incomes = [IncomeSource(member: store.me, title: "Maaş", amount: 1, day: 9)]
        return store
    }()

    /// Overdue, repeated, ordinary and too late payments of both kinds.
    func addPaymentsOfEveryKind() {
        store.statements = [
            CardStatement(bank: "Gecikmiş", amount: 50, due: Self.date(3, 5)),
            CardStatement(bank: "Banka", amount: 100, due: Self.date(3, 20, hour: 9)),
            CardStatement(bank: "Maaş günü", amount: 5_000, due: Self.date(4, 9)),
        ]
        store.subscriptions = [
            // Unpaid on 7 March, and again on 7 April.
            Self.bill("Elektrik", 40, day: 7),
            Self.bill("Su", 30, day: 20),
            Self.bill("Kira", 5_000, day: 9),
        ]
    }

    @Test func theDeductionsOfSafeToSpend() throws {
        addPaymentsOfEveryKind()
        // 9 March was yesterday; the next rent is on the payday itself.
        store.subscriptions[2].lastPaid = Self.date(3, 9)
        let goal = SavingsGoal(
            name: "Tatil", symbol: "star", saved: 0, target: 1_200,
            deadline: .now.addingTimeInterval(360 * 24 * 60 * 60))
        store.goals = [goal]
        let safe = store.safeToSpend(on: now)
        #expect(
            safe.deductions.map(\.title) == [
                String(localized: "\("Gecikmiş") ekstresi"),
                String(localized: "\("Banka") ekstresi"),
                String(localized: "\(3) fatura ve abonelik"),
                String(localized: "Birikim hedefleri (bu ay)"),
            ])
        #expect(safe.deductions.map(\.amount) == [50, 100, 110, goal.monthlyNeeded])
        #expect(safe.nextIncomeDate == Self.date(4, 9))
        #expect(safe.days == 30)
        #expect(safe.cash == 1_000)
        #expect(safe.buffer == 200)
    }

    @Test func theBalanceStepsDownOnEveryDayAPaymentIsDue() throws {
        addPaymentsOfEveryKind()
        store.subscriptions[2].lastPaid = Self.date(3, 9)
        let forecast = try #require(store.cashForecast(on: now))
        #expect(forecast.cash == 1_000)
        // What is overdue leaves today, and one day has one balance.
        #expect(
            forecast.days == [
                .init(date: Self.date(3, 10), balance: 910),
                .init(date: Self.date(3, 20), balance: 780),
                .init(date: Self.date(4, 7), balance: 740),
            ])
        #expect(forecast.end == Self.date(4, 9))
        #expect(forecast.endsOnPayday)
        #expect(forecast.hasPayments)
        #expect(forecast.lowest == .init(date: Self.date(4, 7), balance: 740))
    }

    /// The two answers come from the same payments; only savings have no day of their own.
    @Test func itEndsWhereSafeToSpendDoes() throws {
        addPaymentsOfEveryKind()
        for day in [1, 7, 10, 20, 31] {
            let now = Self.date(3, day, hour: 18)
            let safe = store.safeToSpend(on: now)
            let forecast = try #require(store.cashForecast(on: now))
            #expect(forecast.end == safe.nextIncomeDate)
            #expect(
                forecast.days.last?.balance
                    == safe.cash - safe.deductions.reduce(0) { $0 + $1.amount })
        }
    }

    @Test func withoutPaymentsTheMoneyStaysWhereItIs() throws {
        let forecast = try #require(store.cashForecast(on: now))
        #expect(!forecast.hasPayments)
        #expect(forecast.lowest == .init(date: Self.date(3, 10), balance: 1_000))
        #expect(forecast.level == .aboveBuffer)
    }

    @Test func withoutAnIncomeItEndsWithTheMonth() throws {
        store.incomes = []
        store.statements = [
            CardStatement(bank: "Banka", amount: 100, due: Self.date(3, 31)),
            CardStatement(bank: "Sonraki ay", amount: 100, due: Self.date(4, 1)),
        ]
        let forecast = try #require(store.cashForecast(on: now))
        #expect(!forecast.endsOnPayday)
        #expect(forecast.end == Self.date(4, 1))
        #expect(forecast.lowest == .init(date: Self.date(3, 31), balance: 900))
    }

    @Test func withoutAnAccountThereIsNothingToShow() {
        #expect(HouseholdStore(HouseholdSessionTests.household()).cashForecast(on: now) == nil)
    }

    /// Reaching the buffer or zero exactly is not below it.
    @Test(arguments: [
        (800, 0, CashForecast.Level.aboveBuffer),
        (801, 0, .belowBuffer(from: Self.date(3, 20))),
        (801, 199, .belowBuffer(from: Self.date(3, 20))),
        (801, 200, .belowZero(from: Self.date(3, 25))),
        (900, 100, .belowBuffer(from: Self.date(3, 20))),
    ])
    func itTellsFromWhichDayMoneyIsShort(
        first: Decimal, second: Decimal, level: CashForecast.Level
    ) throws {
        store.statements = [
            CardStatement(bank: "Banka", amount: first, due: Self.date(3, 20)),
            CardStatement(bank: "Diğer", amount: second, due: Self.date(3, 25)),
        ]
        #expect(try #require(store.cashForecast(on: now)).level == level)
    }

    @Test func theBalanceOfADayIsWhatTheLastPaymentLeft() throws {
        store.statements = [CardStatement(bank: "Banka", amount: 100, due: Self.date(3, 20))]
        let forecast = try #require(store.cashForecast(on: now))
        #expect(forecast.balance(on: Self.date(3, 19, hour: 23)) == 1_000)
        #expect(forecast.balance(on: Self.date(3, 20, hour: 1)) == 900)
        #expect(forecast.balance(on: Self.date(4, 8)) == 900)
        #expect(forecast.balance(on: Self.date(3, 9)) == 1_000)
    }

    /// Hiding amounts keeps the day readable and leaves no amount to read aloud.
    @Test func theSentenceLosesOnlyTheAmount() throws {
        store.statements = [CardStatement(bank: "Banka", amount: 123, due: Self.date(3, 20))]
        let forecast = try #require(store.cashForecast(on: now))
        let day = Self.date(3, 20).formatted(.dateTime.day().month(.wide))
        #expect(forecast.lowestText(hidesAmount: false).contains(Decimal(877).lira))
        #expect(forecast.lowestText(hidesAmount: false).contains(day))
        #expect(forecast.lowestText(hidesAmount: true).contains(day))
        #expect(!forecast.lowestText(hidesAmount: true).contains("877"))
    }

    @Test func aNegativeAxisLabelIsShortenedToo() {
        #expect((-5_000.0).thousandsLabel == String(localized: "\("-5") bin"))
    }

    /// Without the word joiner a line could end between the sign and the number.
    @Test func aBalanceBelowZeroHasAMinusSignThatStaysWithIt() {
        #expect(Decimal(-1_452).balanceLira == "\u{2212}\u{2060}\(Decimal(1_452).lira)")
        #expect(Decimal(1_452).balanceLira == Decimal(1_452).lira)
    }
}
