import Foundation

/// What the shared spending of this month is likely to reach. Everyday purchases go on at the pace
/// of the month so far; bills, instalments and refunds are known, so they count once.
struct MonthEndForecast: Equatable {
    /// Before this, a few days of shopping say little about the rest of the month.
    static let minimumDays = 7
    static let minimumPurchases = 5

    let spent: Decimal
    /// The bills still to be paid this month.
    let bills: [Decimal]
    /// The days of the month after today.
    let daysAhead: Int
    /// The everyday purchases expected on those days.
    let everyday: Decimal
    /// Zero when none is set.
    let budget: Decimal

    /// Nil while there is too little to go by.
    /// - Parameters:
    ///   - purchases: The everyday purchases of this month, without bills, instalments and refunds.
    ///   - days: The days they were made in, today included.
    init?(
        spent: Decimal, purchases: [Expense], days: Int, daysAhead: Int, bills: [Decimal],
        budget: Decimal
    ) {
        guard days >= Self.minimumDays, purchases.count >= Self.minimumPurchases else { return nil }
        // The two largest can be a fridge or a rent entered by hand. Unless their category has a
        // similar one, like the weekly shopping, they set the pace no more than the third.
        let third = purchases.map(\.amount).sorted(by: >)[2]
        let pace = Dictionary(grouping: purchases, by: \.category).values
            .reduce(Decimal(0)) { pace, purchases in
                let amounts = purchases.map(\.amount).sorted(by: >)
                let limit = max(third, amounts.dropFirst().first ?? 0)
                return amounts.reduce(pace) { $0 + min($1, limit) }
            }
        self.spent = spent
        self.bills = bills
        self.daysAhead = daysAhead
        everyday = pace * Decimal(daysAhead) / Decimal(days)
        self.budget = budget
    }

    var total: Decimal { spent + everyday + bills.reduce(0, +) }

    /// Without amounts it still says on which side of the budget the month is likely to end.
    func text(hidesAmount: Bool) -> String {
        let amount = total.formatted(.wholeLira)
        guard budget > 0 else {
            return hidesAmount
                ? String(localized: "Ay sonu tahmini gizli.")
                : String(localized: "Bu gidişle ay sonu yaklaşık \(amount).")
        }
        let difference = abs(total - budget)
        let distance = difference.formatted(.wholeLira)
        // Closer than what whole liras can show.
        if difference < 0.5 {
            return hidesAmount
                ? String(localized: "Bu gidişle ay sonu bütçe kadar.")
                : String(localized: "Bu gidişle ay sonu yaklaşık \(amount), bütçe kadar.")
        }
        if total < budget {
            return hidesAmount
                ? String(localized: "Bu gidişle ay sonu bütçenin altında.")
                : String(
                    localized:
                        "Bu gidişle ay sonu yaklaşık \(amount), bütçenin \(distance) altında.")
        }
        return hidesAmount
            ? String(localized: "Bu gidişle ay sonu bütçenin üzerinde.")
            : String(
                localized: "Bu gidişle ay sonu yaklaşık \(amount), bütçenin \(distance) üzerinde.")
    }
}

extension HouseholdStore {
    var monthEndForecast: MonthEndForecast? { monthEndForecast(on: .now) }

    func monthEndForecast(on now: Date) -> MonthEndForecast? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let month = calendar.dateInterval(of: .month, for: now),
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)
        else { return nil }
        let everyday = expenses.filter {
            !$0.isPersonal && $0.planID == nil && $0.subscriptionID == nil && $0.amount > 0
                && $0.date < tomorrow
        }
        guard let first = everyday.map(\.date).min() else { return nil }
        // Whoever starts in the middle of a month recorded nothing before; that is not a low pace.
        let start = max(month.start, calendar.startOfDay(for: first))
        func days(from start: Date, to end: Date) -> Int {
            calendar.dateComponents([.day], from: start, to: end).day ?? 0
        }
        return MonthEndForecast(
            spent: spentThisMonth,
            purchases: everyday.filter { $0.date >= month.start },
            days: days(from: start, to: tomorrow), daysAhead: days(from: tomorrow, to: month.end),
            bills: billPayments(on: now, before: month.end).map(\.amount), budget: monthlyBudget)
    }
}
