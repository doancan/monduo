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
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(store.subscriptions.count)")
                                    .font(.largeTitle.weight(.bold))
                                    .monospacedDigit()
                                Text("aktif ödeme")
                                    .foregroundStyle(Color.monduoSecondaryText)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(
                                    (showsYearly
                                        ? store.subscriptionsMonthly * 12
                                        : store.subscriptionsMonthly).lira
                                )
                                .font(.title2.weight(.semibold))
                                .monospacedDigit()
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
                                    HStack(spacing: 12) {
                                        IconBadge(
                                            symbol: subscription.symbol, tint: .monduoAccentText)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(subscription.name)
                                            Text(renewalText(subscription))
                                                .font(.subheadline)
                                                .foregroundStyle(
                                                    subscription.isOverdue(on: .now)
                                                        ? Color.monduoWarning
                                                        : Color.monduoSecondaryText)
                                        }
                                        Spacer(minLength: 8)
                                        Text(subscription.amount.lira)
                                            .monospacedDigit()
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

        private func renewalText(_ subscription: Subscription) -> String {
            let due = subscription.due(on: .now)
            let day = due.formatted(.dateTime.day().month(.wide))
            let days =
                Calendar.current.dateComponents(
                    [.day], from: Calendar.current.startOfDay(for: .now), to: due
                ).day ?? 0
            let when =
                switch days {
                case ..<0: String(localized: "Gecikti")
                case 0: String(localized: "Bugün")
                case 1: String(localized: "Yarın")
                default: String(localized: "\(days) gün sonra")
                }
            return "\(when) · \(day)"
        }
    }

    struct SubscriptionDetail: View {
        @Environment(HouseholdStore.self) private var store
        private let initial: Subscription
        @State private var isDeleteConfirming = false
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
                            Text("\(subscription.amount.lira) / ay")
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
                                .dateTime.day().month(.wide).weekday(.wide)))
                        LabeledContent(
                            "Ne zamandır",
                            value: String(localized: "\(subscription.monthsActive) ay"))
                        LabeledContent("Bugüne kadar", value: subscription.totalPaid.lira)
                            .moneyPrivacy(store.hidesAmounts)
                        LabeledContent("Yılda", value: (subscription.amount * 12).lira)
                            .moneyPrivacy(store.hidesAmounts)
                    }
                    .monospacedDigit()
                    Section {
                        if subscription.canBePaid(on: .now) {
                            Button("Bu dönemi ödendi say", systemImage: "checkmark.circle") {
                                if store.accounts(payableBy: store.me).isEmpty {
                                    withAnimation { store.markPaid(subscription) }
                                } else {
                                    paying = subscription
                                }
                            }
                            .monduoAction()
                            .askingForAccount(for: $paying) { store.markPaid($0, from: $1) }
                        } else {
                            Label("Bu dönem ödendi", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(Color.monduoSecondaryText)
                        }
                    } footer: {
                        Text(
                            "Bugünün tarihiyle harcamalara yazılır; sıradaki ödeme bir sonraki aya geçer."
                        )
                    }
                    Section {
                        Button("Aboneliği sil", systemImage: "trash", role: .destructive) {
                            isDeleteConfirming = true
                        }
                        .monduoAction(role: .destructive)
                        .confirmationDialog(
                            "\(subscription.name) silinsin mi?", isPresented: $isDeleteConfirming,
                            titleVisibility: .visible
                        ) {
                            Button("Sil", role: .destructive) {
                                store.delete(initial, from: \.subscriptions)
                                dismiss()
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
        }
    }
#endif
