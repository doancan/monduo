import Foundation

/// The time until the next income and what has to be paid before it. Both "safe to spend" and the
/// cash forecast are calculated from this, so they never disagree.
struct IncomePeriod {
    struct Payment {
        enum Source {
            case statement(CardStatement)
            case bill(Subscription)
        }

        let source: Source
        /// Before today when it is overdue.
        let due: Date

        var amount: Decimal {
            switch source {
            case .statement(let statement): statement.amount
            case .bill(let bill): bill.amount
            }
        }
    }

    /// Nil when no income is set: the period then ends with the month.
    let nextIncome: IncomeSource?
    /// The day the income arrives. What is due on it is paid from the new income.
    let end: Date
    let payments: [Payment]
}

/// The money expected in the spendable accounts on each day until the next income. It knows only
/// the recorded payments, not what will be spent from day to day.
struct CashForecast: Equatable {
    /// The balance once everything due on that day has been paid.
    struct Day: Equatable {
        let date: Date
        let balance: Decimal
    }

    enum Level: Equatable {
        case aboveBuffer
        case belowBuffer(from: Date)
        case belowZero(from: Date)
    }

    /// Before any of the payments, also those of today.
    let cash: Decimal
    let buffer: Decimal
    let end: Date
    let endsOnPayday: Bool
    let hasPayments: Bool
    /// Today, then every day with a payment.
    let days: [Day]
    let lowest: Day

    init(cash: Decimal, buffer: Decimal, period: IncomePeriod, now: Date) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // What is overdue is still to be paid: today at the earliest.
        let due = Dictionary(grouping: period.payments) {
            max(today, calendar.startOfDay(for: $0.due))
        }
        func balance(_ balance: Decimal, after day: Date) -> Decimal {
            due[day, default: []].reduce(balance) { $0 - $1.amount }
        }
        var days = [Day(date: today, balance: balance(cash, after: today))]
        var lowest = days[0]
        for date in due.keys.sorted() where date > today {
            let day = Day(date: date, balance: balance(days[days.count - 1].balance, after: date))
            days.append(day)
            if day.balance < lowest.balance { lowest = day }
        }
        self.cash = cash
        self.buffer = buffer
        end = period.end
        endsOnPayday = period.nextIncome != nil
        hasPayments = !period.payments.isEmpty
        self.days = days
        self.lowest = lowest
    }

    var today: Date { days[0].date }

    /// Zero is worse than the buffer, so it is reported first.
    var level: Level {
        if let day = days.first(where: { $0.balance < 0 }) { return .belowZero(from: day.date) }
        if let day = days.first(where: { $0.balance < buffer }) {
            return .belowBuffer(from: day.date)
        }
        return .aboveBuffer
    }

    func balance(on date: Date) -> Decimal {
        (days.last { $0.date <= date } ?? days[0]).balance
    }

    // MARK: In words

    func lowestText(hidesAmount: Bool) -> String {
        let day =
            lowest.date == today ? String(localized: "bugün") : Self.dayAndMonth(lowest.date)
        return hidesAmount
            ? String(localized: "En düşük: \(day)")
            : String(localized: "En düşük: \(day), \(lowest.balance.balanceLira)")
    }

    var levelText: String {
        switch level {
        case .aboveBuffer:
            buffer > 0
                ? String(localized: "Hesaplardaki para tamponun altına inmiyor.")
                : String(localized: "Hesaplardaki para sıfırın altına inmiyor.")
        case .belowBuffer(today): String(localized: "Hesaplardaki para bugün tamponun altında.")
        case .belowBuffer(let day):
            String(
                localized: "Hesaplardaki para \(Self.dayAndMonth(day)) günü tamponun altına iniyor."
            )
        case .belowZero(today): String(localized: "Hesaplardaki para bugün sıfırın altında.")
        case .belowZero(let day):
            String(
                localized: "Hesaplardaki para \(Self.dayAndMonth(day)) günü sıfırın altına iniyor.")
        }
    }

    private static func dayAndMonth(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide))
    }
}

extension HouseholdStore {
    func incomePeriod(on now: Date) -> IncomePeriod {
        let next =
            incomes
            .map { ($0, Self.nextOccurrence(of: $0.day, after: now)) }
            .min { $0.1 < $1.1 }
        let end = next?.1 ?? Self.nextOccurrence(of: 1, after: now, isPayday: false)
        let statementPayments = statements.map {
            IncomePeriod.Payment(source: .statement($0), due: $0.due)
        }
        return IncomePeriod(
            nextIncome: next?.0, end: end,
            payments: statementPayments.filter { $0.due < end }
                + billPayments(on: now, before: end))
    }

    /// The bills still to be paid before a day, overdue ones included.
    func billPayments(on now: Date, before end: Date) -> [IncomePeriod.Payment] {
        subscriptions.flatMap { bill in
            // An overdue bill comes round again, possibly before the end.
            let next = bill.isOverdue(on: now) ? [bill.nextRenewal(on: now)] : []
            return ([bill.due(on: now)] + next).map {
                IncomePeriod.Payment(source: .bill(bill), due: $0)
            }
        }
        .filter { $0.due < end }
    }

    var cashForecast: CashForecast? { cashForecast(on: .now) }

    /// Nil while no account is tracked: without a balance there is nothing to start from.
    func cashForecast(on now: Date) -> CashForecast? {
        guard tracksCash else { return nil }
        return CashForecast(
            cash: cashOnHand, buffer: safetyBuffer, period: incomePeriod(on: now), now: now)
    }
}
