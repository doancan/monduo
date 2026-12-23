#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// One belonging: where it is, its warranty, purchase and documents.
    struct BelongingDetailView: View {
        let item: Belonging
        @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 88

        var body: some View {
            List {
                Group {
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: item.symbol)
                                .font(.largeTitle)
                                .imageScale(.large)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: heroSize, height: heroSize)
                                .background(
                                    Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 22)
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
                                Calendar.current.dateComponents([.day], from: .now, to: ends).day
                                ?? 0
                            LabeledContent("Kalan") {
                                if days <= 31 {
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
                    }

                    Section("Satın alma") {
                        LabeledContent(
                            "Tarih",
                            value: item.purchased.formatted(date: .abbreviated, time: .omitted))
                        if item.price > 0 {
                            LabeledContent("Fiyat", value: item.price.lira)
                        }
                        LabeledContent("Mağaza", value: item.store)
                    }

                    if let maintenance = item.maintenance {
                        Section("Bakım") {
                            Label(maintenance, systemImage: "wrench.adjustable")
                        }
                    }

                    Section("Belgeler") {
                        if item.documents.isEmpty {
                            Text("Belge yok")
                                .foregroundStyle(Color.monduoSecondaryText)
                        } else {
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
        }
    }
#endif
