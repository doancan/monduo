#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// The finance area, in three parts: Özet answers "are we okay?", Hareketler lists every record
    /// with filters, Planla holds every setting. Visibility (Ortak / Eşimle / Kişisel) is a filter,
    /// not a separate screen.
    struct BudgetView: View {
        enum Section: String, CaseIterable {
            case summary = "Özet"
            case transactions = "Hareketler"
            case plan = "Planla"
        }

        @Environment(HouseholdStore.self) private var store
        @State private var section = Section.summary

        var body: some View {
            NavigationStack {
                Group {
                    switch section {
                    case .summary: BudgetSummaryList()
                    case .transactions: TransactionsList()
                    case .plan: PlanList()
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    Picker("Bölüm", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .contentSwitcherStyle()
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
                .navigationTitle("Bütçe")
                .navigationSubtitle(periodTitle)
                .toolbar { QuickAddToolbarItem(store: store) }
            }
        }

        /// The current payday cycle, e.g. "15 Kas – 1 Ara".
        private var periodTitle: String {
            let end = store.safeToSpend.nextIncomeDate
            let start = store.lastIncomeDate
            let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
            return "\(start.formatted(style)) – \(end.formatted(style))"
        }
    }

    // MARK: - Özet

    private struct BudgetSummaryList: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dynamicTypeSize) private var typeSize

        var body: some View {
            List {
                Group {
                    Section {
                        SafeToSpendHero()
                    }

                    Section {
                        summary
                    } footer: {
                        Text(changeText)
                    }

                    if let settlement = store.settlement {
                        Section {
                            NavigationLink {
                                SettlementView()
                            } label: {
                                HStack(spacing: 12) {
                                    IconBadge(symbol: "arrow.left.arrow.right", tint: .accentColor)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Hesaplaşma")
                                        // Phrased without suffixes after names: Turkish vowel harmony makes "X'e/X'a" unsafe to generate.
                                        Text(
                                            "\(settlement.from.name) ödeyecek, \(settlement.to.name) alacak"
                                        )
                                        .font(.subheadline)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                    }
                                    Spacer(minLength: 8)
                                    Text(settlement.amount.lira)
                                        .monospacedDigit()
                                        .moneyPrivacy(store.hidesAmounts)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }

                    Section {
                        ForEach(riskiest) { CategoryRow(category: $0) }
                        NavigationLink("Tüm kategoriler") { CategoriesView() }
                    } header: {
                        Text("Dikkat isteyen kategoriler")
                    }

                    Section("Ödemeler") {
                        if let next = store.statements.min(by: { $0.due < $1.due }) {
                            NavigationLink {
                                StatementsView()
                            } label: {
                                FinanceRow(
                                    symbol: "creditcard", title: "Kart ekstreleri",
                                    detail:
                                        "\(next.bank) son ödeme \(next.due.formatted(.relative(presentation: .named)))",
                                    amount: next.amount)
                            }
                        }
                        NavigationLink {
                            InstallmentsView()
                        } label: {
                            FinanceRow(
                                symbol: "square.stack.3d.up", title: "Taksitler",
                                detail: "\(store.installments.count) aktif · bu ay ödenecek",
                                amount: store.installmentsThisMonth)
                        }
                        NavigationLink {
                            SubscriptionsView()
                        } label: {
                            FinanceRow(
                                symbol: "arrow.triangle.2.circlepath", title: "Abonelikler",
                                detail:
                                    "\(store.subscriptions.count) düzenli ödeme, faturalar dahil",
                                amount: store.subscriptionsMonthly)
                        }
                    }

                    Section("Birikim hedefleri") {
                        ForEach(store.goals) { GoalRow(goal: $0) }
                    }

                    Section {
                        NavigationLink {
                            StatisticsView()
                        } label: {
                            Label("İstatistikler", systemImage: "chart.bar.xaxis")
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .listSectionSpacing(.compact)
        }

        private var riskiest: [BudgetCategory] {
            Array(store.categories.sorted { $0.ratio > $1.ratio }.prefix(3))
        }

        private var changeText: String {
            guard let change = store.changeFromSamePeriod else {
                return "Geçen ayla kıyas, ilk ay tamamlanınca görünür."
            }
            let day = Calendar.current.component(.day, from: .now)
            let percent = abs(change).formatted(.percent.precision(.fractionLength(0)))
            let direction = change <= 0 ? "az" : "fazla"
            let comparison =
                "Geçen ayın ilk \(day) gününe göre \(percent) \(direction) harcandı."
            guard !store.hidesAmounts else { return comparison }
            return "\(comparison) Bu dönem ortak gelir: \(store.monthlyIncome.lira)."
        }

        @ViewBuilder
        private var summary: some View {
            let remaining = store.monthlyBudget - store.spentThisMonth
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    AmountRow("Esnek bütçe", value: store.monthlyBudget.lira)
                    AmountRow("Harcanan", value: store.spentThisMonth.lira)
                    AmountRow("Kalan", value: remaining.lira)
                }
                .monospacedDigit()
            } else {
                HStack(spacing: 0) {
                    figure("Esnek bütçe", store.monthlyBudget, tint: .primary)
                    Divider()
                    figure("Harcanan", store.spentThisMonth, tint: .primary)
                    Divider()
                    figure(
                        "Kalan", remaining,
                        tint: remaining >= 0 ? Color.monduoIncome : Color.monduoWarning)
                }
                .padding(.vertical, 6)
            }
        }

        private func figure(_ title: String, _ amount: Decimal, tint: Color) -> some View {
            VStack(spacing: 4) {
                Text(title)
                    .font(.footnote)
                    .foregroundStyle(Color.monduoSecondaryText)
                Text(amount.formatted(.currency(code: "TRY").precision(.fractionLength(0))))
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .moneyPrivacy(store.hidesAmounts)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }
#endif
