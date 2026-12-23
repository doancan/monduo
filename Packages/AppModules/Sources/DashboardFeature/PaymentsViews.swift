#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Card statements that are due, soonest first.
    struct StatementsView: View {
        @Environment(HouseholdStore.self) private var store
        @State private var isAddPresented = false
        @State private var editing: CardStatement?
        @State private var paying: CardStatement?

        var body: some View {
            List {
                Group {
                    if store.statements.isEmpty {
                        ContentUnavailableView(
                            "Bekleyen ekstre yok", systemImage: "creditcard",
                            description: Text(
                                "Sağ üstteki + ile son ödeme gününü ve tutarı ekleyin."))
                    }
                    Section {
                        ForEach(store.statements.sorted { $0.due < $1.due }) { statement in
                            Button {
                                editing = statement
                            } label: {
                                RowStack {
                                    IconBadge(symbol: "creditcard", tint: .monduoAccentText)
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
                                        .wholeAmount()
                                        .moneyPrivacy(store.hidesAmounts)
                                }
                                .contentShape(.rect)
                                .accessibilityElement(children: .combine)
                            }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Ödendi", systemImage: "checkmark") {
                                    pay(statement)
                                }
                                .tint(Color.monduoAccent)
                            }
                        }
                    } footer: {
                        if !store.statements.isEmpty {
                            Text(
                                "Ödediğiniz ekstreyi sola kaydırıp işaretleyin. Ekstre ödemesi yeni gider sayılmaz."
                            )
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Ekstreler")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Ekstre ekle", systemImage: "plus") { isAddPresented = true }
                }
            }
            .sheet(isPresented: $isAddPresented) { StatementEditor(statement: nil) }
            .sheet(item: $editing) { StatementEditor(statement: $0) }
            .askingForAccount(for: $paying) { store.markPaid($0, from: $1) }
        }

        private func pay(_ statement: CardStatement) {
            guard store.accounts(payableBy: store.me).isEmpty else {
                paying = statement
                return
            }
            withAnimation { store.markPaid(statement) }
        }
    }

    struct InstallmentsView: View {
        @Environment(HouseholdStore.self) private var store
        @State private var deleting: Installment?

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
                    if store.activeInstallments.isEmpty {
                        ContentUnavailableView(
                            "Aktif taksit yok", systemImage: "square.stack.3d.up",
                            description: Text(
                                "Hızlı ekle'de harcama girerken taksit sayısını seçin."))
                    } else {
                        Section("Aktif taksitler") {
                            ForEach(store.activeInstallments) { installment in
                                VStack(alignment: .leading, spacing: 8) {
                                    RowStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(installment.title)
                                            Text(
                                                "\(installment.card) · \(installment.category.localizedIfBuiltIn)"
                                            )
                                            .font(.subheadline)
                                            .foregroundStyle(Color.monduoSecondaryText)
                                        }
                                        Spacer(minLength: 8)
                                        RowColumn {
                                            Text("\(installment.monthly.lira) / ay")
                                                .monospacedDigit()
                                                .wholeAmount()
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
                                .swipeActions {
                                    // Not destructive: that would remove the row before the answer.
                                    Button("Sil", systemImage: "trash") { deleting = installment }
                                        .tint(.red)
                                }
                                .confirmationDialog(
                                    "\(installment.title) silinsin mi?",
                                    isPresented: Binding(
                                        get: { deleting?.id == installment.id },
                                        set: { if !$0 { deleting = nil } }),
                                    titleVisibility: .visible
                                ) {
                                    Button("Sil", role: .destructive) {
                                        withAnimation { store.delete(installment) }
                                    }
                                } message: {
                                    Text(
                                        "Bu alışverişin bütün taksitleri, geçmiş aylardakiler de, harcamalardan silinir."
                                    )
                                }
                            }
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
