#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// One belonging: where it is, its warranty, purchase and documents.
    struct BelongingDetailView: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss
        private let initial: Belonging
        @State private var isEditing = false
        @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 88

        init(item: Belonging) {
            initial = item
        }

        /// The current version: it may be edited here or by somebody else.
        private var item: Belonging {
            store.belongings.first { $0.id == initial.id } ?? initial
        }

        var body: some View {
            List {
                Group {
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: item.symbol)
                                .font(.largeTitle)
                                .imageScale(.large)
                                .foregroundStyle(Color.monduoAccentText)
                                .frame(width: heroSize, height: heroSize)
                                .background(
                                    Color.monduoAccentText.opacity(0.12),
                                    in: .rect(cornerRadius: 22)
                                )
                                .accessibilityHidden(true)
                            Text(item.name)
                                .font(.title2.weight(.semibold))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                    }

                    Section("Nerede") {
                        ForEach(Array(item.path.enumerated()), id: \.offset) { index, step in
                            Label(
                                step,
                                systemImage: index == item.path.count - 1
                                    ? "mappin.circle.fill" : "arrow.turn.down.right"
                            )
                            .foregroundStyle(
                                index == item.path.count - 1
                                    ? Color.monduoPrimaryText : Color.monduoSecondaryText
                            )
                            .padding(.leading, CGFloat(index) * 14)
                        }
                    }

                    if let ends = item.warrantyEnds {
                        Section("Garanti") {
                            LabeledContent(
                                "Bitiş", value: ends.formatted(date: .long, time: .omitted))
                            let days =
                                Calendar.current.dateComponents(
                                    [.day], from: Calendar.current.startOfDay(for: .now), to: ends
                                ).day ?? 0
                            LabeledContent("Kalan") {
                                if days < 0 {
                                    Text("Süresi doldu")
                                        .foregroundStyle(Color.monduoSecondaryText)
                                } else if days <= 31 {
                                    HStack(spacing: 6) {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .accessibilityHidden(true)
                                        Text("\(days) gün · yakında bitiyor")
                                    }
                                    .monospacedDigit()
                                    .foregroundStyle(Color.monduoWarning)
                                } else {
                                    Text("\(days) gün")
                                        .monospacedDigit()
                                        .foregroundStyle(Color.monduoSecondaryText)
                                }
                            }
                        }
                    } else {
                        Section {
                            LabeledContent("Garanti", value: String(localized: "Girilmemiş"))
                        }
                    }

                    if let purchased = item.purchased {
                        Section("Satın alma") {
                            LabeledContent(
                                "Tarih",
                                value: purchased.formatted(date: .abbreviated, time: .omitted))
                            if item.price > 0 {
                                AmountRow(String(localized: "Fiyat"), value: item.price.lira)
                            }
                            if !item.store.isEmpty {
                                LabeledContent("Mağaza", value: item.store)
                            }
                        }
                    }

                    if let maintenance = item.maintenance {
                        Section("Bakım") {
                            Label(maintenance, systemImage: "wrench.adjustable")
                        }
                    }

                    if !item.documents.isEmpty {
                        Section("Belgeler") {
                            ForEach(item.documents, id: \.self) { document in
                                Label(document, systemImage: "doc.text")
                            }
                        }
                    }
                }
                .monduoRow()
            }
            .monduoScreen()
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Düzenle") { isEditing = true }
                }
            }
            .sheet(isPresented: $isEditing) { BelongingEditor(item: item) }
            .onChange(of: store.belongings.contains { $0.id == initial.id }) { _, exists in
                if !exists { dismiss() }
            }
        }
    }
#endif
