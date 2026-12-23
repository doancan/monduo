import DashboardFeature
import UIKit

/// The entries under the app's icon, declared in `Info.plist`.
enum HomeScreenAction: String {
    case addExpense = "com.monduoapp.monduo.add-expense"
    case addToList = "com.monduoapp.monduo.add-to-list"

    var kind: QuickAddKind {
        switch self {
        case .addExpense: .expense
        case .addToList: .shopping
        }
    }

    /// False for an entry this version does not know.
    @discardableResult
    static func open(_ item: UIApplicationShortcutItem) -> Bool {
        guard let action = HomeScreenAction(rawValue: item.type) else { return false }
        QuickActions.shared.pending = action.kind
        return true
    }
}

/// SwiftUI has no hook for these entries: a launch hands them to the scene's options, and a running
/// app to the scene's delegate.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let item = options.shortcutItem { HomeScreenAction.open(item) }
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem
    ) async -> Bool {
        HomeScreenAction.open(shortcutItem)
    }
}
