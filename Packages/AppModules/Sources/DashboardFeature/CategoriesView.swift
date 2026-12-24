#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Categories with limits; add from suggestions in one tap, edit colour/icon/limit, and delete
    /// without losing spending (records move to "Diğer").
    struct CategoriesView: View {
        @Environment(HouseholdStore.self) private var store
        @State private var editing: BudgetCategory?

        var body: some View {
            List {
                Group {
                    Section {
                        ForEach(store.categories) { category in
                            Button {
                                editing = category
                            } label: {
                                CategoryRow(category: category)
                            }
                            .buttonStyle(.plain)
                        }
                    } footer: {
                        Text(
                            "Çubuktaki ince çizgi, harcama dönem boyunca eşit dağılsaydı bugün nerede olunacağını gösterir. Limitin %80'ine gelince Bugün ekranında görünür. Düzenlemek için dokunun."
                        )
                    }
                    Section {
                        Button("Yeni kategori", systemImage: "plus") {
                            editing = BudgetCategory(
                                name: "", symbol: "house", color: Color(hex: "#2970BD"), spent: 0,
                                limit: 0)
                        }
                        .monduoAction()
                    }
                    if !store.availableSuggestions.isEmpty {
                        Section("Önerilen") {
                            ForEach(store.availableSuggestions, id: \.name) { suggestion in
                                HStack(spacing: 12) {
                                    IconBadge(
                                        symbol: suggestion.symbol,
                                        tint: suggestion.color.legibleInDarkMode)
                                    Text(suggestion.name.localizedIfBuiltIn)
                                    Spacer()
                                    Button {
                                        withAnimation {
                                            store.addCategory(
                                                name: suggestion.name, symbol: suggestion.symbol,
                                                color: suggestion.color)
                                        }
                                    } label: {
                                        Label(
                                            "\(suggestion.name.localizedIfBuiltIn) ekle",
                                            systemImage: "plus.circle.fill"
                                        )
                                        .labelStyle(.iconOnly)
                                        .font(.title2)
                                        .frame(minWidth: 44, minHeight: 44)
                                    }
                                    .buttonStyle(.borderless)
                                    .monduoAction()
                                }
                            }
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle("Kategoriler")
            .sheet(item: $editing) { category in
                CategoryEditor(category: category)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    struct CategoryEditor: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss
        let category: BudgetCategory
        @State private var name = ""
        @State private var limit: Decimal = 0
        @State private var symbol = ""
        @State private var color = Color.monduoAccentText
        @State private var isDeleteConfirming = false

        private var isNew: Bool { category.name.isEmpty }
        private var isNameTaken: Bool { store.isCategoryNameTaken(name, besides: category) }

        private let symbols = [
            "cart", "bolt", "car", "popcorn", "cross.case", "sofa", "graduationcap",
            "figure.and.child.holdinghands", "house", "banknote", "pawprint", "tshirt", "heart",
            "fork.knife", "airplane", "gift",
        ]
        private let colors: [(name: LocalizedStringKey, color: Color)] = [
            ("Yeşil", Color(red: 0.16, green: 0.55, blue: 0.42)),
            ("Mavi", Color(red: 0.16, green: 0.44, blue: 0.74)),
            ("Turuncu", Color(red: 0.78, green: 0.45, blue: 0.12)),
            ("Mor", Color(red: 0.52, green: 0.33, blue: 0.75)),
            ("Kırmızı", Color(red: 0.80, green: 0.25, blue: 0.30)),
            ("Kahverengi", Color(red: 0.50, green: 0.40, blue: 0.30)),
        ]

        var body: some View {
            NavigationStack {
                Form {
                    Group {
                        Section {
                            TextField("Kategori adı", text: $name)
                                .accessibilityLabel("Kategori adı").textInput(.sentence)
                        } header: {
                            Text("Ad")
                        } footer: {
                            if isNameTaken {
                                Label(
                                    "Bu adda bir kategori zaten var.",
                                    systemImage: "exclamationmark.triangle.fill"
                                )
                                .foregroundStyle(Color.monduoWarning)
                            }
                        }
                        Section("Aylık limit") {
                            TextField(
                                "Limit", value: $limit,
                                format: .lira(fractionDigits: 0)
                            )
                            .accessibilityLabel("Aylık limit")
                            .keyboardType(.numberPad)
                            .monospacedDigit()
                        }
                        Section("Simge") {
                            LazyVGrid(
                                columns: Array(repeating: GridItem(.flexible()), count: 6),
                                spacing: 12
                            ) {
                                ForEach(symbols, id: \.self) { name in
                                    Button {
                                        symbol = name
                                    } label: {
                                        Image(systemName: name)
                                            .frame(width: 44, height: 44)
                                            .background(
                                                symbol == name ? color.opacity(0.2) : Color.clear,
                                                in: .rect(cornerRadius: 10)
                                            )
                                            .foregroundStyle(
                                                symbol == name
                                                    ? color.legibleInDarkMode : .secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(PickerNames.symbol(name))
                                    .accessibilityAddTraits(symbol == name ? .isSelected : [])
                                }
                            }
                        }
                        Section("Renk") {
                            HStack {
                                ForEach(Array(colors.enumerated()), id: \.offset) { _, choice in
                                    let option = choice.color
                                    Button {
                                        color = option
                                    } label: {
                                        Circle().fill(option)
                                            .frame(width: 32, height: 32)
                                            .overlay {
                                                if option.hex == color.hex {
                                                    Image(systemName: "checkmark").foregroundStyle(
                                                        .white)
                                                }
                                            }
                                            .frame(maxWidth: .infinity, minHeight: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(choice.name)
                                    .accessibilityAddTraits(
                                        option.hex == color.hex ? .isSelected : [])
                                }
                            }
                        }
                        if !isNew {
                            Section {
                                Button("Kategoriyi sil", role: .destructive) {
                                    isDeleteConfirming = true
                                }
                                .monduoAction(role: .destructive)
                                .confirmationDialog(
                                    "\(category.name.localizedIfBuiltIn) silinsin mi?",
                                    isPresented: $isDeleteConfirming,
                                    titleVisibility: .visible
                                ) {
                                    Button("Sil", role: .destructive) {
                                        store.deleteCategory(category)
                                        dismiss()
                                    }
                                } message: {
                                    Text(
                                        "Bu kategorideki \(store.expenseCount(in: category)) harcama silinmez, “Diğer” kategorisine taşınır."
                                    )
                                }
                            }
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle(
                    isNew
                        ? String(localized: "Yeni kategori") : category.name.localizedIfBuiltIn
                )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Vazgeç", role: .cancel) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            store.update(
                                category,
                                name: name == category.name.localizedIfBuiltIn
                                    ? category.name : name,
                                symbol: symbol, color: color,
                                limit: max(0, limit))
                            dismiss()
                        } label: {
                            Text("Kaydet").prominentButtonLabel()
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(name.fitted(40).isEmpty || isNameTaken)
                    }
                }
                // As in the other forms, a stray swipe must not throw away what was typed.
                .interactiveDismissDisabled()
                .onAppear {
                    name = category.name.localizedIfBuiltIn
                    limit = category.limit
                    symbol = category.symbol
                    color = category.color
                }
            }
        }
    }
#endif
