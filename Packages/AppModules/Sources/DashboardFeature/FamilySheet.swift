#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// The household, its members and app settings.
    struct FamilySheet: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(\.dismiss) private var dismiss
        @State private var isInvitePresented = false

        var body: some View {
            NavigationStack {
                List {
                    Group {
                        Section {
                            LabeledContent("Ev adı", value: store.householdName)
                        }

                        Section {
                            ForEach(store.members) { member in
                                HStack(spacing: 12) {
                                    MemberAvatar(member: member)
                                    Text(member == store.me ? "\(member.name) (siz)" : member.name)
                                    Spacer()
                                    Text(member.role)
                                        .foregroundStyle(Color.monduoSecondaryText)
                                }
                            }
                            Button("Üye davet et", systemImage: "person.badge.plus") {
                                isInvitePresented = true
                            }
                            .monduoAction()
                        } header: {
                            Text("Üyeler")
                        } footer: {
                            Text(
                                "Ortak liste, stok ve ortak harcamalar tüm üyelerle paylaşılır. Kişisel harcamalar paylaşılmaz."
                            )
                        }

                        Section {
                            Toggle(isOn: Bindable(store).hidesAmounts) {
                                Label("Tutarları gizle", systemImage: "eye.slash")
                            }
                        } footer: {
                            Text(
                                "Bütçe ve harcama tutarları gizlenir. Telefon aile içinde ortak kullanılıyorsa ya da başkalarının yanındaysanız işe yarar."
                            )
                        }

                        Section("Uygulama") {
                            NavigationLink {
                                CategoriesView()
                            } label: {
                                Label("Bütçe ve kategoriler", systemImage: "slider.horizontal.3")
                            }
                        }
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle("Aile")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }
                    }
                }
                .sheet(isPresented: $isInvitePresented) {
                    InviteSheet()
                        .presentationDetents([.medium])
                }
            }
        }
    }

    private struct InviteSheet: View {
        @Environment(\.dismiss) private var dismiss
        private let code = "482 913"

        var body: some View {
            NavigationStack {
                VStack(spacing: 20) {
                    Text("Bu kodu eve katılacak kişiyle paylaşın.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color.monduoSecondaryText)
                    Text(code)
                        .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                        .textSelection(.enabled)
                        .accessibilityLabel("Davet kodu \(code)")
                    Text("72 saat geçerli · tek kullanımlık")
                        .font(.footnote)
                        .foregroundStyle(Color.monduoSecondaryText)
                    Text("Örnek kod; henüz kimse bu kodla katılamaz.")
                        .font(.footnote)
                        .foregroundStyle(Color.monduoSecondaryText)
                }
                .padding()
                .navigationTitle("Üye davet et")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
            }
        }
    }
#endif
