#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Shared list grouped like a store walk. Checked items drop into "Sepette"; "Bitir" closes the
    /// loop into stock and budget.
    struct ShoppingView: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        @State private var isFinishPresented = false
        @State private var newItem = ""
        @FocusState private var isAdding: Bool

        private var pending: [ShoppingEntry] { store.shopping.filter { !$0.isInCart } }
        private var inCart: [ShoppingEntry] { store.shopping.filter(\.isInCart) }
        /// A store walk, not the alphabet: produce first, cleaning last, anything else after.
        private static let aisleOrder = Aisle.allCases.map(\.title)

        private var groups: [(String, [ShoppingEntry])] {
            Dictionary(grouping: pending, by: \.category)
                .sorted { lhs, rhs in
                    let left = Self.aisleOrder.firstIndex(of: lhs.key) ?? Self.aisleOrder.count
                    let right = Self.aisleOrder.firstIndex(of: rhs.key) ?? Self.aisleOrder.count
                    return left == right
                        ? lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
                        : left < right
                }
                .map { ($0.key, $0.value) }
        }
        private var suggestions: [StockItem] { store.lowStock.filter { !store.isOnList($0) } }

        var body: some View {
            NavigationStack {
                List {
                    Group {
                        Section {
                            HStack(spacing: 12) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(Color.monduoAccentText)
                                    .accessibilityHidden(true)
                                TextField("Ürün ekle (ör. 2 litre süt)", text: $newItem)
                                    .textInput(.sentence)
                                    .submitLabel(.done)
                                    .focused($isAdding)
                                    .onSubmit(add)
                            }
                        }

                        let usuals = store.usuals.filter { name in
                            !store.shopping.contains { $0.name == name && !$0.isInCart }
                        }
                        if !usuals.isEmpty {
                            Section {
                                ScrollView(.horizontal) {
                                    HStack(spacing: 8) {
                                        ForEach(usuals, id: \.self) { name in
                                            Button {
                                                withAnimation { store.addToList(usual: name) }
                                            } label: {
                                                Label(name, systemImage: "arrow.counterclockwise")
                                                    .font(.subheadline)
                                            }
                                            .buttonStyle(.bordered)
                                            .buttonBorderShape(.capsule)
                                            .accessibilityLabel("\(name) tekrar ekle")
                                        }
                                    }
                                }
                                .scrollIndicators(.hidden)
                                .listRowInsets(
                                    EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                            } header: {
                                Text("Sık aldıklarınız")
                            }
                        }

                        if !suggestions.isEmpty {
                            Section {
                                ScrollView(.horizontal) {
                                    HStack(spacing: 8) {
                                        ForEach(suggestions) { item in
                                            Button {
                                                withAnimation { store.addToList(item) }
                                            } label: {
                                                Label(item.name, systemImage: "plus")
                                                    .font(.subheadline)
                                            }
                                            .buttonStyle(.bordered)
                                            .buttonBorderShape(.capsule)
                                        }
                                    }
                                }
                                .scrollIndicators(.hidden)
                                .listRowInsets(
                                    EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                            } header: {
                                Text("Azalan stoklardan")
                            }
                        }

                        if pending.isEmpty && inCart.isEmpty {
                            ContentUnavailableView(
                                "Liste boş", systemImage: "cart",
                                description: Text(
                                    "Yukarıya yazıp ekleyin. Evdeki herkes aynı listeyi görür."
                                ))
                        }

                        ForEach(groups, id: \.0) { category, entries in
                            Section(category) {
                                ForEach(entries) { entry in
                                    ShoppingRow(entry: entry)
                                }
                            }
                        }

                        if !inCart.isEmpty {
                            Section {
                                ForEach(inCart) { entry in
                                    ShoppingRow(entry: entry)
                                }
                            } header: {
                                Text("Sepette · \(inCart.count)")
                            }
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .refreshable { await session?.refresh() }
                .navigationTitle("Alışveriş")
                .navigationSubtitle("\(pending.count) ürün · \(store.householdName)")
                .toolbar {
                    if !inCart.isEmpty {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Bitir", systemImage: "checkmark") { isFinishPresented = true }
                                .labelStyle(.titleAndIcon)
                        }
                    }
                    QuickAddToolbarItem(store: store)
                }
                .sheet(isPresented: $isFinishPresented) {
                    FinishShoppingSheet()
                }
                .animation(.snappy, value: store.shopping)
            }
        }

        /// Adds the line and keeps the keyboard, so a whole list can be typed in one go.
        private func add() {
            guard !newItem.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            store.addToList(line: newItem)
            newItem = ""
            isAdding = true
        }
    }

    private struct ShoppingRow: View {
        @Environment(HouseholdStore.self) private var store
        let entry: ShoppingEntry
        @State private var isEditing = false

        var body: some View {
            Button {
                withAnimation(.snappy) { store.toggleCart(entry) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: entry.isInCart ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(
                            entry.isInCart ? Color.monduoAccentText : Color.monduoSecondaryText
                        )
                        .contentTransition(.symbolEffect(.replace))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.name)
                            .strikethrough(entry.isInCart)
                            .foregroundStyle(
                                entry.isInCart ? Color.monduoSecondaryText : Color.monduoPrimaryText
                            )
                        if !entry.quantity.isEmpty {
                            Text(entry.quantity)
                                .font(.subheadline)
                                .foregroundStyle(Color.monduoSecondaryText)
                        }
                    }
                    Spacer()
                    MemberAvatar(member: entry.addedBy)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                [entry.name, entry.quantity, String(localized: "ekleyen \(entry.addedBy.name)")]
                    .filter { !$0.isEmpty }.joined(separator: ", ")
            )
            .accessibilityValue(entry.isInCart ? "Sepette" : "Alınacak")
            .sensoryFeedback(.selection, trigger: entry.isInCart)
            .swipeActions { actions }
            .contextMenu { actions }
            .sheet(isPresented: $isEditing) { ListItemEditor(entry: entry) }
        }

        @ViewBuilder
        private var actions: some View {
            Button("Sil", systemImage: "trash", role: .destructive) {
                withAnimation { store.remove(entry) }
            }
            Button("Düzenle", systemImage: "pencil") { isEditing = true }
                .tint(Color.monduoAccentText)
        }
    }

    private struct ListItemEditor: View {
        @Environment(HouseholdStore.self) private var store
        let entry: ShoppingEntry
        @State private var name: String
        @State private var quantity: String
        @State private var category: String

        init(entry: ShoppingEntry) {
            self.entry = entry
            _name = State(initialValue: entry.name)
            _quantity = State(initialValue: entry.quantity)
            _category = State(initialValue: entry.category)
        }

        var body: some View {
            EditorSheet(
                title: String(localized: "Ürünü düzenle"),
                canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty,
                save: {
                    store.update(entry, name: name, quantity: quantity, category: category)
                }
            ) {
                Section {
                    TextField("Ürün", text: $name).textInput(.sentence)
                    TextField("Miktar (ör. 2 litre)", text: $quantity)
                    Picker("Reyon", selection: $category) {
                        ForEach(
                            ([entry.category] + Aisle.allCases.map(\.title)).uniqued(), id: \.self
                        ) {
                            Text($0)
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
#endif
