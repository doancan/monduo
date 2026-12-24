import Core
import Foundation

extension HouseholdStore {
    var subscriptionsYearly: Decimal { subscriptions.reduce(0) { $0 + $1.yearlyAmount } }

    /// Months shown in the statistics, this one included.
    private static let historyLength = 6
    /// December 2026 on the running count of `Installment.monthIndex`. Before it, members settled
    /// outside the app, so older spending is nobody's open debt.
    private static let settlementStartMonth = 2026 * 12 + 11

    /// Recomputes everything that follows from the records. One pass over the spending, run when the
    /// records change, so that scrolling and drawing never pay for it.
    func recalculate(now: Date = .now) {
        guard !isLoading else { return }
        recalculateBalances()
        recalculatePayments(now: now)
        // The sample's totals are made up and richer than its few records.
        guard !isSample else { return }
        let calendar = Calendar.current
        let thisMonth = Installment.monthIndex(now)
        let today = calendar.component(.day, from: now)

        var months = [Decimal](repeating: 0, count: Self.historyLength)
        var byCategory: [String: Decimal] = [:]
        var daily = [Decimal](repeating: 0, count: 31)
        var samePeriod: Decimal = 0
        var open: [Expense] = []
        // The current month always counts.
        let openMonths = max(0, thisMonth - Self.settlementStartMonth)

        func count(_ expense: Expense, monthsAgo: Int, day: Int) {
            months[monthsAgo] += expense.amount
            if monthsAgo == 0 {
                byCategory[expense.category, default: 0] += expense.amount
                daily[day - 1] += expense.amount
            } else if monthsAgo == 1, day <= today {
                samePeriod += expense.amount
            }
        }

        forEachHouseholdSpending(months: max(openMonths + 1, months.count), now: now) {
            expense, monthsAgo, day in
            if monthsAgo <= openMonths { open.append(expense) }
            if months.indices.contains(monthsAgo) {
                count(expense, monthsAgo: monthsAgo, day: day)
            }
        }

        for index in categories.indices {
            let spent = byCategory.removeValue(forKey: categories[index].name) ?? 0
            if categories[index].spent != spent { categories[index].spent = spent }
        }
        uncategorizedSpent = byCategory.values.reduce(0, +)
        dailySpending = daily.map { NSDecimalNumber(decimal: $0).doubleValue }
        lastMonthSpent = months[1]
        lastMonthSamePeriodSpent = samePeriod
        settlementExpenses = open
        monthlyHistory = months.indices.reversed().map { monthsAgo in
            let date = calendar.date(byAdding: .month, value: -monthsAgo, to: now) ?? now
            return (
                date.formatted(.dateTime.month(.abbreviated)),
                NSDecimalNumber(decimal: months[monthsAgo]).doubleValue
            )
        }

        recalculateTimeline(now: now)
    }

    /// The household's spending of the last months, instalments included: what every total counts.
    private func forEachHouseholdSpending(
        months count: Int, now: Date,
        _ body: (_ expense: Expense, _ monthsAgo: Int, _ day: Int) -> Void
    ) {
        let calendar = Calendar.current
        let months = 0..<count
        let thisMonth = Installment.monthIndex(now)
        for expense in expenses where !expense.isPersonal {
            let parts = calendar.dateComponents([.year, .month, .day], from: expense.date)
            let index = (parts.year ?? 0) * 12 + (parts.month ?? 1) - 1
            let monthsAgo = thisMonth - index
            guard months.contains(monthsAgo) else { continue }
            body(expense, monthsAgo, parts.day ?? 1)
        }
        // The first share is a record of its own; each later month adds one share (FR-074). It
        // belongs to the whole month, so it counts from the 1st
        // and is shared by whoever joined in that month,
        // or before the purchase was recorded.
        let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
        for plan in installments where plan.visibility != .personal {
            for monthsAgo in months {
                let share = plan.monthsSinceStart(asOf: now) - monthsAgo
                guard (1..<max(1, plan.totalCount)).contains(share) else { continue }
                let first = calendar.date(byAdding: .month, value: -monthsAgo, to: start) ?? start
                let last = calendar.dateInterval(of: .month, for: first)?.end ?? first
                body(
                    Expense(
                        title: plan.title, category: plan.category, amount: plan.monthly,
                        date: first, paidBy: plan.paidBy ?? .former, visibility: plan.visibility,
                        createdAt: max(
                            last.addingTimeInterval(-1), plan.createdAt ?? .distantPast)),
                    monthsAgo, 1)
            }
        }
    }

    struct MonthTotal: Identifiable, Equatable {
        /// The first day of the month.
        let id: Date
        let amount: Decimal
    }

    /// What the household spent in one category in each of the last months, oldest first.
    func spending(in category: String, now: Date = .now) -> [MonthTotal] {
        var months = [Decimal](repeating: 0, count: Self.historyLength)
        forEachHouseholdSpending(months: months.count, now: now) { expense, monthsAgo, _ in
            if expense.category == category { months[monthsAgo] += expense.amount }
        }
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
        return months.indices.reversed().map { monthsAgo in
            MonthTotal(
                id: calendar.date(byAdding: .month, value: -monthsAgo, to: start) ?? start,
                amount: months[monthsAgo])
        }
    }

    /// Where the money of a month went, the largest first. A month gone by lists only what was
    /// spent on; spending of a deleted category counts as "Diğer".
    func spendingByCategory(monthsAgo: Int, now: Date = .now) -> [BudgetCategory] {
        guard monthsAgo > 0 else { return categories.sorted { $0.spent > $1.spent } }
        var spent: [String: Decimal] = [:]
        forEachHouseholdSpending(months: monthsAgo + 1, now: now) { expense, ago, _ in
            if ago == monthsAgo { spent[expense.category, default: 0] += expense.amount }
        }
        var result = categories.map {
            var category = $0
            category.spent = spent.removeValue(forKey: $0.name) ?? 0
            return category
        }
        let rest = spent.values.reduce(0, +)
        if let other = result.firstIndex(where: { $0.name == "Diğer" }) {
            result[other].spent += rest
        } else {
            result.append(
                BudgetCategory(
                    name: "Diğer", symbol: "ellipsis.circle", color: .gray, spent: rest, limit: 0))
        }
        return result.filter { $0.spent != 0 }.sorted { $0.spent > $1.spent }
    }

    /// Bills and card statements of the next month, overdue ones first.
    private func recalculatePayments(now: Date) {
        let horizon = now.addingTimeInterval(60 * 60 * 24 * 31)
        let bills = subscriptions.map {
            UpcomingPayment(
                id: $0.id, title: $0.name, amount: $0.amount, due: $0.due(on: now),
                symbol: $0.symbol,
                following: $0.isOverdue(on: now) ? $0.nextRenewal(on: now) : nil
            )
        }
        let cards = statements.map {
            UpcomingPayment(
                id: $0.id, title: String(localized: "\($0.bank) ekstresi"), amount: $0.amount,
                due: $0.due,
                symbol: "creditcard")
        }
        payments = (bills + cards).filter { $0.due <= horizon }.sorted { $0.due < $1.due }
    }

    private func recalculateTimeline(now: Date) {
        reminders = expiringWarranties.compactMap { item in
            item.warrantyEnds.map {
                Reminder(
                    id: item.id, title: item.name, detail: String(localized: "Garanti bitiyor"),
                    due: $0,
                    symbol: "checkmark.shield")
            }
        }

        let spending = expenses.filter { !$0.isPersonal }.prefix(20).map { expense in
            Activity(
                id: expense.id,
                member: members.first { $0.id == expense.ownerID } ?? expense.paidBy,
                text: String(localized: "\(expense.title.localizedIfBuiltIn) harcamasını kaydetti"),
                date: expense.createdAt)
        }
        let list = shopping.map {
            Activity(
                id: $0.id, member: $0.addedBy, text: String(localized: "listeye \($0.name) ekledi"),
                date: $0.createdAt)
        }
        activity = Array((spending + list).sorted { $0.date > $1.date }.prefix(5))
    }
}

extension Subscription {
    /// A yearly bill's own amount: twelve times its monthly share would be off by a rounding.
    var yearlyAmount: Decimal { month == nil ? amount * 12 : amount }
}
