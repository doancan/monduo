#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// The frame every add and edit form shares: cancel, save, and delete for an existing record.
    struct EditorSheet<Fields: View>: View {
        let title: String
        var saveTitle: LocalizedStringKey = "Kaydet"
        let canSave: Bool
        let save: () -> Void
        /// Present for an existing record only.
        var delete: (() -> Void)?
        /// What else goes with the record.
        var deleteMessage: LocalizedStringKey?
        /// What has to be filled in before saving, shown while that is missing.
        var requirement: LocalizedStringKey?
        @ViewBuilder let fields: Fields
        @Environment(\.dismiss) private var dismiss
        @State private var isDeleteConfirming = false

        var body: some View {
            NavigationStack {
                Form {
                    Group {
                        fields
                        if let requirement, !canSave {
                            Section {
                            } footer: {
                                Text(requirement)
                            }
                        }
                        if let delete {
                            Section {
                                Button("Sil", systemImage: "trash", role: .destructive) {
                                    isDeleteConfirming = true
                                }
                                .monduoAction(role: .destructive)
                                .confirmationDialog(
                                    "Silinsin mi?", isPresented: $isDeleteConfirming,
                                    titleVisibility: .visible
                                ) {
                                    Button("Sil", role: .destructive) {
                                        delete()
                                        dismiss()
                                    }
                                } message: {
                                    if let deleteMessage { Text(deleteMessage) }
                                }
                            }
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Vazgeç", role: .cancel) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            save()
                            dismiss()
                        } label: {
                            Text(saveTitle).prominentButtonLabel()
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(!canSave)
                    }
                }
            }
            // A stray swipe must not throw away what was typed; cancelling is one tap.
            .interactiveDismissDisabled()
        }
    }

    /// An amount in lira, empty instead of zero.
    struct AmountField: View {
        let title: String
        @Binding var amount: Decimal?

        init(_ title: String, amount: Binding<Decimal?>) {
            self.title = title
            _amount = amount
        }

        var body: some View {
            LabeledContent(title) {
                TextField("₺0", value: $amount, format: .lira)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
            }
        }
    }

    /// One row of tappable symbols.
    struct SymbolPicker: View {
        let symbols: [String]
        @Binding var selection: String

        var body: some View {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 8) {
                ForEach(symbols, id: \.self) { name in
                    let isOn = selection == name
                    Button {
                        selection = name
                    } label: {
                        Image(systemName: name)
                            .frame(width: 44, height: 44)
                            .background(
                                isOn ? Color.monduoAccentText.opacity(0.2) : Color.clear,
                                in: .rect(cornerRadius: 10)
                            )
                            .foregroundStyle(
                                isOn ? Color.monduoAccentText : Color.monduoSecondaryText)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(PickerNames.symbol(name))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    // MARK: - Home

    struct StockEditor: View {
        @Environment(HouseholdStore.self) private var store
        let item: StockItem?
        @State private var name = ""
        @State private var quantity = 1
        @State private var unit = "adet"
        @State private var minimum = 0
        @State private var place = String(localized: "Mutfak")
        @State private var symbol = "shippingbox"

        private static let units = ["adet", "paket", "kutu", "şişe", "litre", "kg", "rulo"]
        private static let symbols = [
            "shippingbox", "waterbottle", "cup.and.saucer", "drop", "washer", "scroll", "mouth",
            "trash", "battery.50percent", "flask", "pawprint", "pills",
        ]

        private var units: [String] {
            Self.units.contains(unit) ? Self.units : Self.units + [unit]
        }
        /// The list cannot hold the same thing twice in the same unit.
        private var isDuplicate: Bool {
            store.stock.contains {
                $0.id != item?.id && $0.name == name.fitted(80) && $0.unit == unit
            }
        }

        var body: some View {
            EditorSheet(
                title: item == nil
                    ? String(localized: "Stok ürünü ekle") : String(localized: "Ürünü düzenle"),
                canSave: !name.fitted(80).isEmpty && !isDuplicate, save: save,
                delete: item.map { item in { store.delete(item, from: \.stock) } }
            ) {
                Section {
                    TextField("Ürün adı", text: $name)
                        .accessibilityLabel("Ürün adı")
                        .textInput(.sentence)
                    Stepper(value: $quantity, in: 0...999) {
                        LabeledContent("Evde olan", value: "\(quantity)").monospacedDigit()
                    }
                    Picker("Birim", selection: $unit) {
                        ForEach(units, id: \.self) { Text($0.localizedIfBuiltIn) }
                    }
                    Stepper(value: $minimum, in: 0...999) {
                        LabeledContent("En az", value: "\(minimum)").monospacedDigit()
                    }
                    LabeledContent("Yeri") {
                        TextField("Yeri (ör. Mutfak)", text: $place)
                            .multilineTextAlignment(.trailing)
                            .textInput(.sentence)
                    }
                } footer: {
                    if isDuplicate {
                        Label(
                            "Bu ürün aynı birimle zaten stokta.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(Color.monduoWarning)
                    } else {
                        Text("“En az” değerine inince azalanlarda görünür.")
                    }
                }
                Section("Simge") {
                    SymbolPicker(symbols: Self.symbols, selection: $symbol)
                }
            }
            .onAppear {
                guard let item else { return }
                (name, quantity, unit) = (item.name, item.quantity, item.unit)
                (minimum, place, symbol) = (item.minimum, item.place, item.symbol)
            }
        }

        private func save() {
            // Somebody else may have used some of it while this form was open.
            let current = store.stock.first { $0.id == item?.id }?.quantity ?? 0
            let counted = item.map { max(0, current + quantity - $0.quantity) } ?? quantity
            let edited = StockItem(
                id: item?.id ?? UUID(), name: name.fitted(80), quantity: counted, unit: unit,
                minimum: minimum, place: place.fitted(60), symbol: symbol)
            if item == nil {
                withAnimation { store.addStock(edited) }
            } else {
                store.save(edited, in: \.stock)
            }
        }
    }

    struct BelongingEditor: View {
        @Environment(HouseholdStore.self) private var store
        let item: Belonging?
        @State private var name = ""
        @State private var room = String(localized: "Salon")
        @State private var place = ""
        @State private var symbol = "shippingbox"
        @State private var hasPurchase = false
        @State private var purchased = Date.now
        @State private var price: Decimal?
        @State private var shop = ""
        @State private var hasWarranty = false
        @State private var warrantyEnds =
            Calendar.current.date(byAdding: .year, value: 2, to: .now) ?? .now
        @State private var maintenance = ""

        private static let symbols = [
            "shippingbox", "tv", "refrigerator", "washer", "dishwasher", "oven",
            "air.conditioner.horizontal", "laptopcomputer", "cable.connector", "powerplug",
            "wrench.and.screwdriver", "key", "bicycle", "sofa", "bed.double", "doc.text",
        ]

        var body: some View {
            EditorSheet(
                title: item == nil
                    ? String(localized: "Eşya ekle") : String(localized: "Eşyayı düzenle"),
                canSave: !name.fitted(120).isEmpty && !room.fitted(60).isEmpty, save: save,
                delete: item.map { item in { store.delete(item, from: \.belongings) } },
                requirement: "Kaydetmek için ad ve oda girin."
            ) {
                Section {
                    TextField("Eşya adı", text: $name)
                        .accessibilityLabel("Eşya adı").textInput(.sentence)
                    LabeledContent("Oda") {
                        TextField("Oda", text: $room)
                            .multilineTextAlignment(.trailing).textInput(.sentence)
                    }
                    TextField(
                        "Tam yeri (ör. TV ünitesi › 2. çekmece)", text: $place, axis: .vertical
                    )
                    .accessibilityLabel("Tam yeri")
                    .textInput(.sentence)
                } footer: {
                    Text("Aradığınızda nerede olduğu görünür.")
                }
                Section {
                    Toggle("Satın alma bilgisi", isOn: $hasPurchase.animation())
                    if hasPurchase {
                        DatePicker(
                            "Tarih", selection: $purchased, in: ...Date.now,
                            displayedComponents: .date)
                        AmountField(String(localized: "Fiyat"), amount: $price)
                        TextField("Mağaza", text: $shop)
                            .accessibilityLabel("Mağaza").textInput(.sentence)
                    }
                    Toggle("Garanti", isOn: $hasWarranty.animation())
                    if hasWarranty {
                        DatePicker("Bitiş", selection: $warrantyEnds, displayedComponents: .date)
                    }
                    TextField("Bakım notu (isteğe bağlı)", text: $maintenance, axis: .vertical)
                        .accessibilityLabel("Bakım notu")
                        .textInput(.sentence)
                } footer: {
                    Text("Garantinin bitmesine bir ay kala Bugün ekranında görünür.")
                }
                Section("Simge") {
                    SymbolPicker(symbols: Self.symbols, selection: $symbol)
                }
            }
            .onAppear(perform: fill)
        }

        private func fill() {
            guard let item else { return }
            (name, room, symbol) = (item.name, item.room, item.symbol)
            place = item.path.dropFirst().joined(separator: " › ")
            hasPurchase = item.purchased != nil
            purchased = item.purchased ?? .now
            price = item.price > 0 ? item.price : nil
            shop = item.store
            hasWarranty = item.warrantyEnds != nil
            warrantyEnds = item.warrantyEnds ?? warrantyEnds
            maintenance = item.maintenance ?? ""
        }

        private func save() {
            let note = maintenance.fitted(200)
            let steps = place.fitted(120).components(separatedBy: "›")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            store.save(
                Belonging(
                    id: item?.id ?? UUID(), name: name.fitted(120), symbol: symbol,
                    room: room.fitted(60), path: [room.fitted(60)] + steps,
                    purchased: hasPurchase ? purchased : nil, price: hasPurchase ? price ?? 0 : 0,
                    store: hasPurchase ? shop.fitted(80) : "",
                    warrantyEnds: hasWarranty ? warrantyEnds : nil,
                    documents: item?.documents ?? [], maintenance: note.isEmpty ? nil : note),
                in: \.belongings)
        }
    }

    // MARK: - Money

    struct IncomeEditor: View {
        @Environment(HouseholdStore.self) private var store
        let income: IncomeSource?
        @State private var member: Member?
        @State private var title = String(localized: "Maaş")
        @State private var amount: Decimal?
        @State private var day = 1

        var body: some View {
            EditorSheet(
                title: income == nil
                    ? String(localized: "Gelir ekle") : String(localized: "Geliri düzenle"),
                canSave: (amount ?? 0) > 0 && !title.fitted(80).isEmpty && member != nil,
                save: save,
                delete: income.map { income in { store.delete(income, from: \.incomes) } },
                requirement: "Kaydetmek için ad ve tutar girin."
            ) {
                Section {
                    Picker("Kimin", selection: $member) {
                        ForEach(store.adults) { Text($0.name).tag(Optional($0)) }
                    }
                    LabeledContent("Adı") {
                        TextField("Adı", text: $title)
                            .multilineTextAlignment(.trailing)
                            .textInput(.sentence)
                    }
                    AmountField(String(localized: "Tutar"), amount: $amount)
                    DayOfMonthPicker(day: $day)
                } footer: {
                    Text(
                        "Evdeki herkes görür. Günde ne harcanabileceği bir sonraki gelire göre hesaplanır."
                    )
                }
            }
            .onAppear {
                member = income?.member ?? store.me
                guard let income else { return }
                (title, amount, day) = (income.title, income.amount, income.day)
            }
        }

        private func save() {
            store.save(
                IncomeSource(
                    id: income?.id ?? UUID(), member: member ?? store.me, title: title.fitted(80),
                    amount: amount ?? 0, day: day), in: \.incomes)
        }
    }

    struct StatementEditor: View {
        @Environment(HouseholdStore.self) private var store
        let statement: CardStatement?
        @State private var bank = ""
        @State private var amount: Decimal?
        @State private var due = Date.now
        @State private var paying: CardStatement?
        @Environment(\.dismiss) private var dismiss

        /// The statement as it is now; nil when it is new or paid.
        private var open: CardStatement? { store.statements.first { $0.id == statement?.id } }

        private var isEdited: Bool {
            guard let statement else { return false }
            return bank.fitted(60) != statement.bank || amount != statement.amount
                || due != statement.due
        }

        var body: some View {
            EditorSheet(
                title: statement == nil
                    ? String(localized: "Ekstre ekle") : String(localized: "Ekstreyi düzenle"),
                canSave: (amount ?? 0) > 0 && !bank.fitted(60).isEmpty, save: save,
                delete: statement.map { item in { store.delete(item, from: \.statements) } },
                requirement: "Kaydetmek için banka ve tutar girin."
            ) {
                Section {
                    TextField("Banka ya da kart adı", text: $bank)
                        .accessibilityLabel("Banka ya da kart adı").textInput(.sentence)
                    AmountField(String(localized: "Ekstre tutarı"), amount: $amount)
                    DatePicker("Son ödeme", selection: $due, displayedComponents: .date)
                } footer: {
                    Text("Kart numarası istenmez ve saklanmaz.")
                }
                if let open {
                    Section {
                        Button("Ödendi olarak işaretle", systemImage: "checkmark.circle") {
                            paying = open
                        }
                        .monduoAction()
                        .disabled(isEdited)
                    } footer: {
                        if isEdited { Text("Önce değişiklikleri kaydedin.") }
                    }
                }
            }
            .onAppear {
                guard let statement else { return }
                (bank, amount, due) = (statement.bank, statement.amount, statement.due)
            }
            .sheet(item: $paying) { StatementPaymentSheet(statement: $0) { dismiss() } }
            .onChange(of: open == nil) { _, isGone in if isGone { dismiss() } }
        }

        private func save() {
            var saved = CardStatement(bank: bank.fitted(60), amount: amount ?? 0, due: due)
            if let statement {
                saved.id = statement.id
                // Someone may have paid a part while the form was open.
                if amount == statement.amount, let open { saved.amount = open.amount }
            }
            store.save(saved)
        }
    }

    struct GoalEditor: View {
        @Environment(HouseholdStore.self) private var store
        let goal: SavingsGoal?
        @State private var name = ""
        @State private var target: Decimal?
        @State private var saved: Decimal?
        @State private var added: Decimal?
        @State private var deadline =
            Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
        @State private var symbol = "star"

        private static let symbols = [
            "star", "beach.umbrella", "lifepreserver", "car", "house", "graduationcap", "gift",
            "airplane", "laptopcomputer", "heart",
        ]

        var body: some View {
            EditorSheet(
                title: goal == nil
                    ? String(localized: "Hedef ekle") : String(localized: "Hedefi düzenle"),
                canSave: (target ?? 0) > 0 && !name.fitted(80).isEmpty, save: save,
                delete: goal.map { goal in { store.delete(goal, from: \.goals) } },
                requirement: "Kaydetmek için ad ve hedef tutar girin."
            ) {
                Section {
                    TextField("Hedef adı", text: $name)
                        .accessibilityLabel("Hedef adı").textInput(.sentence)
                    AmountField(String(localized: "Hedef tutar"), amount: $target)
                    AmountField(String(localized: "Biriken"), amount: $saved)
                    if goal != nil {
                        AmountField(String(localized: "Şimdi eklenen"), amount: $added)
                    }
                    DatePicker("Tarih", selection: $deadline, displayedComponents: .date)
                } footer: {
                    Text("Her ay ayrılması gereken tutar güvenle harcanabilir paradan düşülür.")
                }
                Section("Simge") {
                    SymbolPicker(symbols: Self.symbols, selection: $symbol)
                }
            }
            .onAppear {
                guard let goal else { return }
                (name, target, saved) = (goal.name, goal.target, goal.saved)
                (deadline, symbol) = (goal.deadline, goal.symbol)
            }
        }

        private func save() {
            store.save(
                SavingsGoal(
                    id: goal?.id ?? UUID(), name: name.fitted(80), symbol: symbol,
                    saved: max(0, (saved ?? 0) + (added ?? 0)), target: target ?? 0,
                    deadline: deadline), in: \.goals
            )
        }
    }

    /// The number the budget starts from.
    struct BudgetEditor: View {
        @Environment(HouseholdStore.self) private var store
        @State private var opened: Decimal?
        @State private var budget: Decimal?

        var body: some View {
            EditorSheet(title: String(localized: "Bütçeyi ayarla"), canSave: true, save: save) {
                Section {
                    AmountField(String(localized: "Aylık bütçe"), amount: $budget)
                } footer: {
                    Text("Bu ay ortak harcamalara ayırdığınız toplam tutar.")
                }
            }
            .onAppear {
                budget = store.monthlyBudget > 0 ? store.monthlyBudget : nil
                opened = budget
            }
        }

        private func save() {
            // Only when edited: somebody else may have changed it meanwhile.
            if budget != opened { store.monthlyBudget = max(0, budget ?? 0) }
        }
    }
#endif
