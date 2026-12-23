import DashboardFeature
import Foundation
import Testing
import UIKit

@testable import Monduo

@MainActor
@Suite("Home screen actions", .serialized)
struct HomeScreenActionTests {
    /// The types live in two places; an unknown one would open the app and do nothing.
    @Test func everyDeclaredEntryOpensSomething() throws {
        let items = try #require(
            Bundle.main.object(forInfoDictionaryKey: "UIApplicationShortcutItems")
                as? [[String: Any]])
        let types = items.compactMap { $0["UIApplicationShortcutItemType"] as? String }
        #expect(types.count == 2)
        for type in types { #expect(HomeScreenAction(rawValue: type) != nil) }
    }

    @Test func anEntryAsksForItsForm() {
        defer { QuickActions.shared.pending = nil }
        let item = UIApplicationShortcutItem(
            type: HomeScreenAction.addToList.rawValue, localizedTitle: "")
        #expect(HomeScreenAction.open(item))
        #expect(QuickActions.shared.pending == .shopping)
    }

    @Test func anUnknownEntryIsIgnored() {
        #expect(!HomeScreenAction.open(UIApplicationShortcutItem(type: "x", localizedTitle: "")))
        #expect(QuickActions.shared.pending == nil)
    }
}
