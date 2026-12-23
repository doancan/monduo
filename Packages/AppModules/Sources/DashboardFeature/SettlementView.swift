#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Who paid what for shared spending this period, and the transfers that even it out.
    struct SettlementView: View {
        @Environment(HouseholdStore.self) private var store
        @State private var isSettled = false

        var body: some View {
            List {
                Group {
                    if !store.settlements.isEmpty, !isSettled {
                        Section {
                            ForEach(store.settlements) { transfer in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("\(transfer.from.name) → \(transfer.to.name)")
                                        .font(.headline)
                                    Text(transfer.amount.lira)
                                        .font(.largeTitle.weight(.bold))
                                        .monospacedDigit()
                                        .moneyPrivacy(store.hidesAmounts)
                                }
                                .padding(.vertical, 6)
                                .accessibilityElement(children: .combine)
                            }
                            // Real households cannot record the transfer yet.
                            if store.isSample {
                                Button {
                                    withAnimation { isSettled = true }
                                } label: {
                                    Label("Hesaplaştık", systemImage: "checkmark.circle")
                                        .frame(maxWidth: .infinity)
                                        .prominentButtonLabel()
                                }
                                .buttonStyle(.glassProminent)
                            }
                        } footer: {
                            Text("Ödenince bu dönemin ortak harcamaları eşitlenir.")
                        }
                    } else {
                        ContentUnavailableView(
                            "Hesaplar denk", systemImage: "checkmark.seal",
                            description: Text("Bu dönem kimse kimseye borçlu değil."))
                    }

                    Section {
                        ForEach(store.balances) { balance in
                            HStack(spacing: 12) {
                                MemberAvatar(member: balance.member)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(balance.member.name)
                                    Text(
                                        "Payı %\(Int((store.share(of: balance.member) * 100).rounded())) · \(balance.owes.lira)"
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(Color.monduoSecondaryText)
                                    .moneyPrivacy(store.hidesAmounts)
                                }
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Group {
                                        Text("\(balance.paid.lira) ödedi")
                                            .monospacedDigit()
                                        Text(
                                            balance.net >= 0
                                                ? "+\(balance.net.lira)" : "−\((-balance.net).lira)"
                                        )
                                        .font(.subheadline)
                                        .monospacedDigit()
                                        .foregroundStyle(
                                            balance.net >= 0
                                                ? Color.monduoIncome : Color.monduoWarning)
                                    }
                                    .moneyPrivacy(store.hidesAmounts)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } header: {
                        Text("Bu dönem ortak harcamalar")
                    } footer: {
                        Text(
                            "Bölüşüm: \(store.splitRule.localizedTitle). Kişisel kayıtlar hesaba girmez. Bölüşümü Planla'dan değiştirebilirsiniz."
                        )
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Hesaplaşma")
        }
    }
#endif
