#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Subscriptions: count and yearly total up top, each row says when it renews; add from a
    /// catalogue of common Turkish services or a custom one.
    struct SubscriptionsView: View {
        @Environment(HouseholdStore.self) private var store
        @State private var showsYearly = false
        @State private var isAddPresented = false

        var body: some View {
            List {
                Group {
                    Section {
                        RowStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(store.subscriptions.count)")
                                    .font(.largeTitle.weight(.bold))
                                    .monospacedDigit()
                                Text("aktif ödeme")
                                    .foregroundStyle(Color.monduoSecondaryText)
                            }
                            Spacer()
                            RowColumn {
                                Text(
                                    (showsYearly
                                        ? store.subscriptionsYearly
                                        : store.subscriptionsMonthly).lira
                                )
                                .font(.title2.weight(.semibold))
                                .monospacedDigit()
                                .wholeAmount()
                                .contentTransition(.numericText())
                                .moneyPrivacy(store.hidesAmounts)
                                Button(showsYearly ? "yılda ⌃" : "ayda ⌃") {
                                    withAnimation { showsYearly.toggle() }
                                }
                                .monduoAction()
                                .buttonStyle(.borderless)
                                .accessibilityLabel(
                                    showsYearly
                                        ? "Yıllık gösteriliyor, aylığa geç"
                                        : "Aylık gösteriliyor, yıllığa geç")
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    if store.subscriptions.isEmpty {
                        ContentUnavailableView(
                            "Abonelik yok", systemImage: "arrow.triangle.2.circlepath",
                            description: Text(
                                "Sağ üstteki + ile fatura ve aboneliklerinizi ekleyin; ödeme günleri Bugün ekranında görünür."
                            ))
                    } else {
                        Section("Sıradaki yenilemeler") {
                            ForEach(
                                store.subscriptions.sorted { $0.due(on: .now) < $1.due(on: .now) }
                            ) {
                                subscription in
                                NavigationLink {
                                    SubscriptionDetail(subscription: subscription)
                                } label: {
                                    RowStack {
                                        IconBadge(
                                            symbol: subscription.symbol, tint: .monduoAccentText)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(subscription.name)
                                            Text(
                                                UpcomingPayment.dueText(
                                                    subscription.due(on: .now), on: .now)
                                            )
                                            .font(.subheadline)
                                            .foregroundStyle(
                                                subscription.isOverdue(on: .now)
                                                    ? Color.monduoWarning
                                                    : Color.monduoSecondaryText)
                                        }
                                        Spacer(minLength: 8)
                                        Text(subscription.amount.lira)
                                            .monospacedDigit()
                                            .wholeAmount()
                                            .moneyPrivacy(store.hidesAmounts)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Abonelikler")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Abonelik ekle", systemImage: "plus") { isAddPresented = true }
                }
            }
            .sheet(isPresented: $isAddPresented) {
                AddSubscriptionSheet()
            }
        }
    }

    struct SubscriptionDetail: View {
        @Environment(HouseholdStore.self) private var store
        private let initial: Subscription
        @State private var isDeleteConfirming = false
        @State private var isEditPresented = false
        @Environment(\.dismiss) private var dismiss

        @State private var paying: Subscription?

        init(subscription: Subscription) {
            initial = subscription
        }

        private var subscription: Subscription {
            store.subscriptions.first { $0.id == initial.id } ?? initial
        }

        var body: some View {
            List {
                Group {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            IconBadge(symbol: subscription.symbol, tint: .monduoAccentText)
                                .scaleEffect(1.4, anchor: .leading)
                                .padding(.bottom, 6)
                            Text(subscription.name)
                                .font(.title.weight(.bold))
                            Text(
                                subscription.month == nil
                                    ? "\(subscription.amount.lira) / ay"
                                    : "\(subscription.amount.lira) / yıl"
                            )
                            .font(.title3)
                            .monospacedDigit()
                            .foregroundStyle(Color.monduoSecondaryText)
                            .moneyPrivacy(store.hidesAmounts)
                        }
                        .padding(.vertical, 6)
                    }
                    Section {
                        LabeledContent(
                            subscription.isOverdue(on: .now) ? "Gecikmiş ödeme" : "Sonraki ödeme",
                            value: subscription.due(on: .now).formatted(
                                subscription.month == nil
                                    ? .dateTime.day().month(.wide).weekday(.wide)
                                    : .dateTime.day().month(.wide).year()))
                        LabeledContent(
                            "Ne zamandır",
                            value: String(localized: "\(subscription.monthsActive) ay"))
                        let paid = store.totalPaid(for: subscription)
                        if paid > 0 {
                            LabeledContent("Kayıtlı ödemeler", value: paid.lira)
                                .moneyPrivacy(store.hidesAmounts)
                        }
                        LabeledContent("Yılda", value: subscription.yearlyAmount.lira)
                            .moneyPrivacy(store.hidesAmounts)
                    }
                    .monospacedDigit()
                    // A yearly bill that was never paid here is simply not due yet.
                    let canBePaid = subscription.canBePaid(on: .now)
                    if canBePaid || subscription.lastPaid != nil {
                        Section {
                            if canBePaid {
                                Button("Ödendi olarak işaretle", systemImage: "checkmark.circle") {
                                    paying = subscription
                                }
                                .monduoAction()
                            } else {
                                Label("Bu dönem ödendi", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(Color.monduoSecondaryText)
                            }
                        } footer: {
                            Text(
                                "Harcamalara yazılır; sonraki dönemin ödemesi sıraya girer."
                            )
                        }
                    }
                    Section {
                        Button("Düzenli ödemeyi sil", systemImage: "trash", role: .destructive) {
                            isDeleteConfirming = true
                        }
                        .monduoAction(role: .destructive)
                        .confirmationDialog(
                            "\(subscription.name) silinsin mi?", isPresented: $isDeleteConfirming,
                            titleVisibility: .visible
                        ) {
                            Button("Sil", role: .destructive) {
                                store.delete(initial, from: \.subscriptions)
                            }
                        } message: {
                            Text(
                                "Geçmiş ödemeler harcamalarda kalır; yalnızca gelecekteki hatırlatmalar durur."
                            )
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle(subscription.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Düzenle") { isEditPresented = true }
                }
            }
            .sheet(isPresented: $isEditPresented) {
                AddSubscriptionSheet(editing: subscription)
            }
            .sheet(item: $paying) { BillPaymentSheet(bill: $0) }
            .onChange(of: store.subscriptions.contains { $0.id == initial.id }) { _, exists in
                if !exists { dismiss() }
            }
        }
    }
#endif
