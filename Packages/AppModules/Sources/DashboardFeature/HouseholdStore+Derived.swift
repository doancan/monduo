import Core
import Foundation

extension HouseholdStore {
    /// Months shown in the statistics, this one included.
    private static let historyLength = 6

    /// Recomputes everything that follows from the records. One pass over the spending, run when the
    /// records change, so that scrolling and drawing never pay for it.
    func recalculate(now: Date = .now) {
        guard !isLoading else { return }
        recalculateBalances()
        recalculatePayments(now: now)
        // The sample's totals are made up and richer than its few records.
        guard !isSample else { return }
        let calendar = Calendar.current
        let today = calendar.component(.day, from: now)

        var months = [Decimal](repeating: 0, count: Self.historyLength)
        var byCategory: [String: Decimal] = [:]
        var daily = [Decimal](repeating: 0, count: 31)
        var samePeriod: Decimal = 0
        var shared: [Expense] = []

        func count(_ expense: Expense, monthsAgo: Int, day: Int) {
            months[monthsAgo] += expense.amount
            if monthsAgo == 0 {
                byCategory[expense.category, default: 0] += expense.amount
                daily[day - 1] += expense.amount
                shared.append(expense)
            } else if monthsAgo == 1, day <= today {
                samePeriod += expense.amount
            }
        }

        forEachHouseholdSpending(now: now) { expense, monthsAgo, day in
            count(expense, monthsAgo: monthsAgo, day: day)
        }

        for index in categories.indices {
            let spent = byCategory.removeValue(forKey: categories[index].name) ?? 0
            if categories[index].spent != spent { categories[index].spent = spent }
        }
        uncategorizedSpent = byCategory.values.reduce(0, +)
        dailySpending = daily.map { NSDecimalNumber(decimal: $0).doubleValue }
        lastMonthSpent = months[1]
        lastMonthSamePeriodSpent = samePeriod
        sharedThisMonth = shared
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
        now: Date, _ body: (_ expense: Expense, _ monthsAgo: Int, _ day: Int) -> Void
    ) {
        let calendar = Calendar.current
        let months = 0..<Self.historyLength
        let thisMonth = Installment.monthIndex(now)
        for expense in expenses where !expense.isPersonal {
            let parts = calendar.dateComponents([.year, .month, .day], from: expense.date)
            let index = (parts.year ?? 0) * 12 + (parts.month ?? 1) - 1
            let monthsAgo = thisMonth - index
            guard months.contains(monthsAgo) else { continue }
            body(expense, monthsAgo, parts.day ?? 1)
        }
        // The first share is a record of its own; each later month adds one share (FR-074). It
        // belongs to the whole month, so it counts from the 1st.
        for plan in installments where plan.visibility != .personal {
            for monthsAgo in months {
                let share = plan.monthsSinceStart(asOf: now) - monthsAgo
                guard (1..<max(1, plan.totalCount)).contains(share) else { continue }
                body(
                    Expense(
                        title: plan.title, category: plan.category, amount: plan.monthly, date: now,
                        paidBy: plan.paidBy ?? .former, visibility: plan.visibility),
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
        forEachHouseholdSpending(now: now) { expense, monthsAgo, _ in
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
