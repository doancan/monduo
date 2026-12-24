#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// What is left per day while no account balance has been entered.
    struct RemainingBudgetHero: View {
        @Environment(HouseholdStore.self) private var store

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Text("Ay sonuna \(store.daysLeftInMonth) gün")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.monduoSecondaryText)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) { figures }
                    VStack(alignment: .leading, spacing: 0) { figures }
                }
                Text("Aşağıdan hesap eklerseniz yaklaşan ödemeler de düşülür.")
                    .font(.footnote)
                    .foregroundStyle(Color.monduoSecondaryText)
            }
            .padding(.vertical, 4)
        }

        @ViewBuilder
        private var figures: some View {
            Text(
                store.dailyAllowance.formatted(
                    .wholeLira)
            )
            .font(.largeTitle.weight(.bold))
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .fixedSize()
            .moneyPrivacy(store.hidesAmounts)
            Text("günde harcanabilir")
                .font(.headline)
                .foregroundStyle(Color.monduoSecondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Güvenle harcanabilir": cash minus everything due before the next income, per day.
    /// Every deduction is one tap away, so the number is never a black box (FR-016).
    struct SafeToSpendHero: View {
        @Environment(HouseholdStore.self) private var store
        @State private var isBreakdownPresented = false

        var body: some View {
            let safe = store.safeToSpend
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(incomeLine(safe))
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.monduoSecondaryText)
                    Spacer()
                    Button {
                        isBreakdownPresented = true
                    } label: {
                        Label("Nasıl hesaplandı?", systemImage: "info.circle")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .monduoAction()
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        amount(safe); perDay
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        amount(safe); perDay
                    }
                }
                Text(
                    "Ödemeler ve birikim düşüldü: \(safe.deductions.reduce(Decimal(0)) { $0 + $1.amount }.lira)"
                )
                .font(.footnote)
                .foregroundStyle(Color.monduoSecondaryText)
                .moneyPrivacy(store.hidesAmounts)
            }
            .padding(.vertical, 4)
            .sheet(isPresented: $isBreakdownPresented) {
                SafeToSpendBreakdown()
                    .presentationDetents([.medium, .large])
            }
        }

        private func incomeLine(_ safe: SafeToSpend) -> String {
            guard let income = safe.nextIncome else {
                return String(localized: "Ay sonuna \(safe.days) gün")
            }
            return String(localized: "Sonraki maaş · \(income.member.name) · \(safe.days) gün")
        }

        private func amount(_ safe: SafeToSpend) -> some View {
            Text(safe.perDay.formatted(.wholeLira))
                .font(.largeTitle.weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .fixedSize()
                .moneyPrivacy(store.hidesAmounts)
        }

        private var perDay: some View {
            Text("günde güvenle harcanabilir")
                .font(.headline)
                .foregroundStyle(Color.monduoSecondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The arithmetic behind the safe-to-spend number, line by line.
    struct SafeToSpendBreakdown: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            let safe = store.safeToSpend
            NavigationStack {
                List {
                    Group {
                        Section {
                            AmountRow(String(localized: "Hesaplardaki para"), value: safe.cash.lira)
                            ForEach(safe.deductions) { line in
                                AmountRow(line.title, value: "−\(line.amount.lira)")
                            }
                            AmountRow(String(localized: "Tampon"), value: "−\(safe.buffer.lira)")
                        } footer: {
                            Text(
                                "Kart harcamaları harcandığı anda sayıldığı için ekstre burada yalnızca nakit çıkışı olarak düşülür; bütçeye ikinci kez yazılmaz."
                            )
                        }
                        .monospacedDigit()
                        Section {
                            AmountRow(
                                String(localized: "Kullanılabilir"), value: safe.available.lira
                            )
                            .fontWeight(.semibold)
                            if safe.nextIncome != nil {
                                LabeledContent(
                                    "Sonraki gelir",
                                    value: safe.nextIncomeDate.formatted(
                                        .dateTime.day().month(.wide).weekday(.wide)))
                            }
                            LabeledContent("Kalan gün", value: "\(safe.days)")
                            AmountRow(
                                String(localized: "Günde"),
                                value: safe.perDay.formatted(
                                    .wholeLira)
                            )
                            .fontWeight(.semibold)
                        } footer: {
                            Text(
                                "Maaş günü hafta sonuna denk gelirse bankanın ödediği önceki iş günü esas alınır. Tamponu ve maaş günlerini Planla'dan değiştirebilirsiniz."
                            )
                        }
                        .monospacedDigit()
                        if let forecast = store.cashForecast {
                            CashForecastSection(forecast: forecast)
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
