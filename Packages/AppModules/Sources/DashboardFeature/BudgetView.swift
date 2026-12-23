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
                .topBar {
                    Picker("Bölüm", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.localizedTitle) }
                    }
                    .contentSwitcherStyle()
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
                .navigationTitle("Finans")
                .navigationSubtitle(periodTitle)
                .toolbar { QuickAddToolbarItem(store: store) }
            }
        }

        /// The current payday cycle, e.g. "15 Kas – 1 Ara".
        private var periodTitle: String {
            guard !store.incomes.isEmpty else {
                return Date.now.formatted(.dateTime.month(.wide).year())
            }
            let end = store.safeToSpend.nextIncomeDate
            let start = store.lastIncomeDate
            let style = Date.FormatStyle.dateTime.day().month(.abbreviated)
            return "\(start.formatted(style)) – \(end.formatted(style))"
        }
    }

    extension View {
        /// Keeps controls above a scrolling list. On iOS 26 `safeAreaBar` also blurs the large title
        /// above it, so there the bar gets the screen's own background instead.
        @ViewBuilder
        fileprivate func topBar(@ViewBuilder content: () -> some View) -> some View {
            if #available(iOS 27, *) {
                safeAreaBar(edge: .top, spacing: 0, content: content)
            } else {
                let bar = content()
                safeAreaInset(edge: .top, spacing: 0) {
                    bar.background(Color.monduoBackground, ignoresSafeAreaEdges: [])
                }
            }
        }
    }

    // MARK: - Özet

    private struct BudgetSummaryList: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        @Environment(\.dynamicTypeSize) private var typeSize
        @State private var isBudgetPresented = false
        @State private var isGoalPresented = false
        @State private var editingGoal: SavingsGoal?

        var body: some View {
            List {
                Group {
                    if store.tracksCash {
                        Section { SafeToSpendHero() }
                    } else if store.monthlyBudget > 0 {
                        Section { RemainingBudgetHero() }
                    }
                    AccountsSection()
                    if store.monthlyBudget == 0 {
                        Section {
                            Button("Bütçeyi ayarla", systemImage: "slider.horizontal.3") {
                                isBudgetPresented = true
                            }
                            .monduoAction()
                        } footer: {
                            Text("Aylık tutarı girince kalan para ve ayın gidişatı görünür.")
                        }
                    }

                    Section {
                        summary
                    } footer: {
                        Text(changeText)
                    }

                    let transfers = store.settlements
                    if let first = transfers.first {
                        Section {
                            NavigationLink {
                                SettlementView()
                            } label: {
                                HStack(spacing: 12) {
                                    IconBadge(
                                        symbol: "arrow.left.arrow.right", tint: .monduoAccentText)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Hesaplaşma")
                                        // Phrased without suffixes after names: Turkish vowel harmony makes "X'e/X'a" unsafe to generate.
                                        Text(
                                            transfers.count == 1
                                                ? "\(first.from.name) ödeyecek, \(first.to.name) alacak"
                                                : "\(transfers.count) ödemeyle eşitlenir"
                                        )
                                        .font(.subheadline)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                    }
                                    Spacer(minLength: 8)
                                    Text(transfers.reduce(0) { $0 + $1.amount }.lira)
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
                        Text(
                            store.watchedCategories.isEmpty
                                ? "Kategoriler" : "Dikkat isteyen kategoriler")
                    }

                    Section("Ödemeler") {
                        let next = store.statements.min { $0.due < $1.due }
                        NavigationLink {
                            StatementsView()
                        } label: {
                            FinanceRow(
                                symbol: "creditcard", title: String(localized: "Kart ekstreleri"),
                                detail: next.map {
                                    String(
                                        localized:
                                            "\($0.bank) son ödeme \($0.due.formatted(.relative(presentation: .named)))"
                                    )
                                } ?? String(localized: "Bekleyen ekstre yok"),
                                amount: next?.amount ?? 0)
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
                                detail:
                                    String(
                                        localized:
                                            "\(store.subscriptions.count) düzenli ödeme, faturalar dahil"
                                    ),
                                amount: store.subscriptionsMonthly)
                        }
                    }

                    Section("Birikim hedefleri") {
                        ForEach(store.goals) { goal in
                            Button {
                                editingGoal = goal
                            } label: {
                                GoalRow(goal: goal).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                        Button("Hedef ekle", systemImage: "plus") { isGoalPresented = true }
                            .monduoAction()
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
            .refreshable { await session?.refresh() }
            .listSectionSpacing(.compact)
            .sheet(isPresented: $isBudgetPresented) { BudgetEditor() }
            .sheet(isPresented: $isGoalPresented) { GoalEditor(goal: nil) }
            .sheet(item: $editingGoal) { GoalEditor(goal: $0) }
        }

        private var riskiest: [BudgetCategory] {
            Array(store.categories.sorted { ($0.ratio, $0.spent) > ($1.ratio, $1.spent) }.prefix(3))
        }

        private var changeText: String {
            guard let change = store.changeFromSamePeriod else {
                return String(localized: "Geçen ayla kıyas, ilk ay tamamlanınca görünür.")
            }
            let day = Calendar.current.component(.day, from: .now)
            let percent = abs(change).formatted(.percent.precision(.fractionLength(0)))
            let comparison =
                change <= 0
                ? String(localized: "Geçen ayın ilk \(day) gününe göre \(percent) az harcandı.")
                : String(localized: "Geçen ayın ilk \(day) gününe göre \(percent) fazla harcandı.")
            guard !store.hidesAmounts else { return comparison }
            let income = String(localized: "Bu dönem ortak gelir: \(store.monthlyIncome.lira).")
            return "\(comparison) \(income)"
        }

        @ViewBuilder
        private var summary: some View {
            // Without a budget there is nothing left over or overspent to report.
            let hasBudget = store.monthlyBudget > 0
            let remaining = store.monthlyBudget - store.spentThisMonth
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    if hasBudget {
                        AmountRow(String(localized: "Bütçe"), value: store.monthlyBudget.lira)
                    }
                    AmountRow(String(localized: "Harcanan"), value: store.spentThisMonth.lira)
                    if hasBudget {
                        AmountRow(String(localized: "Kalan"), value: remaining.lira)
                    }
                }
                .monospacedDigit()
            } else {
                HStack(spacing: 0) {
                    if hasBudget {
                        figure(String(localized: "Bütçe"), store.monthlyBudget, tint: .primary)
                        Divider()
                    }
                    figure(String(localized: "Harcanan"), store.spentThisMonth, tint: .primary)
                    if hasBudget {
                        Divider()
                        figure(
                            String(localized: "Kalan"), remaining,
                            tint: remaining >= 0 ? Color.monduoIncome : Color.monduoWarning)
                    }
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
