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
        @State private var homeMode = HomeInventoryView.Mode.stock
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
                    TodayView(selection: $selection, homeMode: $homeMode)
                }
                SwiftUI.Tab("Alışveriş", systemImage: "cart", value: Tab.shopping) {
                    ShoppingView()
                }
                .badge(store.shopping.filter { !$0.isInCart }.count)
                SwiftUI.Tab("Ev", systemImage: "house", value: Tab.home) {
                    HomeInventoryView(mode: $homeMode)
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
            .overlay(alignment: .bottom) {
                UndoOverlay(
                    store: store,
                    isAboveButton: selection == .shopping
                        && store.shopping.contains { $0.isInCart })
            }
            .sheet(isPresented: $store.isQuickAddPresented) {
                QuickAddSheet()
            }
            .onChange(of: QuickActions.shared.pending, initial: true) {
                if let kind = QuickActions.shared.take() { store.quickAdd(kind) }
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
            .onChange(of: scenePhase) { _, phase in
                if phase == .background, let session { sendBeforeSuspension(session) }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await backups?.backUpIfDue()
            }
        }

        /// Changes wait a moment before they are sent; without this they would stay on the phone
        /// until the app is opened again.
        private func sendBeforeSuspension(_ session: HouseholdSession) {
            let application = UIApplication.shared
            var identifier = UIBackgroundTaskIdentifier.invalid
            func finish() {
                application.endBackgroundTask(identifier)
                identifier = .invalid
            }
            identifier = application.beginBackgroundTask { finish() }
            Task {
                await session.sendPending()
                finish()
            }
        }
    }

    /// Keeps the planned notifications in line with the payments while reminders are on.
    private struct ReminderScheduling: ViewModifier {
        private struct Trigger: Equatable {
            let plans: [PaymentReminders.Plan]
            /// Notifications can be allowed in the system's settings meanwhile.
            let isActive: Bool
        }

        let store: HouseholdStore
        @Environment(\.scenePhase) private var scenePhase
        @AppStorage(PaymentReminders.settingKey) private var isOn = false

        private var plans: [PaymentReminders.Plan] {
            guard isOn, !store.isSample else { return [] }
            return PaymentReminders.plans(payments: store.payments, reminders: store.reminders)
        }

        func body(content: Content) -> some View {
            content.task(id: Trigger(plans: plans, isActive: scenePhase == .active)) {
                guard !store.isSample, scenePhase == .active else { return }
                await PaymentReminders.replace(with: plans)
            }
        }
    }

    /// Offers to take back the last step.
    private struct UndoOverlay: View {
        let store: HouseholdStore
        /// "Alışverişi bitir" is pinned above the tab bar and has to stay in reach.
        let isAboveButton: Bool
        @ScaledMetric private var buttonHeight = 58
        @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

        var body: some View {
            VStack {
                if let undo = store.undo {
                    UndoToast(title: undo.message) { withAnimation { store.undoLast() } }
                        .padding(.bottom, isAboveButton ? 96 + buttonHeight : 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: undo.id) {
                            AccessibilityNotification.Announcement(undo.message).post()
                            // Finding the button takes longer without seeing it. A shared step is
                            // not sent meanwhile, so that offer has to end at some point.
                            guard !isVoiceOverOn || undo.isShared else { return }
                            let time = Duration.seconds(isVoiceOverOn ? 30 : 5)
                            do { try await Task.sleep(for: time) } catch { return }
                            withAnimation { store.undo = nil }
                        }
                }
            }
            .animation(.snappy, value: store.undo?.id)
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
