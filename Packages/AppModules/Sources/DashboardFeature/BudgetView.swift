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
                // Budgets and totals are per calendar month; the payday has its own card.
                .navigationSubtitle(Date.now.formatted(.dateTime.month(.wide).year()))
                .toolbar { QuickAddToolbarItem(store: store) }
            }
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
                        if let forecast = store.monthEndForecast {
                            MonthEndForecastRow(forecast: forecast)
                        }
                    } footer: {
                        Text(changeText)
                    }

                    let transfers = store.settlements
                    if let first = transfers.first {
                        Section {
                            NavigationLink {
                                SettlementView()
                            } label: {
                                RowStack {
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
                                        .wholeAmount()
                                        .moneyPrivacy(store.hidesAmounts)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }

                    Section {
                        ForEach(riskiest) { category in
                            NavigationLink {
                                CategoryDetailView(categoryID: category.id)
                            } label: {
                                CategoryRow(category: category)
                            }
                        }
                        NavigationLink("Tüm kategoriler") { CategoriesView() }
                    } header: {
                        Text(
                            store.watchedCategories.isEmpty
                                ? "Kategoriler" : "Dikkat isteyen kategoriler")
                    }

                    Section("Ödemeler") {
                        ForEach(store.payments.prefix(3)) { PaymentRow(payment: $0) }
                        NavigationLink {
                            PaymentsView()
                        } label: {
                            LabeledContent("Tüm ödemeler", value: store.upcomingTotal.lira)
                                .monospacedDigit()
                                .moneyPrivacy(store.hidesAmounts)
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
            let income = String(localized: "Aylık ortak gelir: \(store.monthlyIncome.lira).")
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
                Text(amount.formatted(.wholeLira))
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
