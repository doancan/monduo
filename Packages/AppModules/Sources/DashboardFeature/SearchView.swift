#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// One search across the home: belongings (with where they are), stock, the list and spending.
    struct SearchView: View {
        @Environment(HouseholdStore.self) private var store
        @Binding var selection: MainTabs.Tab
        @State private var query = ""
        @State private var editing: StockItem?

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
                .searchable(text: $query, prompt: "Eşya, stok, harcama…")
                .onSubmit(of: .search) { store.remember(search: query) }
                .navigationDestination(for: Belonging.self) { BelongingDetailView(item: $0) }
                .sheet(item: $editing) { StockEditor(item: $0) }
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
            let list = store.shopping.filter { matches($0.name) }
            let expenses = store.expenses.filter {
                matches($0.title) || matches($0.category)
                    || matches($0.category.localizedIfBuiltIn)
            }

            if belongings.isEmpty && stock.isEmpty && list.isEmpty && expenses.isEmpty {
                ContentUnavailableView.search(text: query)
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
                Section("Harcamalar") {
                    ForEach(expenses) { expense in
                        Button {
                            selection = .budget
                        } label: {
                            AmountRow(expense.title.localizedIfBuiltIn, value: expense.amount.lira)
                        }
                        .foregroundStyle(Color.monduoPrimaryText)
                        .accessibilityHint("Bütçe sekmesini açar")
                    }
                }
            }
        }
    }
#endif
