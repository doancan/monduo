#if os(iOS)
    import DesignSystem
    import SwiftUI

    /// Where this month's spending is heading, in one sentence that opens its arithmetic.
    struct MonthEndForecastRow: View {
        @Environment(HouseholdStore.self) private var store
        @State private var isBreakdownPresented = false
        let forecast: MonthEndForecast

        var body: some View {
            Button {
                isBreakdownPresented = true
            } label: {
                HStack(spacing: 12) {
                    Text(forecast.text(hidesAmount: store.hidesAmounts))
                        .font(.subheadline)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "info.circle")
                        .foregroundStyle(Color.monduoAccentText)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Nasıl hesaplandığını gösterir")
            .sheet(isPresented: $isBreakdownPresented) {
                MonthEndForecastBreakdown(forecast: forecast)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    /// The arithmetic behind the estimate, line by line.
    private struct MonthEndForecastBreakdown: View {
        @Environment(\.dismiss) private var dismiss
        let forecast: MonthEndForecast

        var body: some View {
            NavigationStack {
                List {
                    Group {
                        Section {
                            AmountRow(
                                String(localized: "Bu ay harcanan"), value: forecast.spent.lira)
                            if !forecast.bills.isEmpty {
                                AmountRow(
                                    String(
                                        localized:
                                            "Ödenecek \(forecast.bills.count) fatura ve abonelik"),
                                    value: forecast.bills.reduce(0, +).lira)
                            }
                            if forecast.daysAhead > 0 {
                                AmountRow(
                                    String(
                                        localized:
                                            "Sonraki \(forecast.daysAhead) günün harcaması"),
                                    value: forecast.everyday.formatted(.wholeLira))
                            }
                        } footer: {
                            Text(
                                "Sonraki günler bu ayın günlük ortalamasıyla hesaplanır. En büyük iki harcama, kategorisinde benzeri yoksa ortalamaya üçüncü en büyük kadar katılır. Fatura, taksit ve iadeler bir kez sayılır, kart ekstreleri eklenmez."
                            )
                        }
                        Section {
                            AmountRow(
                                String(localized: "Ay sonu tahmini"),
                                value: forecast.total.formatted(.wholeLira)
                            )
                            .fontWeight(.semibold)
                            if forecast.budget > 0 {
                                AmountRow(
                                    String(localized: "Aylık bütçe"), value: forecast.budget.lira)
                            }
                        } footer: {
                            Text("Bu bir tahmindir; ay sonunda tutar farklı olabilir.")
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle("Nasıl hesaplandı?")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }
                    }
                }
            }
        }
    }
#endif
