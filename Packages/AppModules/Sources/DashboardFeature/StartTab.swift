#if os(iOS)
    import Foundation

    /// The tab the app opens with. Kept on this phone.
    enum StartTab: String, CaseIterable {
        case today, shopping, home, budget

        static let settingKey = "settings.startTab"

        static var saved: StartTab {
            UserDefaults.standard.string(forKey: settingKey).flatMap(StartTab.init) ?? .today
        }

        var tab: MainTabs.Tab {
            switch self {
            case .today: .today
            case .shopping: .shopping
            case .home: .home
            case .budget: .budget
            }
        }

        var title: String {
            switch self {
            case .today: String(localized: "Bugün")
            case .shopping: String(localized: "Alışveriş")
            case .home: String(localized: "Ev")
            case .budget: String(localized: "Finans")
            }
        }
    }
#endif
