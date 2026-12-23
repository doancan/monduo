#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Every finance setting in one place, with smart defaults; advanced methods are folded away.
    struct PlanList: View {
        @Environment(HouseholdStore.self) private var store
        @State private var showsAdvanced = false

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
                                Stepper(value: $income.day, in: 1...31) {
                                    // "Her ay 15. gün": avoids generating the Turkish suffix after a number.
                                    Text("Her ay \(income.day). gün")
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    } header: {
                        Text("Gelirler ve maaş günleri")
                    } footer: {
                        Text(
                            "Dönem en yakın maaş gününde biter. Hafta sonuna denk gelirse önceki iş günü esas alınır."
                        )
                    }

                    Section {
                        Picker("Yöntem", selection: $store.budgetMethod) {
                            ForEach(
                                showsAdvanced ? BudgetMethod.allCases : [.payday, .monthly],
                                id: \.self
                            ) {
                                Text($0.rawValue)
                            }
                        }
                        LabeledContent("Aylık esnek bütçe", value: store.monthlyBudget.lira)
                            .moneyPrivacy(store.hidesAmounts)
                        Toggle("Gelişmiş yöntemleri göster", isOn: $showsAdvanced.animation())
                    } header: {
                        Text("Bütçe yöntemi")
                    } footer: {
                        Text(store.budgetMethod.explanation)
                    }

                    Section {
                        Picker("Ortak giderler", selection: $store.splitRule) {
                            ForEach(SplitRule.allCases, id: \.self) { Text($0.rawValue) }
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
                            AmountRow("Tampon", value: store.safetyBuffer.lira)
                        }
                    } header: {
                        Text("Kategoriler, hızlı tutarlar ve tampon")
                    } footer: {
                        Text(
                            "Hızlı tutarlar Hızlı ekle'de tek dokunuşla girilir. Tampon, maaştan önce sıfıra inmemek için güvenle harcanabilir tutardan ayrılır."
                        )
                    }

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
                .monduoRow()
            }
            .monduoScreen()
            .listSectionSpacing(.compact)
        }
    }
#endif
