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

        init(store: HouseholdStore, initialTab: Tab = .today) {
            _store = State(initialValue: store)
            _selection = State(initialValue: initialTab)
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
                SwiftUI.Tab("Bütçe", systemImage: "chart.pie", value: Tab.budget) {
                    BudgetView()
                }
                SwiftUI.Tab("Ara", systemImage: "magnifyingglass", value: Tab.search, role: .search)
                {
                    SearchView()
                }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .overlay(alignment: .bottom) {
                // Above the tab bar, in thumb reach and clear of the navigation bar.
                if let last = store.lastAdded {
                    UndoToast(
                        title: store.hidesAmounts
                            ? "\(last.category) eklendi"
                            : "\(last.amount.lira) \(last.category) eklendi"
                    ) {
                        withAnimation { store.undoLastAdded() }
                    }
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: last.id) {
                        do { try await Task.sleep(for: .seconds(5)) } catch { return }
                        withAnimation { store.lastAdded = nil }
                    }
                }
            }
            .animation(.snappy, value: store.lastAdded?.id)
            .sheet(isPresented: $store.isQuickAddPresented) {
                QuickAddSheet()
                    .presentationDetents([.medium, .large])
            }
            .environment(store)
        }
    }

    #if DEBUG
        extension MainTabs {
            /// The app on made-up data, for running it without a backend.
            /// - Parameter tab: The tab to open first, by raw value; Today when `nil` or unknown.
            public static func sample(tab: String? = nil) -> MainTabs {
                MainTabs(store: .sample(), initialTab: tab.flatMap(Tab.init) ?? .today)
            }
        }
    #endif
#endif
