#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    extension EnvironmentValues {
        /// Privacy, sign-out and account deletion, supplied by the app.
        @Entry var accountSection: AnyView?
    }

    /// The household, its members and app settings.
    struct FamilySheet: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        @Environment(\.accountSection) private var accountSection
        @Environment(\.dismiss) private var dismiss
        @State private var isInvitePresented = false
        @State private var isLeaveConfirming = false
        @State private var name = ""

        var body: some View {
            NavigationStack {
                List {
                    Group {
                        Section {
                            LabeledContent("Ev adı", value: store.householdName)
                            if session != nil {
                                LabeledContent("Adınız") {
                                    TextField("Adınız", text: $name)
                                        .multilineTextAlignment(.trailing)
                                        .textContentType(.givenName)
                                        .submitLabel(.done)
                                        .onSubmit { store.rename(to: name) }
                                }
                            }
                        }

                        Section {
                            ForEach(store.members) { member in
                                MemberRow(member: member)
                            }
                            if session?.canInvite ?? true {
                                Button("Üye davet et", systemImage: "person.badge.plus") {
                                    isInvitePresented = true
                                }
                                .monduoAction()
                            }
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
                            if let session {
                                ShareLink(
                                    item: HouseholdExport { try await session.completeSnapshot() },
                                    preview: SharePreview("Monduo verileri")
                                ) {
                                    Label(
                                        "Verilerimi dışa aktar", systemImage: "square.and.arrow.up")
                                }
                                .monduoAction()
                            }
                        }

                        if let accountSection { accountSection }

                        if let session {
                            Section {
                                Button(
                                    "Evden ayrıl", systemImage: "figure.walk.departure",
                                    role: .destructive
                                ) { isLeaveConfirming = true }
                                .monduoAction(role: .destructive)
                                .confirmationDialog(
                                    "Evden ayrılmak istiyor musunuz?",
                                    isPresented: $isLeaveConfirming, titleVisibility: .visible
                                ) {
                                    Button("Ayrıl", role: .destructive) {
                                        Task { await session.leave() }
                                    }
                                } message: {
                                    Text(
                                        store.members.count > 1
                                            ? "Ortak kayıtlar evde kalır, kişisel harcamalarınız silinir."
                                            : "Evde başka kimse yok: bütün kayıtlar kalıcı olarak silinir."
                                    )
                                }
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
                .onAppear { name = store.me.name == HouseholdStore.unnamed ? "" : store.me.name }
                // Also when the sheet is swiped away.
                .onDisappear { store.rename(to: name) }
            }
            .modifier(SessionFailureAlert(session: session, isInFamilySheet: true))
            .onAppear { session?.isFamilyPresented = true }
            .onDisappear { session?.isFamilyPresented = false }
        }
    }

    /// A member with their role. An owner can change the role or remove the member.
    private struct MemberRow: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        let member: Member
        @State private var isRemoveConfirming = false

        var body: some View {
            HStack(spacing: 12) {
                MemberAvatar(member: member)
                Text(member == store.me ? String(localized: "\(member.name) (siz)") : member.name)
                Spacer()
                if let session, session.canManage, member != store.me {
                    Menu {
                        ForEach(HouseholdRole.allCases, id: \.self) { role in
                            Button {
                                Task { await session.setRole(role, of: member) }
                            } label: {
                                if role.title == member.role {
                                    Label(role.title, systemImage: "checkmark")
                                } else {
                                    Text(role.title)
                                }
                            }
                        }
                        Divider()
                        Button("Evden çıkar", systemImage: "person.badge.minus", role: .destructive)
                        {
                            isRemoveConfirming = true
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(member.role)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                    }
                    .monduoAction()
                    .confirmationDialog(
                        "\(member.name) evden çıkarılsın mı?", isPresented: $isRemoveConfirming,
                        titleVisibility: .visible
                    ) {
                        Button("Çıkar", role: .destructive) {
                            Task { await session.remove(member) }
                        }
                    } message: {
                        Text("Ortak kayıtlar evde kalır, bu üyenin kişisel harcamaları silinir.")
                    }
                } else {
                    Text(member.role)
                        .foregroundStyle(Color.monduoSecondaryText)
                }
            }
        }
    }

    private struct InviteSheet: View {
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        @Environment(\.dismiss) private var dismiss
        @State private var invite: HouseholdInvite?
        @State private var error: RepositoryError?

        var body: some View {
            NavigationStack {
                VStack(spacing: 20) {
                    if let invite {
                        Text("Bu kodu eve katılacak kişiyle paylaşın.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color.monduoSecondaryText)
                        Text(invite.grouped)
                            .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .textSelection(.enabled)
                            .accessibilityLabel(
                                "Davet kodu \(invite.code.map(String.init).joined(separator: " "))")
                        Text(
                            session == nil
                                ? "Örnek kod; henüz kimse bu kodla katılamaz."
                                : "72 saat geçerli · tek kullanımlık. Yeni kod oluşturunca eskisi çalışmaz."
                        )
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color.monduoSecondaryText)
                        ShareLink(
                            item:
                                String(
                                    localized:
                                        "Monduo'da evimize katıl. Uygulamada “Davet koduyla katıl” seçeneğine şu kodu yaz: \(invite.grouped)"
                                )
                        ) {
                            Label("Kodu paylaş", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                                .prominentButtonLabel()
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                    } else if let error {
                        ContentUnavailableView {
                            Label("Kod oluşturulamadı", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(error.userMessage)
                        } actions: {
                            Button("Tekrar dene") { Task { await create() } }
                                .monduoAction()
                        }
                    } else {
                        ProgressView("Kod hazırlanıyor…")
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle("Üye davet et")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
                .task { await create() }
            }
        }

        private func create() async {
            error = nil
            guard let session else {
                invite = HouseholdInvite(code: "K7MX49PR", expiresAt: .now)
                return
            }
            do {
                invite = try await session.createInvite()
            } catch {
                self.error = error
            }
        }
    }
#endif
