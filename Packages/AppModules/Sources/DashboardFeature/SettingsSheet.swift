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
                        AppLockSection()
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
        @State private var language = AppLanguage.saved(domain: Bundle.main.bundleIdentifier)
        @State private var isRestartNeeded = false
        @State private var explainsRestart = false

        var body: some View {
            Section {
                Picker(selection: $startTab) {
                    ForEach(StartTab.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Label("Açılış ekranı", systemImage: "rectangle.topthird.inset.filled")
                }
                .redrawnOnThemeChange()
                NavigationLink {
                    CategoriesView()
                } label: {
                    Label("Bütçe ve kategoriler", systemImage: "slider.horizontal.3")
                }
                LanguagePicker(selection: $language)
                    .redrawnOnThemeChange()
                    .onChange(of: language) {
                        language.save()
                        isRestartNeeded = true
                        explainsRestart = true
                    }
                    .alert("Monduo'yu yeniden açın", isPresented: $explainsRestart) {
                        Button("Tamam") {}
                    } message: {
                        Text(
                            "Yeni dil, Monduo'yu kapatıp açınca geçerli olur. Ekranın altından yukarı kaydırıp bekleyin, Monduo'yu yukarı iterek kapatın ve yeniden açın."
                        )
                    }
            } header: {
                Text("Genel")
            } footer: {
                if isRestartNeeded {
                    Text("Yeni dil, Monduo'yu kapatıp yeniden açınca geçerli olur.")
                }
            }
        }
    }

    /// A menu picker shows its value on one line and cuts a long one, so at the accessibility sizes
    /// the choices are listed as rows instead, which wrap.
    private struct LanguagePicker: View {
        @Environment(\.dynamicTypeSize) private var typeSize
        @Binding var selection: AppLanguage

        var body: some View {
            if typeSize.isAccessibilitySize {
                picker.pickerStyle(.inline)
            } else {
                picker
            }
        }

        private var picker: some View {
            Picker(selection: $selection) {
                ForEach(AppLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: {
                Label("Dil", systemImage: "globe")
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
                            Label {
                                Text("iCloud yedeği")
                                if backups.failure?.action == .save {
                                    Text("Son yedek alınamadı")
                                        .font(.footnote)
                                        .foregroundStyle(Color.monduoExpense)
                                }
                            } icon: {
                                Image(systemName: "icloud")
                            }
                        }
                    }
                    ExportButton(session: session)
                }
            }
        }
    }

    /// Collects everything first, so that a missing connection is said before the save dialog opens.
    private struct ExportButton: View {
        let session: HouseholdSession
        @State private var isPreparing = false
        @State private var hasFailed = false
        @State private var export: HouseholdExport?

        var body: some View {
            Button {
                Task { await prepare() }
            } label: {
                HStack {
                    Label("Verilerimi dışa aktar", systemImage: "square.and.arrow.up")
                    Spacer()
                    if isPreparing { ProgressView() }
                }
            }
            .monduoAction()
            .disabled(isPreparing)
            .fileExporter(
                isPresented: Binding(get: { export != nil }, set: { if !$0 { export = nil } }),
                item: export, contentTypes: [.json], defaultFilename: HouseholdExport.fileName
            ) { result in
                if case .failure = result { hasFailed = true }
            }
            .alert("Veriler hazırlanamadı", isPresented: $hasFailed) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text("İnternete bağlanınca tekrar deneyin.")
            }
        }

        private func prepare() async {
            isPreparing = true
            defer { isPreparing = false }
            do {
                let household = try await session.completeSnapshot()
                export = HouseholdExport(data: try HouseholdBackup(household).encoded())
            } catch {
                hasFailed = true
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
