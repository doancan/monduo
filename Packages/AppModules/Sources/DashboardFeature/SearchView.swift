#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// One search across the home: belongings (with where they are), stock, bills, the list and
    /// spending. Every result opens its own record, except the list, which lives on its tab.
    struct SearchView: View {
        @Environment(HouseholdStore.self) private var store
        @Binding var selection: MainTabs.Tab
        @State private var query = ""
        /// The field stays on screen; this only tracks whether it is being edited.
        @State private var isSearchPresented = false
        @State private var editing: StockItem?
        @State private var editingExpense: Expense?

        /// The query is prepared once per search, not once per record.
        private func matcher() -> (String) -> Bool {
            let key = query.searchKey
            return { $0.searchKey.contains(key) }
        }

        var body: some View {
            NavigationStack {
                List {
                    Group {
                        if query.isEmpty && !store.recentSearches.isEmpty {
                            Section {
                                ForEach(store.recentSearches, id: \.self) { recent in
                                    Button {
                                        query = recent
                                    } label: {
                                        Label(recent, systemImage: "clock.arrow.circlepath")
                                    }
                                    .foregroundStyle(Color.monduoPrimaryText)
                                }
                            } header: {
                                ViewThatFits(in: .horizontal) {
                                    HStack { recentHeader }
                                    VStack(alignment: .leading) { recentHeader }
                                }
                            }
                        }
                        if query.isEmpty && store.isFresh && store.belongings.isEmpty {
                            ContentUnavailableView(
                                "Evinizde arayın", systemImage: "magnifyingglass",
                                description: Text(
                                    "Eklediğiniz eşyalar, stoklar, liste ve harcamalar burada bulunur."
                                ))
                        } else if query.isEmpty {
                            Section("Önerilen") {
                                ForEach(store.searchSuggestions, id: \.self) {
                                    suggestion in
                                    Button {
                                        query = suggestion
                                        isSearchPresented = true
                                    } label: {
                                        Label(suggestion, systemImage: "magnifyingglass")
                                    }
                                    .foregroundStyle(Color.monduoPrimaryText)
                                }
                            }
                        } else {
                            results
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle("Ara")
                .toolbar { QuickAddToolbarItem(store: store) }
                .searchable(
                    text: $query, isPresented: $isSearchPresented,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Eşya, stok, harcama…"
                )
                .onSubmit(of: .search) { store.remember(search: query) }
                .navigationDestination(for: Belonging.self) { BelongingDetailView(item: $0) }
                .navigationDestination(for: Subscription.self) {
                    SubscriptionDetail(subscription: $0)
                }
                .sheet(item: $editing) { StockEditor(item: $0) }
                .sheet(item: $editingExpense) { ExpenseEditor(expense: $0) }
            }
        }

        @ViewBuilder
        private var recentHeader: some View {
            Text("Son aramalar")
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Temizle") { withAnimation { store.recentSearches.removeAll() } }
                .monduoAction()
                .font(.subheadline)
                .textCase(nil)
                .fixedSize()
        }

        @ViewBuilder
        private var results: some View {
            let matches = matcher()
            let belongings = store.belongings.filter {
                matches($0.name) || $0.path.contains(where: matches)
                    || ("garanti".matchesSearch(query) && $0.warrantyEnds != nil)
            }
            let stock = store.stock.filter { matches($0.name) }
            let bills = store.subscriptions.filter { matches($0.name) }
            let list = store.shopping.filter { matches($0.name) }
            let expenses = store.expenses.filter {
                matches($0.title) || matches($0.category)
                    || matches($0.category.localizedIfBuiltIn)
            }

            if belongings.isEmpty && stock.isEmpty && bills.isEmpty && list.isEmpty
                && expenses.isEmpty
            {
                // The phone keeps about 13 months, so "no record" needs that qualification.
                ContentUnavailableView {
                    Label("Sonuç yok", systemImage: "magnifyingglass")
                } description: {
                    Text(
                        "“\(query)” için kayıt bulunamadı. Bu telefonda yaklaşık son 13 ayın kayıtları var; daha eski kayıtlar burada aranmaz."
                    )
                }
            }
            if !belongings.isEmpty {
                Section("Eşyalar") {
                    ForEach(belongings) { item in
                        NavigationLink(value: item) {
                            HStack(spacing: 12) {
                                IconBadge(symbol: item.symbol, tint: .monduoAccentText)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                    Text(item.path.joined(separator: " › "))
                                        .font(.subheadline)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                }
                            }
                        }
                    }
                }
            }
            if !stock.isEmpty {
                Section("Stok") {
                    ForEach(stock) { item in
                        Button {
                            editing = item
                        } label: {
                            LabeledContent(
                                item.name,
                                value:
                                    "\(item.quantity) \(item.unit.localizedIfBuiltIn) · \(item.place)"
                            )
                        }
                        .foregroundStyle(Color.monduoPrimaryText)
                    }
                }
            }
            if !bills.isEmpty {
                Section("Faturalar ve abonelikler") {
                    ForEach(bills) { bill in
                        NavigationLink(value: bill) {
                            HStack {
                                Text(bill.name)
                                Spacer(minLength: 8)
                                Text(bill.amount.lira)
                                    .monospacedDigit()
                                    .moneyPrivacy(store.hidesAmounts)
                            }
                        }
                    }
                }
            }
            if !list.isEmpty {
                Section("Alışveriş listesi") {
                    ForEach(list) { entry in
                        Button {
                            selection = .shopping
                        } label: {
                            LabeledContent(
                                entry.name,
                                value: entry.isInCart
                                    ? String(localized: "Sepette") : String(localized: "Alınacak"))
                        }
                        .foregroundStyle(Color.monduoPrimaryText)
                        .accessibilityHint("Alışveriş sekmesini açar")
                    }
                }
            }
            if !expenses.isEmpty {
                Section {
                    ForEach(expenses) { expense in
                        Button {
                            editingExpense = expense
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                ExpenseRow(expense: expense)
                                Text(expense.date.formatted(.dateTime.day().month(.wide).year()))
                                    .font(.footnote)
                                    .foregroundStyle(Color.monduoSecondaryText)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Düzenler")
                    }
                } header: {
                    Text("Harcamalar")
                } footer: {
                    Text(
                        "Bu telefonda yaklaşık son 13 ayın harcamaları var. Daha eski harcamalar burada aranmaz."
                    )
                }
            }
        }
    }
#endif
