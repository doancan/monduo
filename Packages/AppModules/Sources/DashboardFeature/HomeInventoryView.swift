#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// "Ev": consumables you count (stock) and things you keep (belongings), one segmented switch.
    struct HomeInventoryView: View {
        enum Mode: String, CaseIterable {
            case stock = "Stok"
            case belongings = "Eşyalar"
        }

        @Environment(HouseholdStore.self) private var store
        /// Owned by the tabs, so that another screen can open the belongings.
        @Binding var mode: Mode
        @State private var path: [Belonging] = []
        @State private var query = ""
        @State private var isAddPresented = false
        @State private var editing: StockItem?

        var body: some View {
            NavigationStack(path: $path) {
                List {
                    Group {
                        Section {
                            Picker("Görünüm", selection: $mode) {
                                ForEach(Mode.allCases, id: \.self) { Text($0.localizedTitle) }
                            }
                            .contentSwitcherStyle()
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        }

                        if query.isEmpty,
                            mode == .stock ? !store.stock.isEmpty : !store.belongings.isEmpty
                        {
                            Section {
                                Button {
                                    isAddPresented = true
                                } label: {
                                    Label(
                                        mode == .stock ? "Stok ürünü ekle" : "Eşya ekle",
                                        systemImage: "plus.circle.fill")
                                }
                                .monduoAction()
                            }
                        }

                        switch mode {
                        case .stock: stockSections
                        case .belongings: belongingSections
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .listSectionSpacing(.compact)
                .navigationTitle("Ev")
                .toolbar {
                    if mode == .stock {
                        QuickAddToolbarItem(store: store, kind: .stock)
                    } else {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Eşya ekle", systemImage: "plus") { isAddPresented = true }
                                .buttonStyle(.glassProminent)
                                .tint(Color.monduoAccent)
                        }
                    }
                }
                .sheet(isPresented: $isAddPresented) {
                    switch mode {
                    case .stock: StockEditor(item: nil)
                    case .belongings: BelongingEditor(item: nil)
                    }
                }
                .sheet(item: $editing) { StockEditor(item: $0) }
                .searchable(
                    text: $query, prompt: mode == .stock ? "Stokta ara" : "Eşya ya da konum ara"
                )
                .navigationDestination(for: Belonging.self) { BelongingDetailView(item: $0) }
            }
        }

        private func matches(_ text: String) -> Bool {
            text.matchesSearch(query)
        }

        @ViewBuilder
        private var stockSections: some View {
            let items = store.stock.filter { matches($0.name) || matches($0.place) }
            let places = Array(Set(items.map(\.place))).sorted {
                $0.localizedStandardCompare($1) == .orderedAscending
            }
            if store.stock.isEmpty {
                EmptyHomeSection(
                    title: String(localized: "Henüz stok yok"), symbol: "shippingbox",
                    message:
                        String(
                            localized:
                                "Evde bitmesini istemediğiniz ürünleri ekleyin; azalınca Bugün ekranında görünür."
                        ),
                    action: String(localized: "Stok ürünü ekle")
                ) { isAddPresented = true }
            } else if items.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            ForEach(places, id: \.self) { place in
                Section(place.isEmpty ? String(localized: "Yeri belirtilmemiş") : place) {
                    ForEach(items.filter { $0.place == place }) { item in
                        StockRow(item: item) { editing = item }
                    }
                }
            }
        }

        @ViewBuilder
        private var belongingSections: some View {
            let items = store.belongings.filter {
                matches($0.name) || $0.path.contains(where: matches)
            }
            let rooms = Array(Set(items.map(\.room))).sorted {
                $0.localizedStandardCompare($1) == .orderedAscending
            }
            if store.belongings.isEmpty {
                EmptyHomeSection(
                    title: String(localized: "Henüz eşya yok"), symbol: "key",
                    message: String(
                        localized:
                            "Nereye koyduğunuzu unuttuğunuz eşyaları ve garantilerini kaydedin."),
                    action: String(localized: "Eşya ekle")
                ) { isAddPresented = true }
            } else if items.isEmpty {
                ContentUnavailableView.search(text: query)
            }
            ForEach(rooms, id: \.self) { room in
                Section(room) {
                    ForEach(items.filter { $0.room == room }) { item in
                        NavigationLink(value: item) {
                            HStack(spacing: 12) {
                                IconBadge(symbol: item.symbol, tint: .monduoAccentText)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                    // The room is the section header; show only where inside it.
                                    if item.path.count > 1 {
                                        Text(item.path.dropFirst().joined(separator: " › "))
                                            .font(.subheadline)
                                            .foregroundStyle(Color.monduoSecondaryText)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// What an empty list is for, and the way to fill it.
    private struct EmptyHomeSection: View {
        let title: String
        let symbol: String
        let message: String
        let action: String
        let add: () -> Void

        var body: some View {
            ContentUnavailableView {
                Label(title, systemImage: symbol)
            } description: {
                Text(message)
            } actions: {
                Button(action: add) {
                    Text(action).prominentButtonLabel()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    /// Whether something that runs low is on the shopping list, or can be put there.
    struct ListStatusIcon: View {
        let isOnList: Bool

        var body: some View {
            Label(
                isOnList ? "Listede" : "Listeye ekle",
                systemImage: isOnList ? "checkmark.circle.fill" : "cart.badge.plus"
            )
            .labelStyle(.iconOnly)
            .font(.title3)
            .foregroundStyle(isOnList ? Color.monduoSecondaryText : Color.monduoAccentText)
            .frame(minWidth: 44, minHeight: 44)
        }
    }

    private struct StockRow: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dynamicTypeSize) private var typeSize
        let item: StockItem
        let edit: () -> Void

        /// Bold and in the warning colour, next to or below the amount.
        private struct LowStyle: ViewModifier {
            func body(content: Content) -> some View {
                content.fontWeight(.semibold).foregroundStyle(Color.monduoWarning)
            }
        }

        private var isRunningLow: Bool { item.isLow && item.quantity > 0 }

        private var amount: some View {
            Text(
                item.quantity == 0
                    ? String(localized: "Bitti") : String.counted(item.quantity, unit: item.unit)
            )
            .monospacedDigit()
            .fontWeight(item.quantity == 0 ? .semibold : nil)
            .foregroundStyle(
                item.quantity == 0 ? Color.monduoWarning : Color.monduoSecondaryText)
        }

        private var quantity: Binding<Int> {
            Binding(
                get: { item.quantity },
                set: { newValue in
                    withAnimation(.snappy) { store.adjust(item, by: newValue - item.quantity) }
                })
        }

        var body: some View {
            // Side by side normally; stacked at accessibility sizes so the name never breaks mid-word.
            let layout =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Button(action: edit) {
                    HStack(spacing: 12) {
                        IconBadge(
                            symbol: item.symbol,
                            tint: item.isLow ? Color.monduoWarning : .monduoAccentText)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 4) {
                                    amount
                                    if isRunningLow { Text("· Azaldı").modifier(LowStyle()) }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    amount
                                    if isRunningLow { Text("Azaldı").modifier(LowStyle()) }
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(Color.monduoSecondaryText)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Düzenler")
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                if item.isLow {
                    let onList = store.isOnList(item)
                    Button {
                        withAnimation { store.addToList(item) }
                    } label: {
                        ListStatusIcon(isOnList: onList)
                    }
                    .buttonStyle(.borderless)
                    .disabled(onList)
                    .accessibilityLabel(
                        onList ? "\(item.name), listede" : "\(item.name) listeye ekle"
                    )
                    .sensoryFeedback(.success, trigger: onList)
                }
                Stepper(value: quantity, in: 0...999) {
                    Text("\(item.name) miktarı")
                }
                .labelsHidden()
                .accessibilityValue(String.counted(item.quantity, unit: item.unit))
                .sensoryFeedback(.selection, trigger: item.quantity)
            }
        }
    }
#endif
