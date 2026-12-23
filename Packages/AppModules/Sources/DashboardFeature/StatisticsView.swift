#if os(iOS)
    import Charts
    import Core
    import DesignSystem
    import SwiftUI

    /// How this month compares, the last six months, and where the money went.
    struct StatisticsView: View {
        @Environment(HouseholdStore.self) private var store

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
                                entry.month == store.monthlyHistory.last?.month
                                    ? Color.monduoAccentText : Color.monduoAccentText.opacity(0.35)
                            )
                            .cornerRadius(4)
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

                    Section("Bu ay nereye gitti") {
                        let total = store.categories.reduce(Decimal(0)) { $0 + $1.spent }
                        ForEach(store.categories.sorted { $0.spent > $1.spent }) { category in
                            let share = NSDecimalNumber(decimal: category.spent / max(1, total))
                                .doubleValue
                            NavigationLink {
                                CategoryDetailView(categoryID: category.id)
                            } label: {
                                RowStack(spacing: 8) {
                                    Label(
                                        category.name.localizedIfBuiltIn,
                                        systemImage: category.symbol)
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
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("İstatistikler")
        }
    }
#endif
