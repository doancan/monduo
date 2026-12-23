#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Add from a catalogue of common services (search + group chips), or a custom one.
    struct AddSubscriptionSheet: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss
        @State private var query = ""
        @State private var group: String?
        @State private var selected: ServiceTemplate?
        @State private var name = ""
        @State private var amount: Decimal?
        @State private var day = Calendar.current.component(.day, from: .now)

        private var groups: [String] {
            Array(Set(ServiceTemplate.catalog.map(\.group))).sorted {
                $0.localizedStandardCompare($1) == .orderedAscending
            }
        }
        private var results: [ServiceTemplate] {
            ServiceTemplate.catalog.filter { template in
                (group == nil || template.group == group) && template.name.matchesSearch(query)
                    && !store.subscriptions.contains { $0.name == template.name }
            }
        }

        var body: some View {
            NavigationStack {
                Group {
                    if let selected {
                        Form {
                            Group {
                                Section {
                                    HStack(spacing: 12) {
                                        IconBadge(symbol: selected.symbol, tint: .monduoAccentText)
                                        TextField("Adı", text: $name)
                                            .font(.headline)
                                            .textInput(.sentence)
                                    }
                                    TextField(
                                        "Tutar", value: $amount, format: .currency(code: "TRY")
                                    )
                                    .keyboardType(.decimalPad)
                                    .monospacedDigit()
                                    Stepper("Her ay \(day). gün", value: $day, in: 1...31)
                                } footer: {
                                    Text(
                                        "Yaklaşan ödemelerde görünür ve güvenle harcanabilir tutardan düşülür."
                                    )
                                }
                            }
                            .monduoRow()
                        }
                        .monduoScreen()
                    } else {
                        List {
                            Group {
                                Section {
                                    ScrollView(.horizontal) {
                                        HStack(spacing: 8) {
                                            FilterChip(
                                                title: String(localized: "Tümü"), isOn: group == nil
                                            ) {
                                                group = nil
                                            }
                                            ForEach(groups, id: \.self) { name in
                                                FilterChip(title: name, isOn: group == name) {
                                                    group = group == name ? nil : name
                                                }
                                            }
                                        }
                                    }
                                    .scrollIndicators(.hidden)
                                    .listRowBackground(Color.clear)
                                    .listRowInsets(
                                        EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                }
                                Section {
                                    Button {
                                        choose(
                                            ServiceTemplate(
                                                name: query.isEmpty
                                                    ? String(localized: "Yeni abonelik") : query,
                                                group: String(localized: "Diğer"),
                                                symbol: "plus.circle",
                                                typicalAmount: 0))
                                    } label: {
                                        Label(
                                            query.isEmpty ? "Özel abonelik" : "“\(query)” ekle",
                                            systemImage: "plus.circle.fill")
                                    }
                                    .monduoAction()
                                }
                                Section("Sık kullanılanlar") {
                                    ForEach(results) { template in
                                        Button {
                                            choose(template)
                                        } label: {
                                            HStack(spacing: 12) {
                                                IconBadge(
                                                    symbol: template.symbol, tint: .monduoAccentText
                                                )
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(template.name).foregroundStyle(
                                                        Color.monduoPrimaryText)
                                                    Text(
                                                        "\(template.group) · genelde \(template.typicalAmount.lira)"
                                                    )
                                                    .font(.subheadline)
                                                    .foregroundStyle(Color.monduoSecondaryText)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .monduoRow()
                        }
                        .monduoScreen()
                        .searchable(text: $query, prompt: "Servis ara")
                    }
                }
                .navigationTitle(selected == nil ? "Abonelik ekle" : "Ayrıntılar")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Vazgeç", role: .cancel) { dismiss() }
                    }
                    if selected != nil {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(action: save) { Text("Ekle").prominentButtonLabel() }
                                .buttonStyle(.glassProminent)
                                .disabled((amount ?? 0) <= 0)
                        }
                    }
                }
            }
        }

        private func choose(_ template: ServiceTemplate) {
            withAnimation {
                selected = template
                name = template.name
                amount = template.typicalAmount > 0 ? template.typicalAmount : nil
            }
        }

        private func save() {
            guard let selected, let amount, amount > 0 else { return }
            let name = name.fitted(80)
            store.save(
                Subscription(
                    name: name.isEmpty ? selected.name : name, amount: amount, day: day,
                    symbol: selected.symbol, since: .now), in: \.subscriptions)
            dismiss()
        }
    }
#endif
