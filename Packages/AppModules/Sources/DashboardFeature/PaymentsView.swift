#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Everything that has to be paid in the next month in one list, whatever kind of record it
    /// comes from. Overdue payments stay on top until they are marked.
    struct PaymentsView: View {
        @Environment(HouseholdStore.self) private var store
        @State private var isStatementPresented = false
        @State private var isBillPresented = false

        var body: some View {
            let overdue = store.payments.filter { $0.isOverdue(on: .now) }
            let upcoming = store.payments.filter { !$0.isOverdue(on: .now) }
            List {
                Group {
                    if store.payments.isEmpty {
                        ContentUnavailableView(
                            "Yaklaşan ödeme yok", systemImage: "checkmark.circle",
                            description: Text(
                                "Sağ üstteki + ile ekstre, fatura ya da abonelik ekleyin.")
                        )
                    }
                    if !overdue.isEmpty {
                        Section("Gecikenler") {
                            ForEach(overdue) { PaymentRow(payment: $0) }
                        }
                    }
                    if !upcoming.isEmpty {
                        Section {
                            ForEach(upcoming) { PaymentRow(payment: $0) }
                        } header: {
                            Text("Önümüzdeki 31 gün")
                        } footer: {
                            Text("Ödediğinizi sola kaydırıp işaretleyin.")
                        }
                    }
                    PaymentListsSection()
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Ödemeler")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Ekstre ekle", systemImage: "creditcard") {
                            isStatementPresented = true
                        }
                        Button(
                            "Fatura ya da abonelik ekle", systemImage: "arrow.triangle.2.circlepath"
                        ) {
                            isBillPresented = true
                        }
                    } label: {
                        Label("Ekle", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $isStatementPresented) { StatementEditor(statement: nil) }
            .sheet(isPresented: $isBillPresented) { AddSubscriptionSheet() }
        }
    }

    /// One payment; opens the record it stands for.
    struct PaymentRow: View {
        @Environment(HouseholdStore.self) private var store
        let payment: UpcomingPayment
        @State private var editing: CardStatement?
        @State private var payingStatement: CardStatement?
        @State private var payingBill: Subscription?

        var body: some View {
            Group {
                if let bill = store.subscriptions.first(where: { $0.id == payment.id }) {
                    NavigationLink {
                        SubscriptionDetail(subscription: bill)
                    } label: {
                        label
                    }
                } else {
                    Button {
                        editing = store.statements.first { $0.id == payment.id }
                    } label: {
                        label.contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .swipeActions {
                if store.canBePaid(payment) {
                    Button("Ödendi", systemImage: "checkmark", action: pay)
                        .tint(Color.monduoAccent)
                }
            }
            .sheet(item: $editing) { StatementEditor(statement: $0) }
            .sheet(item: $payingBill) { BillPaymentSheet(bill: $0) }
            .sheet(item: $payingStatement) { StatementPaymentSheet(statement: $0) }
        }

        private var label: some View {
            FinanceRow(
                symbol: payment.symbol, title: payment.title, detail: payment.dueText(on: .now),
                amount: payment.amount, isWarning: payment.isOverdue(on: .now))
        }

        private func pay() {
            payingBill = store.subscriptions.first { $0.id == payment.id }
            payingStatement = store.statements.first { $0.id == payment.id }
        }
    }

    /// Marks a bill as paid. Most bills differ from month to month, so the amount can be corrected.
    struct BillPaymentSheet: View {
        @Environment(HouseholdStore.self) private var store
        let bill: Subscription

        var body: some View {
            PaymentSheet(
                title: bill.name, amount: bill.amount,
                note: "Bu tarihle harcamalara yazılır. Tutar, sonraki ödemenin tahmini olur."
            ) { store.markPaid(bill, amount: $0, on: $1, from: $2) }
        }
    }

    /// Paying a card statement, in full or in part.
    struct StatementPaymentSheet: View {
        @Environment(HouseholdStore.self) private var store
        let statement: CardStatement
        var onPaid: () -> Void = {}

        var body: some View {
            PaymentSheet(
                title: statement.bank, amount: statement.amount, offersCard: false,
                note:
                    "Daha az öderseniz kalan tutar ekstre olarak beklemeye devam eder. Ekstre ödemesi yeni gider sayılmaz."
            ) {
                store.markPaid(statement, amount: $0, on: $1, from: $2)
                onPaid()
            }
        }
    }

    private struct PaymentSheet: View {
        @Environment(HouseholdStore.self) private var store
        let title: String
        let offersCard: Bool
        let note: LocalizedStringKey
        let pay: (Decimal, Date, Account.ID?) -> Void
        @State private var amount: Decimal?
        @State private var account: Account.ID?
        @State private var date = Date.now

        init(
            title: String, amount: Decimal, offersCard: Bool = true, note: LocalizedStringKey,
            pay: @escaping (Decimal, Date, Account.ID?) -> Void
        ) {
            self.title = title
            self.offersCard = offersCard
            self.note = note
            self.pay = pay
            _amount = State(initialValue: amount)
        }

        var body: some View {
            EditorSheet(
                title: title, saveTitle: "Ödendi", canSave: (amount ?? 0) > 0,
                save: {
                    withAnimation { pay(amount ?? 0, date, account) }
                    // "No account" for a statement says nothing about the next purchase.
                    if !store.accounts.isEmpty, offersCard || account != nil {
                        PaymentSource.remember(account)
                    }
                },
                requirement: "Kaydetmek için tutar girin."
            ) {
                Section {
                    AmountField(String(localized: "Ödenen tutar"), amount: $amount)
                    DatePicker(
                        "Ödeme tarihi", selection: $date, in: ...Date.now,
                        displayedComponents: .date)
                    if !store.accounts(payableBy: store.me).isEmpty {
                        PaymentSourcePicker(
                            payer: store.me, offersCard: offersCard, selection: $account)
                    }
                } footer: {
                    Text(note)
                }
            }
            .presentationDetents([.medium, .large])
            .onAppear { account = PaymentSource.remembered(in: store, offersCard: offersCard) }
        }
    }

    /// The lists behind the payments, where records are added and changed.
    private struct PaymentListsSection: View {
        @Environment(HouseholdStore.self) private var store

        var body: some View {
            Section("Kayıtlar") {
                NavigationLink {
                    StatementsView()
                } label: {
                    FinanceRow(
                        symbol: "creditcard", title: String(localized: "Kart ekstreleri"),
                        detail: String(localized: "\(store.statements.count) bekleyen ekstre"),
                        amount: store.statements.reduce(0) { $0 + $1.amount })
                }
                NavigationLink {
                    InstallmentsView()
                } label: {
                    FinanceRow(
                        symbol: "square.stack.3d.up", title: String(localized: "Taksitler"),
                        detail: String(
                            localized:
                                "\(store.activeInstallments.count) aktif · bu ay ödenecek"),
                        amount: store.installmentsThisMonth)
                }
                NavigationLink {
                    SubscriptionsView()
                } label: {
                    FinanceRow(
                        symbol: "arrow.triangle.2.circlepath",
                        title: String(localized: "Abonelikler"),
                        detail: String(
                            localized:
                                "\(store.subscriptions.count) düzenli ödeme, faturalar dahil"),
                        amount: store.subscriptionsMonthly)
                }
            }
        }
    }
#endif
