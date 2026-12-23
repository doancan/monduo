#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// Add from a catalogue of common services (search + group chips), or a custom one. Editing an
    /// existing bill opens the same form directly; its history stays as it is.
    struct AddSubscriptionSheet: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss
        private let editing: Subscription?
        @State private var query = ""
        @State private var group: String?
        @State private var selected: ServiceTemplate?
        @State private var name: String
        @State private var amount: Decimal?
        @State private var day: Int
        /// Nil for a bill that comes every month.
        @State private var month: Int?
        @State private var symbol: String

        private static let symbols = [
            "plus.circle", "play.tv", "music.note", "newspaper", "gamecontroller", "wifi",
            "phone", "bolt", "flame", "drop", "house", "car", "graduationcap", "heart", "cart",
            "creditcard", "arrow.triangle.2.circlepath",
        ]

        init(editing: Subscription? = nil) {
            self.editing = editing
            _name = State(initialValue: editing?.name ?? "")
            _amount = State(initialValue: editing?.amount)
            _day = State(
                initialValue: editing?.day ?? Calendar.current.component(.day, from: .now))
            _month = State(initialValue: editing?.month)
            _symbol = State(initialValue: editing?.symbol ?? "plus.circle")
        }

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
        /// Editing goes straight to the details; a new bill first picks a service.
        private var showsDetails: Bool { editing != nil || selected != nil }

        var body: some View {
            NavigationStack {
                Group {
                    if showsDetails {
                        Form {
                            Group {
                                Section {
                                    HStack(spacing: 12) {
                                        IconBadge(symbol: symbol, tint: .monduoAccentText)
                                        TextField("Adı", text: $name)
                                            .font(.headline)
                                            .textInput(.sentence)
                                    }
                                    TextField(
                                        "Tutar", value: $amount, format: .lira
                                    )
                                    .keyboardType(.decimalPad)
                                    .monospacedDigit()
                                    Picker("Tekrar", selection: isYearly) {
                                        Text("Her ay").tag(false)
                                        Text("Yılda bir").tag(true)
                                    }
                                    if let month {
                                        Picker("Ay", selection: $month) {
                                            ForEach(1...12, id: \.self) { number in
                                                Text(Self.monthName(number)).tag(Int?.some(number))
                                            }
                                        }
                                        Stepper(
                                            "\(day) \(Self.monthName(month))", value: $day,
                                            in: 1...31)
                                    } else {
                                        Stepper("Her ay \(day). gün", value: $day, in: 1...31)
                                    }
                                } footer: {
                                    Text(
                                        "Yaklaşan ödemelerde görünür ve güvenle harcanabilir tutardan düşülür."
                                    )
                                }
                                Section("Simge") {
                                    SymbolPicker(symbols: Self.symbols, selection: $symbol)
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
                .navigationTitle(navigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Vazgeç", role: .cancel) { dismiss() }
                    }
                    if showsDetails {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(action: save) {
                                Text(editing == nil ? "Ekle" : "Kaydet").prominentButtonLabel()
                            }
                            .buttonStyle(.glassProminent)
                            .disabled((amount ?? 0) <= 0)
                        }
                    }
                }
            }
        }

        private var isYearly: Binding<Bool> {
            Binding {
                month != nil
            } set: {
                month = $0 ? Calendar.current.component(.month, from: .now) : nil
            }
        }

        private static func monthName(_ number: Int) -> String {
            Calendar.current.standaloneMonthSymbols[number - 1]
        }

        private var navigationTitle: String {
            if editing != nil { return String(localized: "Abonelik düzenle") }
            return selected == nil
                ? String(localized: "Abonelik ekle") : String(localized: "Ayrıntılar")
        }

        private func choose(_ template: ServiceTemplate) {
            withAnimation {
                selected = template
                name = template.name
                symbol = template.symbol
                amount = template.typicalAmount > 0 ? template.typicalAmount : nil
            }
        }

        private func save() {
            guard let amount, amount > 0 else { return }
            if let editing {
                store.update(
                    editing, name: name, amount: amount, day: day, month: month,
                    symbol: symbol)
            } else if let selected {
                let name = name.fitted(80)
                store.save(
                    Subscription(
                        name: name.isEmpty ? selected.name : name, amount: amount, day: day,
                        symbol: symbol, since: .now, month: month), in: \.subscriptions)
            }
            dismiss()
        }
    }
#endif
