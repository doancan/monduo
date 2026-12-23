#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Closing the loop: bought items go to stock (opt-out per item), the receipt total becomes one
    /// shared expense. Two decisions, one confirm.
    struct FinishShoppingSheet: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss
        @State private var addToStock: Set<ShoppingEntry.ID> = []
        @State private var total: Decimal?
        @State private var account: Account.ID?
        @State private var didAppear = false
        @FocusState private var isTotalFocused: Bool

        private var inCart: [ShoppingEntry] { store.shopping.filter(\.isInCart) }

        var body: some View {
            NavigationStack {
                Form {
                    Group {
                        Section {
                            TextField("Fiş toplamı", value: $total, format: .lira)
                                .accessibilityLabel("Fiş toplamı")
                                .keyboardType(.decimalPad)
                                .font(.title2.weight(.semibold))
                                .monospacedDigit()
                                .focused($isTotalFocused)
                            if !store.accounts(payableBy: store.me).isEmpty {
                                PaymentSourcePicker(payer: store.me, selection: $account)
                            }
                        } header: {
                            Text("Ne kadar ödendi?")
                        } footer: {
                            Text(
                                "Ortak gider olarak “\(store.categoryName(orOther: "Market").localizedIfBuiltIn)” kategorisine yazılır. Boş bırakabilirsiniz."
                            )
                        }

                        Section {
                            ForEach(inCart) { entry in
                                Toggle(isOn: binding(for: entry)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.name)
                                        Text(
                                            entry.linkedStockID == nil
                                                ? "Stokta takip edilmiyor"
                                                : "Stok +\(entry.boughtCount)"
                                        )
                                        .font(.subheadline)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                    }
                                }
                                .disabled(entry.linkedStockID == nil)
                            }
                        } header: {
                            Text("Stoğa ekle")
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle("Alışverişi bitir")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Vazgeç", role: .cancel) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            store.finishShopping(
                                addToStock: addToStock, total: total ?? 0, from: account)
                            if total != nil, !store.accounts.isEmpty {
                                PaymentSource.remember(account)
                            }
                            dismiss()
                        } label: {
                            Text("Kaydet").prominentButtonLabel()
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                // A swipe down must not throw away a typed total; "Vazgeç" still leaves.
                .interactiveDismissDisabled(total != nil)
                .onAppear {
                    guard !didAppear else { return }
                    didAppear = true
                    account = PaymentSource.remembered(in: store)
                    addToStock = Set(inCart.filter { $0.linkedStockID != nil }.map(\.id))
                    isTotalFocused = true
                }
            }
        }

        private func binding(for entry: ShoppingEntry) -> Binding<Bool> {
            Binding(
                get: { addToStock.contains(entry.id) },
                set: { isOn in
                    if isOn { addToStock.insert(entry.id) } else { addToStock.remove(entry.id) }
                })
        }
    }
#endif
