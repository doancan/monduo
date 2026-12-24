#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    extension BudgetCategory {
        /// The colour to draw the category with; `color` is the one that was chosen and is saved.
        var tint: Color { color.legibleInDarkMode }
    }

    struct CategoryRow: View {
        @Environment(HouseholdStore.self) private var store
        @ScaledMetric(relativeTo: .body) private var iconWidth = 28
        let category: BudgetCategory

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                RowStack(spacing: 8) {
                    Label {
                        Text(category.name.localizedIfBuiltIn)
                    } icon: {
                        Image(systemName: category.symbol)
                            .foregroundStyle(category.tint)
                            // Symbols differ in width; the names start at one line.
                            .frame(width: iconWidth)
                    }
                    // The list's own label style hides its real width from the row.
                    .labelStyle(.titleAndIcon)
                    Spacer()
                    Text(
                        category.limit > 0
                            ? "\(category.spent.lira) / \(category.limit.lira)"
                            : category.spent.lira
                    )
                    .font(.subheadline)
                    .monospacedDigit()
                    .wholeAmount()
                    .foregroundStyle(
                        category.ratio > 1 ? Color.monduoWarning : Color.monduoSecondaryText
                    )
                    .moneyPrivacy(store.hidesAmounts)
                }
                // Without a limit there is nothing to measure against.
                if category.limit > 0 {
                    BudgetMeter(ratio: category.ratio, tint: category.tint)
                }
                if category.ratio > 1 {
                    Label(
                        "Limit \((category.spent - category.limit).lira) aşıldı",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(Color.monduoWarning)
                    .moneyPrivacy(store.hidesAmounts)
                } else if category.isNearLimit {
                    Label("Limitin %80'i geçildi", systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(Color.monduoWarning)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }

    /// One progress language for categories, instalments and goals: the fill, plus a tick for
    /// where spending should be today if it were spread evenly over the period.
    struct BudgetMeter: View {
        @Environment(HouseholdStore.self) private var store
        let ratio: Double
        var tint: Color = .monduoAccentText
        var showsPace = true

        private var pace: Double {
            // Limits and spending are per calendar month, whenever the next income arrives.
            let days = Calendar.current.range(of: .day, in: .month, for: .now)?.count ?? 30
            return Double(Calendar.current.component(.day, from: .now)) / Double(days)
        }

        var body: some View {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.15))
                    Capsule()
                        .fill(ratio > 1 ? Color.monduoWarning : tint)
                        .frame(width: proxy.size.width * min(1, max(0, ratio)))
                    if showsPace {
                        Rectangle()
                            .fill(Color.primary.opacity(0.5))
                            .frame(width: 2, height: 10)
                            .offset(x: proxy.size.width * pace - 1)
                    }
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
        }
    }

    struct ExpenseRow: View {
        @Environment(HouseholdStore.self) private var store
        let expense: Expense
        /// For lists that are not grouped by day.
        var showsDate = false

        var body: some View {
            RowStack {
                MemberAvatar(member: expense.paidBy)
                VStack(alignment: .leading, spacing: 2) {
                    Text(expense.title.localizedIfBuiltIn)
                    HStack(spacing: 4) {
                        if expense.visibility != .household {
                            Image(systemName: expense.visibility.symbol)
                                .accessibilityLabel(expense.visibility.localizedTitle)
                        }
                        Text(
                            "\(expense.category.localizedIfBuiltIn) · \(expense.paidBy.name) ödedi")
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.monduoSecondaryText)
                    if showsDate {
                        Text(expense.date.formatted(.dateTime.day().month(.wide).year()))
                            .font(.footnote)
                            .foregroundStyle(Color.monduoSecondaryText)
                    }
                }
                Spacer()
                Text(expense.amount.spentLira)
                    .monospacedDigit()
                    .wholeAmount()
                    .moneyPrivacy(store.hidesAmounts)
            }
            .accessibilityElement(children: .combine)
        }
    }

    struct FinanceRow: View {
        @Environment(HouseholdStore.self) private var store
        let symbol: String
        let title: String
        let detail: String
        let amount: Decimal
        var isWarning = false

        var body: some View {
            RowStack {
                IconBadge(symbol: symbol, tint: .monduoAccentText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(
                            isWarning ? Color.monduoWarning : Color.monduoSecondaryText)
                }
                Spacer(minLength: 8)
                Text(amount.lira)
                    .monospacedDigit()
                    .wholeAmount()
                    .moneyPrivacy(store.hidesAmounts)
            }
            .accessibilityElement(children: .combine)
        }
    }

    struct GoalRow: View {
        @Environment(HouseholdStore.self) private var store
        let goal: SavingsGoal

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                RowStack {
                    IconBadge(symbol: goal.symbol, tint: Color.monduoIncome)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.name)
                        Group {
                            if goal.isPastDeadline, goal.saved < goal.target {
                                Text("Hedef tarihi geçti")
                                    .foregroundStyle(Color.monduoWarning)
                            } else {
                                Text(
                                    "Hedef \(goal.deadline.formatted(.dateTime.month(.wide).year())) · ayda \(goal.monthlyNeeded.formatted(.wholeLira))"
                                )
                                .foregroundStyle(Color.monduoSecondaryText)
                                .moneyPrivacy(store.hidesAmounts)
                            }
                        }
                        .font(.subheadline)
                    }
                    Spacer(minLength: 8)
                    Text(goal.ratio, format: .percent.precision(.fractionLength(0)))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                ProgressView(value: goal.ratio)
                    .tint(Color.monduoIncome)
                Text("\(goal.saved.lira) / \(goal.target.lira)")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Color.monduoSecondaryText)
                    .moneyPrivacy(store.hidesAmounts)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }
#endif
