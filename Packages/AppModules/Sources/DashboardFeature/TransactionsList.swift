#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Every record the member may see, by day, with filters.
    struct TransactionsList: View {
        @Environment(HouseholdStore.self) private var store
        @State private var scope: Visibility?
        @State private var payer: Member?
        @State private var query = ""
        @State private var editing: Expense?

        private var filtered: [Expense] {
            let key = query.searchKey
            return store.expenses.filter { expense in
                (scope == nil || expense.visibility == scope)
                    && (payer == nil || expense.paidBy == payer)
                    && (query.isEmpty || expense.title.searchKey.contains(key)
                        || expense.category.searchKey.contains(key)
                        || expense.category.localizedIfBuiltIn.searchKey.contains(key))
                    // Someone else's personal records are never shown (ADR-0009).
                    && (expense.visibility != .personal || expense.paidBy == store.me)
            }
        }

        /// A narrowed list gets a total, so what is shown can be checked against the month.
        private var isFiltering: Bool { scope != nil || payer != nil || !query.isEmpty }

        private func days(of expenses: [Expense]) -> [(Date, [Expense])] {
            Dictionary(grouping: expenses) { Calendar.current.startOfDay(for: $0.date) }
                .sorted { $0.key > $1.key }
                .map { ($0.key, $0.value) }
        }

        var body: some View {
            let filtered = filtered
            List {
                Group {
                    Section {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                // First, so it is on screen without scrolling the chips.
                                Menu {
                                    Button("Herkes") { payer = nil }
                                    ForEach(store.adults) { member in
                                        Button(member.name) { payer = member }
                                    }
                                } label: {
                                    Label(
                                        payer?.name ?? String(localized: "Ödeyen"),
                                        systemImage: "person.crop.circle"
                                    )
                                    .font(.subheadline)
                                }
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .tint(payer == nil ? .secondary : Color.monduoAccentText)

                                FilterChip(
                                    title: String(localized: "Tümü"),
                                    isOn: scope == nil && payer == nil
                                ) {
                                    (scope, payer) = (nil, nil)
                                }
                                ForEach(store.visibilities, id: \.self) { visibility in
                                    FilterChip(
                                        title: visibility.localizedTitle, symbol: visibility.symbol,
                                        isOn: scope == visibility
                                    ) {
                                        scope = scope == visibility ? nil : visibility
                                    }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowBackground(Color.clear)
                    }

                    if isFiltering {
                        Section {
                            let summary = store.monthSummary(of: filtered)
                            LabeledContent(
                                "Bu ay · \(summary.count) kayıt", value: summary.total.lira
                            )
                            .monospacedDigit()
                            .moneyPrivacy(store.hidesAmounts)
                        }
                    }

                    if filtered.isEmpty {
                        ContentUnavailableView(
                            "Kayıt yok", systemImage: "tray",
                            description: Text(
                                "Filtreleri değiştirin ya da sağ üstteki + ile harcama ekleyin."))
                    }

                    ForEach(days(of: filtered), id: \.0) { day, expenses in
                        Section {
                            ForEach(expenses) { expense in
                                Button {
                                    editing = expense
                                } label: {
                                    ExpenseRow(expense: expense).contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Düzenler")
                                .swipeActions {
                                    Button("Sil", systemImage: "trash", role: .destructive) {
                                        withAnimation { store.deleteWithUndo(expense) }
                                    }
                                    // The app's tint would hide what it does.
                                    .tint(.red)
                                    if store.canMakePersonal(expense) {
                                        Button("Kişisel yap", systemImage: "lock") {
                                            withAnimation { store.makePersonal(expense) }
                                        }
                                        .tint(.gray)
                                    }
                                }
                            }
                        } header: {
                            RowStack {
                                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                                Spacer()
                                Text(expenses.reduce(Decimal(0)) { $0 + $1.amount }.lira)
                                    .monospacedDigit()
                                    .wholeAmount()
                                    .moneyPrivacy(store.hidesAmounts)
                            }
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .searchable(text: $query, prompt: "İşyeri ya da kategori")
            .sheet(item: $editing) { ExpenseEditor(expense: $0) }
        }
    }

    struct FilterChip: View {
        let title: String
        var symbol: String?
        let isOn: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                Group {
                    if let symbol {
                        Label(title, systemImage: symbol)
                    } else {
                        Text(title)
                    }
                }
                .font(.subheadline.weight(isOn ? .semibold : .regular))
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(isOn ? Color.monduoAccentText : .secondary)
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }
#endif
