#if os(iOS)
    import Charts
    import DesignSystem
    import SwiftUI

    /// Whether and when the money gets tight before the next income.
    struct CashForecastSection: View {
        @Environment(HouseholdStore.self) private var store
        let forecast: CashForecast

        var body: some View {
            Section {
                if forecast.hasPayments {
                    CashForecastChart(forecast: forecast, hidesAmounts: store.hidesAmounts)
                } else {
                    Text("Bu dönemde kayıtlı ödeme yok.")
                        .foregroundStyle(Color.monduoSecondaryText)
                }
                RowStack {
                    Image(systemName: isShort ? "exclamationmark.circle" : "checkmark.circle")
                        .foregroundStyle(isShort ? Color.monduoWarning : Color.monduoIncome)
                        .imageScale(.large)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(forecast.lowestText(hidesAmount: store.hidesAmounts))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                        Text(forecast.levelText)
                            .foregroundStyle(Color.monduoSecondaryText)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            } header: {
                Text(forecast.endsOnPayday ? "Maaşa kadar nakit" : "Ay sonuna kadar nakit")
            } footer: {
                Text(
                    "Yalnızca kayıtlı ödemeler düşülür; günlük harcamalar ve birikim dahil değildir."
                )
            }
        }

        private var isShort: Bool { forecast.level != .aboveBuffer }
    }

    /// One step down for every day with a payment, from today to the day the income arrives.
    private struct CashForecastChart: View {
        let forecast: CashForecast
        let hidesAmounts: Bool
        @Environment(\.dynamicTypeSize) private var typeSize
        @State private var selection: Date?

        var body: some View {
            Chart {
                if forecast.buffer > 0 {
                    RuleMark(y: .value("Tampon", forecast.buffer))
                        .foregroundStyle(Color.monduoSecondaryText)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                        .accessibilityHidden(true)
                        .annotation(
                            position: .top, alignment: .leading, spacing: 2,
                            overflowResolution: .init(x: .fit, y: .disabled)
                        ) {
                            Text("Tampon")
                                .font(.caption2)
                                .foregroundStyle(Color.monduoSecondaryText)
                        }
                }
                ForEach(Array(line.enumerated()), id: \.offset) { _, point in
                    LineMark(
                        x: .value("Gün", point.date), y: .value("Tutar", point.balance)
                    )
                    .interpolationMethod(.stepEnd)
                    .foregroundStyle(Color.monduoAccentText)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .accessibilityHidden(true)
                }
                ForEach(forecast.days, id: \.date) { day in
                    PointMark(
                        x: .value("Gün", day.date), y: .value("Tutar", day.balance)
                    )
                    .foregroundStyle(Color.monduoAccentText)
                    .symbolSize(day == forecast.lowest ? 80 : 24)
                    .accessibilityLabel(day.date.formatted(.dateTime.day().month(.wide)))
                    .accessibilityValue(
                        hidesAmounts ? String(localized: "Tutar gizli") : day.balance.balanceLira)
                }
                if let selectedDay, !hidesAmounts {
                    RuleMark(x: .value("Gün", selectedDay))
                        .foregroundStyle(Color.secondary.opacity(0.4))
                        .accessibilityHidden(true)
                        .annotation(
                            position: .top, overflowResolution: .init(x: .fit, y: .fit)
                        ) {
                            ChartCallout(
                                date: selectedDay,
                                amount: forecast.balance(on: selectedDay).balanceLira)
                        }
                }
            }
            .chartXSelection(value: $selection)
            .chartXScale(domain: forecast.today...forecast.end)
            .chartXAxis {
                AxisMarks(values: [forecast.today, forecast.end]) { value in
                    AxisValueLabel(
                        format: .dateTime.day().month(.abbreviated),
                        anchor: value.index == 0 ? .topLeading : .topTrailing)
                }
            }
            .chartYScale(domain: amounts)
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine()
                    if !hidesAmounts, let amount = value.as(Double.self) {
                        AxisValueLabel { Text(amount.thousandsLabel) }
                    }
                }
            }
            .redrawnOnThemeChange()
            .frame(height: typeSize.isAccessibilitySize ? 200 : 150)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.vertical, 6)
            .moneyPrivacy(hidesAmounts)
        }

        /// From the money there is now, before the payments of today, to the next income.
        private var line: [CashForecast.Day] {
            [.init(date: forecast.today, balance: forecast.cash)] + forecast.days
                + [.init(date: forecast.end, balance: forecast.balance(on: forecast.end))]
        }

        /// Always with zero, and a little room above the highest line.
        private var amounts: ClosedRange<Decimal> {
            let highest = max(forecast.cash, forecast.buffer, 1)
            return min(0, forecast.lowest.balance)...(highest * 1.1)
        }

        private var selectedDay: Date? {
            selection.map {
                min(max(Calendar.current.startOfDay(for: $0), forecast.today), forecast.end)
            }
        }
    }
#endif
