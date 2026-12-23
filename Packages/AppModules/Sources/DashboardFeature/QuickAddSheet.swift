#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// One entry point for the three things people log most. Expense is first and remembered;
    /// the amount leads, everything else has a smart default, and the add button sits where the
    /// thumb is (bottom), not in the top corner.
    struct QuickAddSheet: View {
        typealias Kind = QuickAddKind

        /// What most household spending is; selected until another category is chosen.
        private static let usualCategory = "Market"

        @Environment(HouseholdStore.self) private var store
        @Environment(\.dynamicTypeSize) private var typeSize
        @Environment(\.dismiss) private var dismiss
        @State private var kind = Kind.expense
        @State private var name = ""
        @State private var amount: Decimal?
        /// Filled in from an earlier expense, so another one may replace it.
        @State private var suggestedAmount: Decimal?
        @State private var category = usualCategory
        /// Chosen by hand, so a known merchant must not change it.
        @State private var didPickCategory = false
        @State private var merchant = ""
        @State private var payer: Member?
        @State private var visibility = Visibility.household
        @State private var date = Date.now
        @State private var installmentCount = 1
        /// Amounts of this receipt that belong to other categories.
        @State private var parts: [HouseholdStore.ReceiptPart] = []
        @State private var account: Account.ID?
        @State private var isRefund = false
        @State private var cardLast4: String?
        @State private var parsedFromMessage = false
        @State private var messageNotRecognized = false
        @State private var isStockPresented = false
        private enum Field: Hashable { case amount, part(UUID) }
        @FocusState private var focus: Field?

        private var canSave: Bool {
            switch kind {
            case .shopping: !name.trimmingCharacters(in: .whitespaces).isEmpty
            case .expense: (amount ?? 0) > 0 && (!isSplit || rest >= 0)
            case .stock: false
            }
        }

        var body: some View {
            NavigationStack {
                Form {
                    Group {
                        Section {
                            Picker("Tür", selection: $kind) {
                                ForEach(Kind.allCases, id: \.self) { Text($0.localizedTitle) }
                            }
                            .contentSwitcherStyle()
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        }

                        switch kind {
                        case .expense: expenseSections
                        case .shopping:
                            Section {
                                TextField("Ne alınacak? (ör. 2 litre süt)", text: $name)
                                    .textInput(.sentence)
                                    .submitLabel(.done)
                                    .onSubmit { if canSave { save() } }
                            } footer: {
                                Text("Listeye eklenir; evdeki herkes görür.")
                            }
                        case .stock:
                            Section {
                                Button("Yeni ürün", systemImage: "plus") { isStockPresented = true }
                                    .monduoAction()
                            }
                            Section(store.stock.isEmpty ? "" : "Hızlıca düş") {
                                ForEach(store.stock.prefix(6)) { item in
                                    HStack {
                                        Text(item.name)
                                        Spacer()
                                        Text("\(item.quantity) \(item.unit.localizedIfBuiltIn)")
                                            .monospacedDigit()
                                            .foregroundStyle(Color.monduoSecondaryText)
                                        Button("−1") {
                                            withAnimation { store.adjust(item, by: -1) }
                                        }
                                        .buttonStyle(.bordered)
                                        .disabled(item.quantity == 0)
                                        .accessibilityLabel("\(item.name) bir azalt")
                                    }
                                }
                            }
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle("Hızlı ekle")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Vazgeç", role: .cancel) { dismiss() }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if kind != .stock {
                        HStack(spacing: 8) {
                            Button(action: save) {
                                Text(saveTitle)
                                    .frame(maxWidth: .infinity)
                                    .prominentButtonLabel()
                            }
                            .buttonStyle(.glassProminent)
                            .disabled(!canSave)
                            // The number pad has no return key.
                            if focus != nil {
                                Button {
                                    focus = nil
                                } label: {
                                    Label(
                                        "Klavyeyi kapat",
                                        systemImage: "keyboard.chevron.compact.down"
                                    )
                                    .labelStyle(.iconOnly)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                        .controlSize(.large)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                    }
                }
                .onAppear {
                    kind = store.quickAddKind
                    payer = store.me
                    account = PaymentSource.remembered(in: store)
                    if !store.categories.contains(where: { $0.name == category }) {
                        category = store.categories.first?.name ?? "Diğer"
                    }
                    focus = kind == .expense ? .amount : nil
                }
                .interactiveDismissDisabled(amount != nil || !name.isEmpty || !merchant.isEmpty)
                .sheet(isPresented: $isStockPresented) { StockEditor(item: nil) }
            }
        }

        /// The preselected category comes first, so it is visible without scrolling.
        private var sortedCategories: [BudgetCategory] {
            store.categories.filter { $0.name == Self.usualCategory }
                + store.categories.filter { $0.name != Self.usualCategory }
        }

        private var canSplit: Bool { installmentCount == 1 && !isRefund }
        private var isSplit: Bool { canSplit && !parts.isEmpty }
        private var rest: Decimal { parts.reduce(amount ?? 0) { $0 - ($1.amount ?? 0) } }

        /// Every count shops offer, and whatever the bank's message said.
        private var instalmentOptions: [Int] {
            Set(2...12).union(installmentCount > 1 ? [installmentCount] : []).sorted()
        }

        private var saveTitle: String {
            guard kind == .expense, let amount, amount > 0 else { return String(localized: "Ekle") }
            return isRefund
                ? String(localized: "\(amount.lira) iade ekle")
                : String(localized: "\(amount.lira) ekle")
        }

        // MARK: Expense

        @ViewBuilder
        private var expenseSections: some View {
            Section {
                TextField("₺0", value: $amount, format: .lira)
                    .keyboardType(.decimalPad)
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .focused($focus, equals: .amount)
                    .accessibilityLabel("Tutar")
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: 8),
                        count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 8
                ) {
                    ForEach(store.quickAmounts, id: \.self) { preset in
                        Button(
                            preset.formatted(.wholeLira)
                        ) {
                            amount = preset
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .frame(maxWidth: .infinity)
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }

            Section("Kategori") {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(sortedCategories) { item in
                            let isOn = category == item.name
                            Button {
                                category = item.name
                                didPickCategory = true
                            } label: {
                                Label {
                                    // The category's own colour is too light for text.
                                    Text(item.name.localizedIfBuiltIn)
                                        .foregroundStyle(Color.monduoPrimaryText)
                                } icon: {
                                    Image(systemName: item.symbol)
                                }
                                .font(.subheadline.weight(isOn ? .semibold : .regular))
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .tint(isOn ? item.color : .secondary)
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }

            // It decides which balance goes down. Instalments are always on a card.
            if installmentCount == 1, !store.accounts(payableBy: payer).isEmpty {
                Section {
                    PaymentSourcePicker(payer: payer, selection: $account)
                        .onChange(of: payer) {
                            // A personal account pays only for its owner.
                            if !store.accounts(payableBy: payer).contains(where: {
                                $0.id == account
                            }) {
                                account = nil
                            }
                        }
                }
            }

            if canSplit { splitSection }

            if !store.recentMerchants.isEmpty {
                Section("Son harcamalar") {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(store.recentMerchants, id: \.title) { recent in
                                Button {
                                    merchant = recent.title
                                    category = recent.category
                                    // What was typed is the real amount; the old one is a guess.
                                    if amount == nil || amount == suggestedAmount {
                                        amount = recent.amount
                                        suggestedAmount = recent.amount
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(recent.title).font(.subheadline.weight(.medium))
                                        Text(recent.amount.lira).font(.caption).monospacedDigit()
                                            .foregroundStyle(Color.monduoSecondaryText)
                                            .moneyPrivacy(store.hidesAmounts)
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
            }

            Section {
                TextField("İşyeri (isteğe bağlı)", text: $merchant)
                    .onChange(of: merchant) {
                        guard !didPickCategory, let usual = store.usualCategory(for: merchant)
                        else { return }
                        category = usual
                    }
                Picker("Ödeyen", selection: $payer) {
                    ForEach(store.adults) { member in
                        Text(
                            member == store.me
                                ? String(localized: "\(member.name) (ben)") : member.name
                        ).tag(
                            Optional(member))
                    }
                }
                Picker("Görünürlük", selection: $visibility) {
                    ForEach(store.visibilities, id: \.self) { item in
                        Label(item.localizedTitle, systemImage: item.symbol).tag(item)
                    }
                }
                DatePicker("Tarih", selection: $date, in: ...Date.now, displayedComponents: .date)
                Picker("Taksit", selection: $installmentCount) {
                    Text("Tek çekim").tag(1)
                    ForEach(instalmentOptions, id: \.self) { Text("\($0) taksit").tag($0) }
                }
                .disabled(isRefund)
                Toggle("İade", isOn: $isRefund)
            } footer: {
                Text(expenseFooter)
            }

            Section {
                PasteButton(payloadType: String.self) { strings in
                    guard let message = strings.first else { return }
                    Task { @MainActor in apply(message) }
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            } header: {
                Text("Banka mesajından")
            } footer: {
                if messageNotRecognized {
                    Label(
                        "Yapıştırılan metinde harcama tutarı bulunamadı. Doğrulama kodu ve reklam mesajları okunmaz; bankanın harcama mesajını kopyalayın ya da tutarı elle girin.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(Color.monduoWarning)
                } else {
                    Text(
                        parsedFromMessage
                            ? "Mesaj telefonunuzda okundu, hiçbir yere gönderilmedi\(cardLast4.map { ". " + String(localized: "Kart •••• \($0)") } ?? ""). Bilgileri kontrol edip ekleyin."
                            : "Bankanın harcama mesajını kopyalayıp yapıştırın: tutar, işyeri, tarih, kategori ve taksit kendiliğinden dolar."
                    )
                }
            }
        }

        private var splitSection: some View {
            Section {
                ForEach($parts) { $part in
                    HStack {
                        Picker("Kategori", selection: $part.category) {
                            ForEach(store.categories) { item in
                                Text(item.name.localizedIfBuiltIn).tag(item.name)
                            }
                        }
                        .labelsHidden()
                        Spacer(minLength: 8)
                        TextField("₺0", value: $part.amount, format: .lira)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .focused($focus, equals: .part(part.id))
                            .accessibilityLabel("\(part.category.localizedIfBuiltIn) tutarı")
                    }
                }
                .onDelete { parts.remove(atOffsets: $0) }
                Button("Fişi kategorilere böl", systemImage: "square.split.2x1") {
                    let used = Set(parts.map(\.category)).union([category])
                    let next = store.categories.first { !used.contains($0.name) }
                    withAnimation { parts.append(.init(category: next?.name ?? category)) }
                }
                .monduoAction()
            } footer: {
                if isSplit {
                    let name = category.localizedIfBuiltIn
                    if rest >= 0 {
                        Text("\(name) kategorisine kalan: \(rest.lira)")
                    } else {
                        Label(
                            "Parçaların toplamı fişi \((-rest).lira) aşıyor.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(Color.monduoWarning)
                    }
                }
            }
        }

        private var expenseFooter: String {
            var parts = [visibility.explanation]
            if installmentCount > 1, !isRefund, let amount, amount > 0 {
                let first = Installment.shares(of: amount, count: installmentCount)[0].lira
                parts.append(
                    String(
                        localized:
                            "Bu ay bütçeye yalnızca ilk taksit (\(first)) yazılır; kalanı her ay düşer."
                    ))
            }
            if isRefund {
                parts.append(String(localized: "Bu bir iade: ilgili kategoriden düşülür."))
            }
            return parts.joined(separator: " ")
        }

        private func apply(_ message: String) {
            guard let result = BankMessageParser.parse(message) else {
                // Tell the user instead of silently ignoring the paste.
                withAnimation {
                    messageNotRecognized = true
                    parsedFromMessage = false
                }
                return
            }
            withAnimation {
                messageNotRecognized = false
                amount = result.amount
                merchant = result.merchant ?? ""
                if let guessed = result.category,
                    store.categories.contains(where: { $0.name == guessed })
                {
                    category = guessed
                }
                if let parsedDate = result.date { date = min(parsedDate, .now) }
                installmentCount = result.installmentCount ?? 1
                isRefund = result.isRefund
                cardLast4 = result.cardLast4
                // Banks send this message for card payments.
                account = nil
                parsedFromMessage = true
            }
        }

        private func save() {
            switch kind {
            case .shopping:
                store.addToList(line: name)
            case .expense:
                let total = (amount ?? 0) * (isRefund ? -1 : 1)
                let merchant = merchant.fitted(120)
                let title = merchant.isEmpty ? category : merchant
                // A refund comes back in one piece.
                if installmentCount > 1, !isRefund {
                    store.addInstallmentPurchase(
                        title: title, total: total, count: installmentCount,
                        card: cardLast4.map { String(localized: "Kart •••• \($0)") }
                            ?? String(localized: "Kart"), category: category,
                        visibility: visibility, paidBy: payer, date: date)
                } else {
                    if isSplit {
                        store.addSplitExpense(
                            title: title, total: total, category: category, parts: parts,
                            visibility: visibility, paidBy: payer, date: date, from: account)
                    } else {
                        store.addExpense(
                            title: title, amount: total, category: category, visibility: visibility,
                            paidBy: payer, date: date, from: account)
                    }
                    if !store.accounts.isEmpty { PaymentSource.remember(account) }
                }
            case .stock:
                break
            }
            dismiss()
        }
    }
#endif
