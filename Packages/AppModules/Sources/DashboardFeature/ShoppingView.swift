#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Shared list grouped like a store walk. Checked items drop into "Sepette"; "Alışverişi bitir"
    /// closes the loop into stock and budget.
    struct ShoppingView: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        @State private var isFinishPresented = false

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

        var body: some View {
            NavigationStack {
                List {
                    Group {
                        AddItemSection()

                        if store.shopping.isEmpty {
                            SuggestionSections()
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

                        // In the store the list is what matters; ideas can wait below it.
                        if !store.shopping.isEmpty { SuggestionSections() }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                // At the till the list can be long; finishing stays within reach.
                .safeAreaInset(edge: .bottom) {
                    if !inCart.isEmpty {
                        Button {
                            isFinishPresented = true
                        } label: {
                            Text("Alışverişi bitir")
                                .frame(maxWidth: .infinity)
                                .prominentButtonLabel()
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                    }
                }
                .refreshable { await session?.refresh() }
                .navigationTitle("Alışveriş")
                .navigationSubtitle("\(pending.count) ürün · \(store.householdName)")
                .toolbar {
                    QuickAddToolbarItem(store: store, kind: .shopping)
                }
                .sheet(isPresented: $isFinishPresented) {
                    FinishShoppingSheet()
                }
                .animation(.snappy, value: store.shopping)
            }
        }
    }

    /// Takes one item or a whole pasted list and says what became of it.
    private struct AddItemSection: View {
        private struct Confirmation: Equatable {
            let id = UUID()
            let message: String
        }

        @Environment(HouseholdStore.self) private var store
        @State private var line = ""
        @State private var confirmation: Confirmation?
        @FocusState private var isFocused: Bool

        var body: some View {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.monduoAccentText)
                            .accessibilityHidden(true)
                        // Several lines, so that a pasted list keeps its line breaks. Return is
                        // handled whether it arrives as a submit or as a line break.
                        TextField("Ürün ekle (ör. 2 litre süt)", text: $line, axis: .vertical)
                            .textInput(.sentence)
                            .submitLabel(.done)
                            .focused($isFocused)
                            .onSubmit { if !line.isEmpty { add(line) } }
                            .onChange(of: line) { old, new in
                                guard new.contains(where: \.isNewline) else { return }
                                // Return in the middle of a word must not cut it in two.
                                let isReturnKey =
                                    new.count == old.count + 1
                                    && new.filter { !$0.isNewline } == old
                                add(isReturnKey ? old : new)
                            }
                    }
                    if let confirmation {
                        Text(confirmation.message)
                            .font(.subheadline)
                            .foregroundStyle(Color.monduoSecondaryText)
                            .transition(.opacity)
                    }
                }
                .task(id: confirmation) {
                    guard let confirmation else { return }
                    AccessibilityNotification.Announcement(confirmation.message).post()
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                    withAnimation { self.confirmation = nil }
                }
            }
        }

        /// Keeps the keyboard, so a whole list can be typed in one go; Return on an empty field
        /// puts it away.
        private func add(_ typed: String) {
            line = ""
            guard let message = store.addToList(line: typed) else {
                isFocused = false
                return
            }
            withAnimation { confirmation = Confirmation(message: message) }
            isFocused = true
        }
    }

    /// One tap for what the household buys often and for what is running out.
    private struct SuggestionSections: View {
        @Environment(HouseholdStore.self) private var store

        private var usuals: [String] {
            store.usuals.filter { !store.isOnList(named: $0) }
        }
        private var lowStock: [StockItem] { store.lowStock.filter { !store.isOnList($0) } }

        var body: some View {
            if !usuals.isEmpty {
                Section("Sık aldıklarınız") {
                    SuggestionRow {
                        ForEach(usuals, id: \.self) { name in
                            Button {
                                withAnimation { store.addToList(usual: name) }
                            } label: {
                                Label(name, systemImage: "arrow.counterclockwise")
                                    .font(.subheadline)
                            }
                            .accessibilityLabel("\(name) tekrar ekle")
                        }
                    }
                }
            }
            if !lowStock.isEmpty {
                Section("Azalan stoklardan") {
                    SuggestionRow {
                        ForEach(lowStock) { item in
                            Button {
                                withAnimation { store.addToList(item) }
                            } label: {
                                Label(item.name, systemImage: "plus")
                                    .font(.subheadline)
                            }
                        }
                    }
                }
            }
        }
    }

    private struct SuggestionRow<Chips: View>: View {
        @ViewBuilder let chips: Chips

        var body: some View {
            ScrollView(.horizontal) {
                HStack(spacing: 8) { chips }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
            .scrollIndicators(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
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
                            Text(entry.quantity.localizedQuantity)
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
                [
                    entry.name, entry.quantity.localizedQuantity,
                    String(localized: "ekleyen \(entry.addedBy.name)"),
                ]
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
            // The app's tint would hide what it does.
            .tint(.red)
            Button("Düzenle", systemImage: "pencil") { isEditing = true }
                .tint(Color.monduoAccent)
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
                    TextField("Ürün", text: $name)
                        .accessibilityLabel("Ürün").textInput(.sentence)
                    TextField("Miktar (ör. 2 litre)", text: $quantity)
                        .accessibilityLabel("Miktar")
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
