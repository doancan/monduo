#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    extension EnvironmentValues {
        /// Privacy, sign-out and account deletion, supplied by the app.
        @Entry var accountSection: AnyView?
    }

    /// How the app looks and behaves on this phone, the member's data, and the account.
    struct SettingsSheet: View {
        @Environment(HouseholdStore.self) private var store
        @Environment(HouseholdSession.self) private var session: HouseholdSession?
        @Environment(BackupModel.self) private var backups: BackupModel?
        @Environment(\.accountSection) private var accountSection
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                List {
                    Group {
                        AppearanceSection()
                        GeneralSection()
                        HideAmountsSection()
                        if !store.isSample { ReminderSection() }
                        DataSection(session: session, backups: backups)
                        if let accountSection { accountSection }
                        AboutSection()
                    }
                    .monduoRow()
                }
                .monduoScreen()
                .navigationTitle("Ayarlar")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }
                    }
                }
            }
            .showsSessionFailures(of: session)
        }
    }

    private struct AppearanceSection: View {
        @Bindable private var appearance = AppearanceSettings.shared

        var body: some View {
            Section("Tema") {
                Picker("Açık veya koyu", selection: $appearance.mode) {
                    ForEach(AppearanceMode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                ThemePicker(selection: $appearance.theme)
            }
        }
    }

    /// One swatch per theme; the grid wraps when the text is large.
    private struct ThemePicker: View {
        @Binding var selection: MonduoTheme
        @ScaledMetric private var width = 60

        var body: some View {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 4)], spacing: 12) {
                ForEach(MonduoTheme.allCases, id: \.self) { theme in
                    ThemeSwatch(theme: theme, isSelected: theme == selection) {
                        selection = theme
                    }
                }
            }
            .padding(.vertical, 4)
            .sensoryFeedback(.selection, trigger: selection)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Tema")
        }
    }

    private struct ThemeSwatch: View {
        let theme: MonduoTheme
        let isSelected: Bool
        let select: () -> Void

        var body: some View {
            Button(action: select) {
                VStack(spacing: 6) {
                    Circle()
                        .fill(theme.sample)
                        .frame(width: 32, height: 32)
                        .padding(4)
                        .overlay {
                            Circle().strokeBorder(
                                isSelected ? Color.monduoPrimaryText : .clear, lineWidth: 2)
                        }
                    Text(theme.title)
                        .font(.caption.weight(isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(
                            isSelected ? Color.monduoPrimaryText : Color.monduoSecondaryText)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    private struct GeneralSection: View {
        @AppStorage(StartTab.settingKey) private var startTab = StartTab.today
        @Environment(\.openURL) private var openURL

        /// The language the app runs in, by its own name.
        private var language: String {
            let code = Bundle.main.preferredLocalizations.first ?? "tr"
            let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
            return name.capitalized(with: Locale(identifier: code))
        }

        var body: some View {
            Section {
                Picker(selection: $startTab) {
                    ForEach(StartTab.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Label("Açılış ekranı", systemImage: "rectangle.topthird.inset.filled")
                }
                NavigationLink {
                    CategoriesView()
                } label: {
                    Label("Bütçe ve kategoriler", systemImage: "slider.horizontal.3")
                }
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    LabeledContent {
                        HStack(spacing: 6) {
                            Text(language)
                            Image(systemName: "arrow.up.forward")
                                .font(.caption)
                                .accessibilityHidden(true)
                        }
                    } label: {
                        Label("Dil", systemImage: "globe")
                    }
                }
                .foregroundStyle(Color.monduoPrimaryText)
                .accessibilityHint("iPhone'un Ayarlar uygulamasını açar")
            } header: {
                Text("Genel")
            } footer: {
                Text(
                    "Türkçe ve İngilizce arasında iPhone Ayarları'nda, Monduo'nun Dil satırından geçersiniz."
                )
            }
        }
    }

    private struct HideAmountsSection: View {
        @Environment(HouseholdStore.self) private var store

        var body: some View {
            Section {
                Toggle(isOn: Bindable(store).hidesAmounts) {
                    Label("Tutarları gizle", systemImage: "eye.slash")
                }
            } footer: {
                Text(
                    "Bütçe ve harcama tutarları gizlenir. Telefon aile içinde ortak kullanılıyorsa ya da başkalarının yanındaysanız işe yarar."
                )
            }
        }
    }

    private struct DataSection: View {
        let session: HouseholdSession?
        let backups: BackupModel?

        var body: some View {
            if let session {
                Section("Verileriniz") {
                    if let backups {
                        NavigationLink {
                            BackupView(model: backups)
                        } label: {
                            Label("iCloud yedeği", systemImage: "icloud")
                        }
                    }
                    ShareLink(
                        item: HouseholdExport { try await session.completeSnapshot() },
                        preview: SharePreview("Monduo verileri")
                    ) {
                        Label("Verilerimi dışa aktar", systemImage: "square.and.arrow.up")
                    }
                    .monduoAction()
                }
            }
        }
    }

    private struct AboutSection: View {
        private var version: String {
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? ""
            let build = info?["CFBundleVersion"] as? String ?? ""
            return "\(version) (\(build))"
        }

        var body: some View {
            Section { LabeledContent("Sürüm", value: version) }
        }
    }
#endif
