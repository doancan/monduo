#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Corrects a recorded expense. New ones are entered in Quick add.
    struct ExpenseEditor: View {
        @Environment(HouseholdStore.self) private var store
        let expense: Expense
        @State private var draft: Expense
        @State private var amount: Decimal?
        @State private var isRefund: Bool

        init(expense: Expense) {
            self.expense = expense
            _draft = State(initialValue: expense)
            _amount = State(initialValue: abs(expense.amount))
            _isRefund = State(initialValue: expense.amount < 0)
        }

        private var isInstalment: Bool { expense.planID != nil }

        var body: some View {
            EditorSheet(
                title: String(localized: "Harcamayı düzenle"), canSave: (amount ?? 0) > 0,
                save: save, delete: { store.deleteWithUndo(expense) },
                deleteMessage: isInstalment
                    ? "Bu alışverişin bütün taksitleri de silinir." : nil,
                requirement: "Kaydetmek için tutar girin."
            ) {
                Section {
                    AmountField(String(localized: "Tutar"), amount: $amount)
                        .disabled(isInstalment)
                    TextField("İşyeri ya da açıklama", text: $draft.title)
                        .accessibilityLabel("İşyeri ya da açıklama")
                    Picker("Kategori", selection: $draft.category) {
                        ForEach(categoryNames, id: \.self) { Text($0.localizedIfBuiltIn).tag($0) }
                    }
                    DatePicker(
                        "Tarih", selection: $draft.date, in: ...max(.now, expense.date),
                        displayedComponents: .date
                    )
                    .disabled(isInstalment)
                } footer: {
                    if isInstalment {
                        Text(
                            "Taksitli alışverişin tutarı ve tarihi değiştirilemez; silip yeniden ekleyin."
                        )
                    }
                }
                Section {
                    if showsAccount {
                        PaymentSourcePicker(payer: draft.paidBy, selection: $draft.accountID)
                    }
                    if !draft.isPersonal {
                        Picker("Ödeyen", selection: $draft.paidBy) {
                            ForEach(payers) { Text($0.name).tag($0) }
                        }
                        .onChange(of: draft.paidBy) { keepPayableAccount() }
                    }
                    VisibilityPicker(choices: visibilities, selection: $draft.visibility)
                    if !isInstalment { Toggle("İade", isOn: $isRefund) }
                } footer: {
                    Text(draft.visibility.explanation)
                }
            }
        }

        /// The current value stays selectable even when it is gone from the household.
        private var categoryNames: [String] {
            (store.categories.map(\.name) + [expense.category]).uniqued()
        }

        private var payers: [Member] { (store.adults + [expense.paidBy]).uniqued() }

        private var visibilities: [Visibility] {
            store.visibilities.filter {
                $0 != .personal || expense.isPersonal || store.canMakePersonal(expense)
            }
        }

        /// Instalments are always on a card, and another member's own account is not known here.
        private var showsAccount: Bool {
            guard !isInstalment else { return false }
            let payable = store.accounts(payableBy: draft.paidBy)
            guard let account = draft.accountID else { return !payable.isEmpty }
            return payable.contains { $0.id == account }
        }

        private func keepPayableAccount() {
            let payable = store.accounts(payableBy: draft.paidBy)
            if !payable.contains(where: { $0.id == draft.accountID }) { draft.accountID = nil }
        }

        private func save() {
            var corrected = draft
            let title = draft.title.fitted(120)
            corrected.title = title.isEmpty ? draft.category : title
            corrected.amount = (amount ?? 0) * (isRefund ? -1 : 1)
            store.updateWithUndo(corrected)
        }
    }
#endif
