#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Who paid what for shared spending, and the transfers that even it out.
    struct SettlementView: View {
        @Environment(HouseholdStore.self) private var store
        @State private var paying: HouseholdStore.Transfer?

        var body: some View {
            List {
                Group {
                    if store.settlements.isEmpty {
                        ContentUnavailableView(
                            "Hesaplar denk", systemImage: "checkmark.seal",
                            description: Text("Kimse kimseye borçlu değil."))
                    } else {
                        Section {
                            ForEach(store.settlements) { transfer in
                                VStack(alignment: .leading, spacing: 6) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("\(transfer.from.name) → \(transfer.to.name)")
                                            .font(.headline)
                                        Text(transfer.amount.lira)
                                            .font(.largeTitle.weight(.bold))
                                            .monospacedDigit()
                                            .moneyPrivacy(store.hidesAmounts)
                                    }
                                    .accessibilityElement(children: .combine)
                                    Button {
                                        paying = transfer
                                    } label: {
                                        // Without the symbol where both no longer fit on a line.
                                        ViewThatFits(in: .horizontal) {
                                            Label("Hesaplaştık", systemImage: "checkmark.circle")
                                                .labelStyle(.titleAndIcon)
                                            Text("Hesaplaştık")
                                                .multilineTextAlignment(.center)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .prominentButtonLabel()
                                    }
                                    .buttonStyle(.glassProminent)
                                }
                                .padding(.vertical, 6)
                            }
                        } footer: {
                            Text(
                                "Ödemeyi kaydedince borçtan düşülür; harcama sayılmaz. Ödenmeyen kısım sonraki aya devreder."
                            )
                        }
                    }

                    if !store.settlementPayments.isEmpty {
                        Section("Kaydedilen ödemeler") {
                            ForEach(store.settlementPayments) { payment in
                                RowStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(payment.from.name) → \(payment.to.name)")
                                        Text(
                                            payment.date.formatted(
                                                date: .abbreviated, time: .omitted)
                                        )
                                        .font(.subheadline)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                    }
                                    Spacer(minLength: 8)
                                    Text(payment.amount.lira)
                                        .monospacedDigit()
                                        .moneyPrivacy(store.hidesAmounts)
                                }
                                .accessibilityElement(children: .combine)
                                .swipeActions {
                                    Button("Sil", systemImage: "trash", role: .destructive) {
                                        withAnimation { store.deleteWithUndo(payment) }
                                    }
                                    // The app's tint would hide what it does.
                                    .tint(.red)
                                }
                            }
                        }
                    }

                    Section {
                        ForEach(store.balances) { balanceRow($0) }
                    } header: {
                        Text("Ortak harcamalar")
                    } footer: {
                        Text(
                            "Bölüşüm: \(store.splitRule.localizedTitle). Aralık 2026'dan beri; sonradan katılan, katılmadan önceki harcamalara ortak olmaz. Kişisel kayıtlar ve ortak hesaptan ödenenler hesaba girmez. Bölüşümü Planla'dan değiştirebilirsiniz."
                        )
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Hesaplaşma")
            .sheet(item: $paying) { SettlementSheet(transfer: $0) }
        }

        private func balanceRow(_ balance: HouseholdStore.Balance) -> some View {
            RowStack {
                MemberAvatar(member: balance.member)
                VStack(alignment: .leading, spacing: 2) {
                    Text(balance.member.name)
                    Group {
                        Text(
                            "Payı %\(Int((store.share(of: balance.member) * 100).rounded())) · \(balance.owes.lira)"
                        )
                        if balance.settled > 0 {
                            Text("\(balance.settled.lira) geri ödedi")
                        } else if balance.settled < 0 {
                            Text("\((-balance.settled).lira) geri aldı")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.monduoSecondaryText)
                    .moneyPrivacy(store.hidesAmounts)
                }
                Spacer(minLength: 8)
                RowColumn {
                    Group {
                        Text("\(balance.paid.lira) ödedi")
                            .monospacedDigit()
                            .wholeAmount()
                        Text(
                            balance.net >= 0
                                ? balance.net == 0
                                    ? balance.net.lira : "+\(balance.net.lira)"
                                : "−\((-balance.net).lira)"
                        )
                        .font(.subheadline)
                        .monospacedDigit()
                        .wholeAmount()
                        .foregroundStyle(
                            balance.net >= 0 ? Color.monduoIncome : Color.monduoWarning)
                    }
                    .moneyPrivacy(store.hidesAmounts)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Records what was paid back: all of it, or a part.
    private struct SettlementSheet: View {
        @Environment(HouseholdStore.self) private var store
        let transfer: HouseholdStore.Transfer
        @State private var amount: Decimal?

        init(transfer: HouseholdStore.Transfer) {
            self.transfer = transfer
            _amount = State(initialValue: Decimal(kurus: transfer.amount.kurus))
        }

        private var isPayable: Bool {
            guard let amount else { return false }
            return amount > 0 && amount.kurus <= owed.kurus
        }

        /// Now, not when the sheet opened: the other member may record the same payment meanwhile.
        private var owed: Decimal { store.owed(transfer) }

        var body: some View {
            EditorSheet(
                title: String(localized: "Hesaplaştık"), canSave: isPayable,
                save: { store.settle(transfer, amount: amount ?? 0) }
            ) {
                Section {
                    LabeledContent("Tutar") {
                        TextField("₺0", value: $amount, format: .lira)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .accessibilityLabel("Tutar")
                    }
                } header: {
                    Text("\(transfer.from.name) → \(transfer.to.name)")
                } footer: {
                    if owed > 0 {
                        Text("Borç \(owed.lira). Daha azını yazarsanız kalanı açık kalır.")
                    } else {
                        Text("Bu borç bu arada kapandı; yeniden kaydetmeniz gerekmez.")
                    }
                }
            }
        }
    }
#endif
