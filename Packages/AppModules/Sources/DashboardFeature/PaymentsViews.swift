#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Card statements that are due, soonest first.
    struct StatementsView: View {
        @Environment(HouseholdStore.self) private var store

        var body: some View {
            List {
                Group {
                    Section {
                        ForEach(store.statements.sorted { $0.due < $1.due }) { statement in
                            HStack(spacing: 12) {
                                IconBadge(symbol: "creditcard", tint: .accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(statement.bank)
                                    Text(
                                        "Son ödeme \(statement.due.formatted(.dateTime.day().month(.wide)))"
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(Color.monduoSecondaryText)
                                }
                                Spacer(minLength: 8)
                                Text(statement.amount.lira)
                                    .monospacedDigit()
                                    .moneyPrivacy(store.hidesAmounts)
                            }
                            .swipeActions {
                                Button("Ödendi", systemImage: "checkmark") {
                                    withAnimation { store.markPaid(statement) }
                                }
                                .tint(Color.accentColor)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } footer: {
                        Text(
                            "Ödediğiniz ekstreyi sola kaydırıp işaretleyin. Ekstre ödemesi yeni gider sayılmaz."
                        )
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Kart ekstreleri")
        }
    }

    struct InstallmentsView: View {
        @Environment(HouseholdStore.self) private var store

        var body: some View {
            List {
                Group {
                    Section {
                        LabeledContent("Bu ay ödenecek", value: store.installmentsThisMonth.lira)
                            .monospacedDigit()
                            .moneyPrivacy(store.hidesAmounts)
                    } footer: {
                        Text(
                            "Bütçeye her ay yalnızca o ayın taksiti yazılır; toplam tutar tek seferde düşmez."
                        )
                    }
                    Section("Aktif taksitler") {
                        ForEach(store.installments) { installment in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(installment.title)
                                        Text("\(installment.card) · \(installment.category)")
                                            .font(.subheadline)
                                            .foregroundStyle(Color.monduoSecondaryText)
                                    }
                                    Spacer(minLength: 8)
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("\(installment.monthly.lira) / ay")
                                            .monospacedDigit()
                                        Text(
                                            "\(installment.paidCount)/\(installment.totalCount) taksit"
                                        )
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(Color.monduoSecondaryText)
                                    }
                                    .moneyPrivacy(store.hidesAmounts)
                                }
                                ProgressView(
                                    value: Double(installment.paidCount),
                                    total: Double(installment.totalCount))
                                Text("Kalan \(installment.remaining.lira)")
                                    .font(.footnote)
                                    .monospacedDigit()
                                    .foregroundStyle(Color.monduoSecondaryText)
                                    .moneyPrivacy(store.hidesAmounts)
                            }
                            .padding(.vertical, 4)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Taksitler")
        }
    }
#endif
