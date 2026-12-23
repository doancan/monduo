#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Turning reminders on asks for permission at that moment, not at launch.
    private struct ReminderSection: View {
        @AppStorage(PaymentReminders.settingKey) private var isOn = false
        @State private var isDenied = false
        @Environment(\.openURL) private var openURL

        var body: some View {
            Section {
                Toggle("Ödeme günlerini hatırlat", isOn: $isOn)
                    .onChange(of: isOn) { _, wantsReminders in
                        // Also runs when a refusal switches it back off; the hint has to stay then.
                        guard wantsReminders else { return }
                        isDenied = false
                        Task {
                            guard await !PaymentReminders.requestPermission() else { return }
                            isOn = false
                            isDenied = true
                        }
                    }
                if isDenied {
                    Button("Bildirimlere Ayarlar'dan izin verin") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .monduoAction()
                }
            } header: {
                Text("Hatırlatmalar")
            } footer: {
                Text(
                    "Fatura, abonelik ve ekstreler bir gün, biten garantiler bir hafta önce hatırlatılır. Hatırlatmalar yalnızca bu telefonda kurulur."
                )
            }
        }
    }

    /// Every finance setting in one place, with smart defaults; advanced methods are folded away.
    struct PlanList: View {
        @Environment(HouseholdStore.self) private var store
        @State private var showsAdvanced = false
        @State private var isIncomePresented = false
        @State private var isBudgetPresented = false
        @State private var editingIncome: IncomeSource?

        var body: some View {
            @Bindable var store = store
            List {
                Group {
                    Section {
                        ForEach($store.incomes) { $income in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    MemberAvatar(member: income.member)
                                    Text("\(income.member.name) · \(income.title)")
                                    Spacer()
                                    Text(income.amount.lira)
                                        .monospacedDigit()
                                        .moneyPrivacy(store.hidesAmounts)
                                }
                                .contentShape(.rect)
                                .onTapGesture { editingIncome = income }
                                .accessibilityAddTraits(.isButton)
                                Stepper(value: $income.day, in: 1...31) {
                                    // "Her ay 15. gün": avoids generating the Turkish suffix after a number.
                                    Text("Her ay \(income.day). gün")
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        Button("Gelir ekle", systemImage: "plus") { isIncomePresented = true }
                            .monduoAction()
                    } header: {
                        Text("Gelirler ve maaş günleri")
                    } footer: {
                        Text(
                            "Dönem en yakın maaş gününde biter. Hafta sonuna denk gelirse önceki iş günü esas alınır."
                        )
                    }

                    Section {
                        AmountRow(String(localized: "Aylık bütçe"), value: store.monthlyBudget.lira)
                        AmountRow(
                            String(localized: "Hesaplardaki para"), value: store.cashOnHand.lira)
                        Button("Bütçeyi ayarla", systemImage: "slider.horizontal.3") {
                            isBudgetPresented = true
                        }
                        .monduoAction()
                        // The other methods are designed but change nothing yet.
                        if store.isSample {
                            Picker("Yöntem", selection: $store.budgetMethod) {
                                ForEach(
                                    showsAdvanced ? BudgetMethod.allCases : [.payday, .monthly],
                                    id: \.self
                                ) {
                                    Text($0.localizedTitle)
                                }
                            }
                            Toggle("Gelişmiş yöntemleri göster", isOn: $showsAdvanced.animation())
                        }
                    } header: {
                        Text("Bütçe")
                    } footer: {
                        if store.isSample { Text(store.budgetMethod.explanation) }
                    }

                    Section {
                        Picker("Ortak giderler", selection: $store.splitRule) {
                            ForEach(SplitRule.allCases, id: \.self) { Text($0.localizedTitle) }
                        }
                        ForEach(store.adults) { member in
                            LabeledContent(
                                member.name,
                                value: (store.share(of: member)).formatted(
                                    .percent.precision(.fractionLength(0))))
                        }
                    } header: {
                        Text("Bölüşüm")
                    } footer: {
                        Text("Hesaplaşma bu orana göre yapılır.")
                    }

                    Section {
                        NavigationLink("Kategoriler ve limitler") { CategoriesView() }
                        HStack(spacing: 8) {
                            ForEach(store.quickAmounts, id: \.self) { amount in
                                Text(
                                    amount.formatted(
                                        .currency(code: "TRY").precision(.fractionLength(0)))
                                )
                                .font(.subheadline)
                                .monospacedDigit()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.12), in: .capsule)
                            }
                        }
                        Stepper(value: $store.safetyBuffer, in: 0...10_000, step: 250) {
                            AmountRow(String(localized: "Tampon"), value: store.safetyBuffer.lira)
                        }
                    } header: {
                        Text("Kategoriler, hızlı tutarlar ve tampon")
                    } footer: {
                        Text(
                            "Hızlı tutarlar Hızlı ekle'de tek dokunuşla girilir. Tampon, maaştan önce sıfıra inmemek için güvenle harcanabilir tutardan ayrılır."
                        )
                    }

                    if !store.isSample { ReminderSection() }
                    // The finer choices are designed but not sent yet.
                    if store.isSample {
                        Section {
                            Toggle("Eşim harcama ekleyince", isOn: $store.notifyOnPartnerExpense)
                            Toggle("Çocuklar harcama ekleyince", isOn: $store.notifyOnChildExpense)
                            Toggle("Kategori limitinin %80'i ve aşımı", isOn: $store.notifyOnLimit)
                            Toggle("Ödeme ve ekstre günü", isOn: $store.notifyOnPaymentDue)
                        } header: {
                            Text("Bildirimlerim")
                        } footer: {
                            Text(
                                "Bu ayarlar yalnızca sizin içindir; her üye kendi bildirimlerini seçer."
                            )
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .listSectionSpacing(.compact)
            .sheet(isPresented: $isIncomePresented) { IncomeEditor(income: nil) }
            .sheet(isPresented: $isBudgetPresented) { BudgetEditor() }
            .sheet(item: $editingIncome) { IncomeEditor(income: $0) }
        }
    }
#endif
