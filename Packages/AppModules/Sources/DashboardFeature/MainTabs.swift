#if os(iOS)
    import Core
    import DesignSystem
    import SwiftUI

    /// The signed-in app: five tabs over one household, with quick add on each of them.
    public struct MainTabs: View {
        enum Tab: String {
            case today, shopping, home, budget, search
        }

        @State private var store: HouseholdStore
        @State private var selection: Tab
        @Environment(\.scenePhase) private var scenePhase
        private let session: HouseholdSession?
        private let accountSection: AnyView?
        @State private var backups: BackupModel?

        init(store: HouseholdStore, initialTab: Tab = .today) {
            _store = State(initialValue: store)
            _selection = State(initialValue: initialTab)
            session = nil
            accountSection = nil
        }

        /// - Parameters:
        ///   - backups: Where the member's own copies are kept.
        ///   - account: Rows for privacy, sign-out and account deletion in the settings.
        public init(
            session: HouseholdSession, backups: any BackupStorage,
            @ViewBuilder account: () -> some View
        ) {
            _backups = State(initialValue: BackupModel(session: session, storage: backups))
            _store = State(initialValue: session.store)
            _selection = State(initialValue: StartTab.saved.tab)
            self.session = session
            accountSection = AnyView(account())
        }

        public var body: some View {
            TabView(selection: $selection) {
                SwiftUI.Tab("Bugün", systemImage: "square.grid.2x2", value: Tab.today) {
                    TodayView(selection: $selection)
                }
                SwiftUI.Tab("Alışveriş", systemImage: "cart", value: Tab.shopping) {
                    ShoppingView()
                }
                .badge(store.shopping.filter { !$0.isInCart }.count)
                SwiftUI.Tab("Ev", systemImage: "house", value: Tab.home) {
                    HomeInventoryView()
                }
                SwiftUI.Tab("Finans", systemImage: "chart.pie", value: Tab.budget) {
                    BudgetView()
                }
                SwiftUI.Tab("Ara", systemImage: "magnifyingglass", value: Tab.search, role: .search)
                {
                    SearchView(selection: $selection)
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            // Above the tab bar, in thumb reach and clear of the navigation bar.
            .overlay(alignment: .bottom) { UndoOverlay(store: store) }
            .sheet(isPresented: $store.isQuickAddPresented) {
                QuickAddSheet()
                    .presentationDetents([.medium, .large])
            }
            .modifier(SessionFailureAlert(session: session))
            .environment(store)
            .environment(session)
            .environment(\.accountSection, accountSection)
            // Also the first load: a cached household is on the screen before the server answers.
            .task(id: scenePhase) {
                // Others may be adding to the list right now, e.g. while somebody is in the store.
                while scenePhase == .active, !Task.isCancelled {
                    await session?.refresh()
                    do { try await Task.sleep(for: .seconds(30)) } catch { return }
                }
            }
            .modifier(ReminderScheduling(store: store))
            .environment(backups)
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await backups?.backUpIfDue()
            }
        }
    }

    /// Keeps the planned notifications in line with the payments while reminders are on.
    private struct ReminderScheduling: ViewModifier {
        let store: HouseholdStore
        @AppStorage(PaymentReminders.settingKey) private var isOn = false

        private var plans: [PaymentReminders.Plan] {
            guard isOn, !store.isSample else { return [] }
            return PaymentReminders.plans(payments: store.payments, reminders: store.reminders)
        }

        func body(content: Content) -> some View {
            content.task(id: plans) {
                guard !store.isSample else { return }
                await PaymentReminders.replace(with: plans)
            }
        }
    }

    /// Offers to take back the expense that was just added or deleted.
    private struct UndoOverlay: View {
        let store: HouseholdStore
        @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

        private var id: UUID? { store.lastDeleted?.id ?? store.lastAdded?.id }

        private var title: String {
            if store.lastDeleted != nil { return String(localized: "Harcama silindi") }
            guard let last = store.lastAdded else { return "" }
            let category = last.category.localizedIfBuiltIn
            return store.hidesAmounts
                ? String(localized: "\(category) eklendi")
                : String(localized: "\(last.amount.lira) \(category) eklendi")
        }

        var body: some View {
            VStack {
                if let id {
                    UndoToast(title: title) { withAnimation { undo() } }
                        .padding(.bottom, 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: id) {
                            AccessibilityNotification.Announcement(title).post()
                            // Finding the button takes longer without seeing it.
                            guard !isVoiceOverOn else { return }
                            do { try await Task.sleep(for: .seconds(5)) } catch { return }
                            withAnimation {
                                store.lastAdded = nil
                                store.lastDeleted = nil
                            }
                        }
                }
            }
            .animation(.snappy, value: id)
        }

        private func undo() {
            if store.lastDeleted != nil { store.undoLastDeleted() } else { store.undoLastAdded() }
        }
    }

    extension View {
        /// For a sheet over the tabs: failures appear in it while it is open.
        func showsSessionFailures(of session: HouseholdSession?) -> some View {
            modifier(SessionFailureAlert(session: session, isInSheet: true))
                .onAppear { session?.sheetShowsFailures = true }
                .onDisappear { session?.sheetShowsFailures = false }
        }
    }

    /// Tells the member when the server refused a change; the screens already show its version.
    struct SessionFailureAlert: ViewModifier {
        let session: HouseholdSession?
        var isInSheet = false

        func body(content: Content) -> some View {
            content.alert(
                "Değişiklik kaydedilemedi",
                isPresented: Binding(
                    get: {
                        session?.failure != nil && session?.sheetShowsFailures == isInSheet
                    },
                    set: { if !$0 { session?.failure = nil } })
            ) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text(session?.failure?.userMessage ?? "")
            }
        }
    }

    #if DEBUG
        extension MainTabs {
            /// The app on made-up data, for running it without a backend.
            /// - Parameter tab: The tab to open first, by raw value; Today when `nil` or unknown.
            public static func sample(tab: String? = nil) -> MainTabs {
                // `-household new` shows what somebody sees right after creating a household.
                let isNew = UserDefaults.standard.string(forKey: "household") == "new"
                return MainTabs(
                    store: isNew ? .justCreated() : .sample(),
                    initialTab: tab.flatMap(Tab.init) ?? .today)
            }
        }
    #endif
#endif
