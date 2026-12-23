#if os(iOS)
    import Charts
    import Core
    import DesignSystem
    import SwiftUI

    /// One category: this month against its limit, the last six months, and the records behind it.
    struct CategoryDetailView: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss
        let categoryID: BudgetCategory.ID
        @State private var editing: BudgetCategory?
        @State private var editingExpense: Expense?

        private static let recordLimit = 50

        var body: some View {
            // Read again on every change: the category can be edited or deleted from here.
            if let category = store.categories.first(where: { $0.id == categoryID }) {
                content(category)
            } else {
                ContentUnavailableView("Kategori silindi", systemImage: "tray")
                    .monduoScreen()
            }
        }

        private func content(_ category: BudgetCategory) -> some View {
            let months = store.spending(in: category.name)
            let records = store.expenses.lazy
                .filter { $0.category == category.name }.prefix(Self.recordLimit)
            return List {
                Group {
                    Section("Bu ay") { CategoryRow(category: category) }
                    if months.contains(where: { $0.amount != 0 }) {
                        Section {
                            chart(months, color: category.color.legibleInDarkMode)
                        } header: {
                            Text("Son 6 ay")
                        } footer: {
                            Text(average(of: months))
                                .moneyPrivacy(store.hidesAmounts)
                        }
                    }
                    Section("Kayıtlar") {
                        if records.isEmpty {
                            Text("Bu kategoride kayıt yok")
                                .foregroundStyle(Color.monduoSecondaryText)
                        }
                        ForEach(Array(records)) { expense in
                            Button {
                                editingExpense = expense
                            } label: {
                                ExpenseRow(expense: expense, showsDate: true)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Düzenler")
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle(category.name.localizedIfBuiltIn)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Düzenle") { editing = category }
                }
            }
            .sheet(item: $editing) {
                CategoryEditor(category: $0).presentationDetents([.medium, .large])
            }
            .sheet(item: $editingExpense) { ExpenseEditor(expense: $0) }
        }

        private func chart(
            _ months: [HouseholdStore.MonthTotal], color: Color
        ) -> some View {
            Chart(months) { month in
                BarMark(
                    x: .value("Ay", month.id, unit: .month),
                    y: .value("Harcama", month.amount)
                )
                .foregroundStyle(color.opacity(month.id == months.last?.id ? 1 : 0.45))
                .cornerRadius(4)
                .accessibilityLabel(month.id.formatted(.dateTime.month(.wide).year()))
                .accessibilityValue(
                    store.hidesAmounts ? String(localized: "Tutar gizli") : month.amount.lira
                )
                .annotation(position: .top) {
                    Text(NSDecimalNumber(decimal: month.amount).doubleValue.thousandsLabel)
                        .font(.caption2)
                        .foregroundStyle(Color.monduoSecondaryText)
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) {
                    AxisValueLabel(format: .dateTime.month(.abbreviated), centered: true)
                }
            }
            .chartYAxis(.hidden)
            .redrawnOnThemeChange()
            .frame(height: 170)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.vertical, 6)
            .moneyPrivacy(store.hidesAmounts)
        }

        /// Only full months that have spending: the running month and the time before the app was
        /// used would pull the average down.
        private func average(of months: [HouseholdStore.MonthTotal]) -> String {
            let full = months.dropLast().map(\.amount).drop { $0 == 0 }
            guard !full.isEmpty else {
                return String(localized: "Ortalama, ilk tam aydan sonra görünür.")
            }
            let average = full.reduce(0, +) / Decimal(full.count)
            return String(localized: "Tam aylarda ortalama \(average.formatted(.wholeLira))")
        }
    }
#endif
