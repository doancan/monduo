#if os(iOS)
    import Charts
    import Core
    import DesignSystem
    import SwiftUI

    /// How this month compares, the last six months, and where the money went.
    struct StatisticsView: View {
        @Environment(HouseholdStore.self) private var store
        /// How long ago the month is whose categories are listed.
        @State private var monthsAgo = 0

        private func title(monthsAgo: Int) -> String {
            let month = Calendar.current.date(byAdding: .month, value: -monthsAgo, to: .now) ?? .now
            return month.formatted(.dateTime.month(.wide).year())
        }

        var body: some View {
            List {
                Group {
                    if let change = store.changeFromSamePeriod {
                        Section {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Geçen ayın aynı dönemine göre")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.monduoSecondaryText)
                                Text(
                                    change,
                                    format: .percent.precision(.fractionLength(0)).sign(
                                        strategy: .always())
                                )
                                .font(.largeTitle.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(
                                    change <= 0 ? Color.monduoIncome : Color.monduoWarning)
                                Text(
                                    "Geçen ayın aynı günlerinde \(store.lastMonthSamePeriodSpent.lira), bu ay \(store.spentThisMonth.lira). Geçen ayın tamamı \(store.lastMonthSpent.lira)."
                                )
                                .font(.footnote)
                                .foregroundStyle(Color.monduoSecondaryText)
                                .moneyPrivacy(store.hidesAmounts)
                            }
                            .padding(.vertical, 4)
                            .accessibilityElement(children: .combine)
                        }
                    }

                    Section("Son 6 ay") {
                        Chart(store.monthlyHistory, id: \.month) { entry in
                            BarMark(
                                x: .value("Ay", entry.month), y: .value("Harcama", entry.amount)
                            )
                            .foregroundStyle(
                                entry.month == store.monthlyHistory.dropLast(monthsAgo).last?.month
                                    ? Color.monduoAccentText : Color.monduoAccentText.opacity(0.35)
                            )
                            .cornerRadius(4)
                            .accessibilityLabel(entry.month)
                            .accessibilityValue(
                                store.hidesAmounts
                                    ? String(localized: "Tutar gizli")
                                    : Decimal(entry.amount).formatted(.wholeLira)
                            )
                            .annotation(position: .top) {
                                Text(entry.amount.thousandsLabel)
                                    .font(.caption2)
                                    .foregroundStyle(Color.monduoSecondaryText)
                            }
                        }
                        .redrawnOnThemeChange()
                        .chartYAxis(.hidden)
                        .frame(height: 170)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .padding(.vertical, 6)
                        .moneyPrivacy(store.hidesAmounts)
                        .accessibilityLabel("Son altı ayın aylık harcaması")
                    }

                    Section("Nereye gitti") {
                        Picker("Ay", selection: $monthsAgo) {
                            ForEach(store.monthlyHistory.indices, id: \.self) {
                                Text(title(monthsAgo: $0)).tag($0)
                            }
                        }
                        let spending = store.spendingByCategory(monthsAgo: monthsAgo)
                        let total = spending.reduce(Decimal(0)) { $0 + $1.spent }
                        if total == 0 {
                            Text("Bu ay için harcama kaydı yok.")
                                .foregroundStyle(Color.monduoSecondaryText)
                        }
                        ForEach(spending) { category in
                            let row = CategoryShareRow(category: category, total: total)
                            if store.categories.contains(where: { $0.id == category.id }) {
                                NavigationLink {
                                    CategoryDetailView(categoryID: category.id)
                                } label: {
                                    row
                                }
                            } else {
                                row
                            }
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("İstatistikler")
        }
    }

    /// What one category took of a month.
    private struct CategoryShareRow: View {
        @Environment(HouseholdStore.self) private var store
        let category: BudgetCategory
        let total: Decimal

        private var share: Double {
            NSDecimalNumber(decimal: category.spent / max(1, total)).doubleValue
        }

        var body: some View {
            RowStack(spacing: 8) {
                Label(category.name.localizedIfBuiltIn, systemImage: category.symbol)
                Spacer()
                Text(share, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .foregroundStyle(Color.monduoSecondaryText)
                Text(category.spent.lira)
                    .monospacedDigit()
                    .frame(minWidth: 80, alignment: .trailing)
                    .moneyPrivacy(store.hidesAmounts)
            }
            .accessibilityElement(children: .combine)
        }
    }
#endif
