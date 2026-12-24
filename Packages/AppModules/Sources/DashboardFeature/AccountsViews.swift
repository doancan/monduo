#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    extension AccountKind {
        var title: String {
            switch self {
            case .bank: String(localized: "Banka hesabı")
            case .cash: String(localized: "Nakit")
            case .savings: String(localized: "Birikim hesabı")
            }
        }

        var symbol: String {
            switch self {
            case .bank: "building.columns"
            case .cash: "banknote"
            case .savings: "archivebox"
            }
        }
    }

    /// The accounts in the finance summary, with the actions that belong to them.
    struct AccountsSection: View {
        @Environment(HouseholdStore.self) private var store
        @State private var isAddPresented = false
        @State private var isTransferPresented = false

        var body: some View {
            Section {
                ForEach(store.accounts) { account in
                    NavigationLink {
                        AccountDetailView(account: account)
                    } label: {
                        AccountRow(account: account)
                    }
                }
                // Sheets hang on their row: on a section, every row would present them and the
                // first tap would be lost.
                Button("Hesap ekle", systemImage: "plus") { isAddPresented = true }
                    .monduoAction()
                    .sheet(isPresented: $isAddPresented) { AccountEditor(account: nil) }
                if store.accounts.count > 1 {
                    Button("Hesaplar arası transfer", systemImage: "arrow.left.arrow.right") {
                        isTransferPresented = true
                    }
                    .monduoAction()
                    .sheet(isPresented: $isTransferPresented) { TransferEditor(from: nil) }
                }
            } header: {
                Text("Hesaplar")
            } footer: {
                if store.accounts.isEmpty {
                    Text(
                        "Hesabınızdaki parayı girin; harcadıkça bakiye kendiliğinden düşer. Bankanıza bağlanılmaz, IBAN istenmez."
                    )
                }
            }
        }
    }

    struct AccountRow: View {
        @Environment(HouseholdStore.self) private var store
        let account: Account

        var body: some View {
            RowStack {
                IconBadge(symbol: account.kind.symbol, tint: .monduoAccentText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.name)
                    HStack(spacing: 4) {
                        if account.isPersonal {
                            Image(systemName: "lock").accessibilityHidden(true)
                        }
                        Text(
                            account.isPersonal
                                ? String(localized: "Yalnızca siz görürsünüz") : account.kind.title)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.monduoSecondaryText)
                }
                Spacer(minLength: 8)
                Text(account.balance.lira)
                    .monospacedDigit()
                    .wholeAmount()
                    .foregroundStyle(
                        account.balance < 0 ? Color.monduoWarning : Color.monduoPrimaryText
                    )
                    .moneyPrivacy(store.hidesAmounts)
            }
            .accessibilityElement(children: .combine)
        }
    }

    struct AccountDetailView: View {
        @Environment(HouseholdStore.self) private var store
        /// As it was when the screen opened; kept while the screen closes after deleting it.
        let initial: Account
        @State private var isEditPresented = false
        @State private var isBalancePresented = false
        @State private var isTransferPresented = false
        @Environment(\.dismiss) private var dismiss

        init(account: Account) {
            initial = account
        }

        private var account: Account { store.account(initial.id) ?? initial }
        private var isGone: Bool { store.account(initial.id) == nil }

        var body: some View {
            let movements = store.movements(of: account)
            List {
                Group {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(account.kind.title)
                                .font(.subheadline)
                                .foregroundStyle(Color.monduoSecondaryText)
                            Text(account.balance.lira)
                                .font(.largeTitle.weight(.bold))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                                .moneyPrivacy(store.hidesAmounts)
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                        Button("Bakiyeyi düzelt", systemImage: "pencil") {
                            isBalancePresented = true
                        }
                        .monduoAction()
                        if store.accounts.count > 1 {
                            Button("Transfer yap", systemImage: "arrow.left.arrow.right") {
                                isTransferPresented = true
                            }
                            .monduoAction()
                        }
                    } footer: {
                        Text(explanation)
                    }

                    Section {
                        if movements.isEmpty {
                            Text("Bakiye girildiğinden beri hareket yok.")
                                .foregroundStyle(Color.monduoSecondaryText)
                        }
                        ForEach(movements) { movement in
                            AccountMovementRow(movement: movement, accountID: account.id)
                                .swipeActions {
                                    if case .transfer(let transfer) = movement.source {
                                        Button("Sil", systemImage: "trash", role: .destructive) {
                                            withAnimation {
                                                store.deleteWithUndo(transfer)
                                            }
                                        }
                                        // The app's tint would hide what it does.
                                        .tint(.red)
                                    }
                                }
                        }
                    } header: {
                        Text("Hareketler")
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle(account.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Düzenle") { isEditPresented = true }
                }
            }
            .sheet(isPresented: $isEditPresented) { AccountEditor(account: account) }
            // Deleted here or by another member: nothing on this page can be saved any more.
            .onChange(of: isGone && !isEditPresented) { _, isClosing in
                if isClosing { dismiss() }
            }
            .sheet(isPresented: $isBalancePresented) { BalanceEditor(account: account) }
            .sheet(isPresented: $isTransferPresented) { TransferEditor(from: account) }
        }

        private var explanation: String {
            let day = account.openedOn.formatted(.dateTime.day().month(.wide))
            let counted = String(
                localized:
                    "Bakiye \(day) tarihinde girildi. Daha eski tarihli harcamalar onu değiştirmez."
            )
            guard !account.isSpendable else { return counted }
            return counted + " "
                + String(localized: "Bu hesap güvenle harcanabilir tutara girmez.")
        }
    }

    private struct AccountMovementRow: View {
        @Environment(HouseholdStore.self) private var store
        let movement: AccountMovement
        let accountID: Account.ID

        var body: some View {
            RowStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(movement.date.formatted(.dateTime.day().month(.wide)))
                        .font(.subheadline)
                        .foregroundStyle(Color.monduoSecondaryText)
                }
                Spacer(minLength: 8)
                Text((-movement.amount).spentLira)
                    .monospacedDigit()
                    .wholeAmount()
                    .foregroundStyle(
                        movement.amount > 0 ? Color.monduoIncome : Color.monduoPrimaryText
                    )
                    .moneyPrivacy(store.hidesAmounts)
            }
            .accessibilityElement(children: .combine)
        }

        private var title: String {
            switch movement.source {
            case .expense(let expense): return expense.title.localizedIfBuiltIn
            case .statement(let bank): return String(localized: "\(bank) ekstresi")
            case .transfer(let transfer):
                let other = transfer.from == accountID ? transfer.to : transfer.from
                guard let other else { return String(localized: "Transfer · silinen hesap") }
                // Not in the list: somebody else's personal account.
                let name = store.account(other)?.name ?? String(localized: "kişisel hesap")
                return String(localized: "Transfer · \(name)")
            }
        }
    }

    // MARK: - Editors

    struct AccountEditor: View {
        @Environment(HouseholdStore.self) private var store
        let account: Account?
        @State private var name = ""
        @State private var kind = AccountKind.bank
        @State private var balance: Decimal?
        @State private var isPersonal = false

        private var canChooseWhoSees: Bool { account.map(store.canMakePersonal) ?? true }

        var body: some View {
            EditorSheet(
                title: account == nil
                    ? String(localized: "Hesap ekle") : String(localized: "Hesabı düzenle"),
                canSave: !name.fitted(40).isEmpty, save: save,
                delete: account.map { account in { store.delete(account) } },
                deleteMessage:
                    "Bakiyesi toplamdan düşer. Harcamalar silinmez, yalnızca hesapla bağları kalkar.",
                requirement: "Kaydetmek için ad girin."
            ) {
                Section {
                    TextField("Hesap adı (ör. Vadesiz)", text: $name)
                        .accessibilityLabel("Hesap adı").textInput(.sentence)
                    Picker("Tür", selection: $kind) {
                        ForEach(AccountKind.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if account == nil {
                        AmountField(String(localized: "Şu anki bakiye"), amount: $balance)
                    }
                } footer: {
                    Text(
                        kind == .savings
                            ? "Birikim hesabı güvenle harcanabilir tutara girmez. IBAN istenmez ve saklanmaz."
                            : "IBAN ve kart numarası istenmez, saklanmaz.")
                }
                if canChooseWhoSees {
                    Section {
                        Toggle("Yalnızca ben göreyim", isOn: $isPersonal)
                    } footer: {
                        Text(
                            isPersonal
                                ? "Evdeki diğer kişiler bu hesabı görmez; güvenle harcanabilir tutara girmez."
                                : "Evdeki herkes hesabı ve bakiyesini görür.")
                    }
                }
            }
            .onAppear {
                guard let account else { return }
                (name, kind, isPersonal) = (account.name, account.kind, account.isPersonal)
            }
        }

        private func save() {
            if let account {
                store.update(account, name: name, kind: kind, isPersonal: isPersonal)
            } else {
                store.addAccount(
                    name: name, kind: kind, balance: balance ?? 0, isPersonal: isPersonal)
            }
        }
    }

    /// For when the bank app shows something else, e.g. after interest or a forgotten payment.
    struct BalanceEditor: View {
        @Environment(HouseholdStore.self) private var store
        let account: Account
        @State private var balance: Decimal?

        var body: some View {
            EditorSheet(
                title: String(localized: "Bakiyeyi düzelt"), canSave: balance != nil,
                save: { store.setBalance(of: account, to: balance ?? account.balance) }
            ) {
                Section {
                    AmountField(String(localized: "Şu anki bakiye"), amount: $balance)
                } footer: {
                    Text(
                        "Bankanızda şu an görünen tutarı yazın. Bundan sonraki kayıtlar bu tutardan düşülür; aradaki fark harcama sayılmaz."
                    )
                }
            }
            .onAppear { balance = account.balance }
        }
    }

    struct TransferEditor: View {
        @Environment(HouseholdStore.self) private var store
        let from: Account?
        @State private var source: Account.ID?
        @State private var target: Account.ID?
        @State private var amount: Decimal?
        @State private var date = Date.now

        var body: some View {
            EditorSheet(
                title: String(localized: "Transfer"),
                canSave: (amount ?? 0) > 0 && source != nil && target != nil && source != target,
                save: save,
                requirement: "Kaydetmek için tutar girin ve iki farklı hesap seçin."
            ) {
                Section {
                    AmountField(String(localized: "Tutar"), amount: $amount)
                    picker(String(localized: "Çıkan hesap"), selection: $source)
                    picker(String(localized: "Giren hesap"), selection: $target)
                    DatePicker(
                        "Tarih", selection: $date, in: ...Date.now, displayedComponents: .date)
                } footer: {
                    Text(
                        source == target
                            ? "Farklı iki hesap seçin."
                            : "Yalnızca kayıt tutulur, para gönderilmez. Transfer harcama sayılmaz."
                    )
                }
            }
            .onAppear {
                source = from?.id ?? store.accounts.first?.id
                target = store.accounts.first { $0.id != source }?.id
            }
        }

        private func picker(_ title: String, selection: Binding<Account.ID?>) -> some View {
            Picker(title, selection: selection) {
                ForEach(store.accounts) { Text($0.name).tag(Optional($0.id)) }
            }
        }

        private func save() {
            guard let source = store.account(source), let target = store.account(target) else {
                return
            }
            store.transfer(amount ?? 0, from: source, to: target, on: date)
        }
    }

    // MARK: - Paying

    /// Where a payment came from. Without an account it changes no balance: a card is paid with its
    /// statement.
    struct PaymentSourcePicker: View {
        @Environment(HouseholdStore.self) private var store
        let payer: Member?
        @Binding var selection: Account.ID?

        var body: some View {
            Picker("Nereden ödendi?", selection: $selection) {
                ForEach(store.accounts(payableBy: payer)) { account in
                    Label(account.name, systemImage: account.kind.symbol)
                        .tag(Optional(account.id))
                }
                Label("Kredi kartı", systemImage: "creditcard").tag(Account.ID?.none)
            }
            // A picker whose options are labels does not say which one is chosen.
            .accessibilityValue(store.account(selection)?.name ?? String(localized: "Kredi kartı"))
        }
    }

    /// Who else sees an expense.
    struct VisibilityPicker: View {
        let choices: [Visibility]
        @Binding var selection: Visibility

        var body: some View {
            Picker("Görünürlük", selection: $selection) {
                ForEach(choices, id: \.self) { item in
                    Label(item.localizedTitle, systemImage: item.symbol).tag(item)
                }
            }
            .accessibilityValue(selection.localizedTitle)
        }
    }

    /// The account chosen last time, on this phone.
    enum PaymentSource {
        private static let key = "payments.source"
        private static let card = "card"

        static func remember(_ account: Account.ID?) {
            UserDefaults.standard.set(account?.uuidString ?? card, forKey: key)
        }

        /// The first shared account until something else was chosen.
        static func remembered(in store: HouseholdStore) -> Account.ID? {
            let saved = UserDefaults.standard.string(forKey: key)
            guard saved != card else { return nil }
            let payable = store.accounts(payableBy: store.me)
            return payable.first { $0.id.uuidString == saved }?.id
                ?? store.spendableAccounts.first?.id
        }
    }

    extension View {
        /// Asks which account a bill was paid from. Without accounts there is nothing to ask.
        func askingForAccount<Bill>(
            for bill: Binding<Bill?>, pay: @escaping (Bill, Account.ID?) -> Void
        ) -> some View {
            modifier(PaymentQuestion(bill: bill, pay: pay))
        }
    }

    private struct PaymentQuestion<Bill>: ViewModifier {
        @Environment(HouseholdStore.self) private var store
        @Binding var bill: Bill?
        let pay: (Bill, Account.ID?) -> Void

        func body(content: Content) -> some View {
            content.confirmationDialog(
                "Nereden ödendi?",
                isPresented: Binding(get: { bill != nil }, set: { if !$0 { bill = nil } }),
                titleVisibility: .visible, presenting: bill
            ) { bill in
                ForEach(store.accounts(payableBy: store.me)) { account in
                    Button(account.name) { withAnimation { pay(bill, account.id) } }
                }
                Button("Hesap bakiyesi değişmesin") { withAnimation { pay(bill, nil) } }
            }
        }
    }
#endif
